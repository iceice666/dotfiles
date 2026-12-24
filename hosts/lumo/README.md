# lumo

Alpine 3.24 Raspberry Pi 5 (`homeConfigurations.lumo`), the data + apps + DNS +
edge plane. Shared Alpine/APK/Home Manager ownership, bootstrap hardening and
provisioning are in `common/home-alpine/README.md`.

```sh
just lumo-bootstrap          # converge the existing Alpine installation
just lumo-build              # dry-activate root Home Manager
just lumo-switch             # deploy root Home Manager
just lumo-smoke              # verify OpenRC services and local endpoints
just lumo-upgrade [apply]    # APK layer (kernel, OpenSSH, Tailscale); dry run by default
```

Services (`home/services/`): Postgres, Valkey, git-server, Podman, Blocky,
Prometheus, Dynacat, Umami, LearnHarness, Golem, the daily audit, and the edge stack (`edge/`: Traefik, Authelia, Cloudflare DDNS) moved
from the retired gateway Pi.

## Network exposure

- Application backends (Dynacat, Umami, LearnHarness, Golem, Prometheus, Authelia) bind to loopback and are reached only through lumo's local Traefik.
- The firewall (`edge/nftables.nix`, mirrored in `scripts/alpine-bootstrap`)
  accepts only SSH, Blocky DNS, and HTTP/HTTPS on `tailscale0`, and only DNS and
  HTTP/HTTPS from `podman*`.
- Prometheus scrapes only lumo's local exporters; Traefik's ping/metrics entry
  points bind to loopback.
- Every websecure router carries the `security-headers` middleware (HSTS with
  subdomains, nosniff, SAMEORIGIN, strict referrer). Default TLS options require
  TLS 1.2+, strict SNI, and ECDHE AEAD suites.
- Traefik entry points use `aliasHeadersStrategy = delete`, dropping any request
  header whose name is not letters, digits, and dashes.
- Authelia `regulation` bans an account for 10 minutes after 3 failed attempts
  within 2 minutes.
- `3dp.justaslime.dev` proxies the printer's Mainsail UI (`192.168.1.90`) and,
  under `/webcam/`, its µStreamer (`:8080`) to LAN client IPs only; tailnet and
  Cloudflare requests get a 404. Moonraker's webcam URLs must be the relative
  `/webcam/stream` and `/webcam/snapshot` to avoid mixed content. Blocky maps
  it to lumo's LAN address, and a DNS-only Cloudflare A record to
  `192.168.1.128` serves LAN devices without Tailscale.

## DNS (Blocky)

Blocky listens on lumo's Tailscale address (`100.120.152.7`) on TCP/UDP 53. Its
HTTP/Prometheus listener is loopback-only on port 4000; Traefik publishes DoH at
`https://dns.justaslime.dev/dns-query`. The tailnet global nameserver must point
to `100.120.152.7`.

lumo's own resolver order is not reliable for private names (Tailscale falls
back to the base `1.1.1.1` entry because the tailnet resolver is lumo itself),
so `blocky.nix` also maintains a marker-delimited `/etc/hosts` block mapping
every private name to the tailnet address; glibc-linked Nix binaries such as the
audit agent depend on it.

## Service privileges

No Nix-managed service runs as root except the rootful Podman service itself.

- Authelia runs as `authelia`; its root `start_pre` stages 0400 copies of the
  sops secrets into `/run/lumo-authelia` because the standalone HM sops module
  cannot set per-secret owners.
- Traefik's wrapper reads the Cloudflare token as root, then `setpriv`s to
  `traefik` with only an ambient `CAP_NET_BIND_SERVICE` for :80/:443 (Alpine's
  OpenRC lacks libcap, so `supervise-daemon` cannot grant capabilities;
  `ip_unprivileged_port_start` stays at 1024).
- Both `start_pre` hooks `chown -R` their state directories so earlier
  root-owned `db.sqlite3`/`acme.json` migrate on first start.

## Containers

The rootful container image in `umami.nix` is digest-pinned; bump the digest
deliberately. It is a separate runtime boundary from host Node (see
`docs/tls-trust.md`).

**Umami** pins the upstream 3.4.1 image by digest with explicit CA mounts. Its
data lives in lumo's host PostgreSQL 17 (`umami` role and database, password from
`sensitive/hosts/lumo/umami.yaml`), reached over loopback TCP with SCRAM;
`database.nix` listens on `127.0.0.1` only for this. The former dedicated
`postgres:16-alpine` container is gone: activation migrated its data once from
`/var/lib/umami/postgres` (kept for rollback; `/var/lib/umami/host-postgres`
marks completion). Umami runs Prisma migrations on startup, so activation writes
a `pg_dump` to `/var/lib/umami/backups/` before the first start of a changed
image (five newest kept) and records the running image in `/var/lib/umami/image`.

**LearnHarness** (`learnharness.nix`, `https://learn.justaslime.dev`) runs the
upstream Next.js app in browser mode. Upstream publishes no image, so lumo builds
`localhost/learnharness:<version>-<build id>` from the hash-pinned source tag,
`learnharness.Containerfile` and a digest-pinned `node:26-bookworm-slim`. A cold
build outlasts deploy-rs's confirm window, so activation builds a missing image
detached (log: `/var/log/lumo/learnharness-build.log`) and restarts the service
afterwards; superseded builds are pruned by label. The app has no user
authentication and all browsers share its keys and data, so the host is both
private-client-only and Authelia `two_factor`. The container runs as `node` with
dropped capabilities; `/var/lib/learnharness` holds data, the auth file and
`$HOME`. Configure a model provider in Settings → Providers. Since 0.6 the API
refuses non-IP, non-localhost `Host` names, so the env file lists the public
domain in `LH_ALLOWED_HOSTS`. To upgrade, bump `version`, `hash` and,
deliberately, the base-image digest.

## Golem

`golem.nix` runs the core of [Golem](https://github.com/iceice666/golem), a
personal assistant, at `https://golem.justaslime.dev`. The route accepts tailnet
clients only (not the LAN). It has no Authelia in front, because the phone
client sends its own bearer token and the web pages have Golem's token login.

`pkgs/golem` builds the core and its WASM plugins from the `golem` flake input;
Hex and Cargo dependencies are pinned by upstream's own lock files. To upgrade,
run `just update golem` and `just lumo-switch`. If Wasmex changed, update the
two NIF checksums in `pkgs/golem/default.nix` too.

Both tokens are in `sensitive/hosts/lumo/golem.yaml` and can approve cards, so
treat them as passwords: `httpToken` is the web login, `phoneToken` is for the
Android client. `start_pre` renders them into `/run/lumo-golem`, which the
service can read but not change.

The service runs as `golem`, whose home `/var/lib/golem` holds its own Claude
login and all state. Log it in once, or again when the login expires:

```sh
ssh -t root@lumo lumo-golem-run claude auth login
```

`lumo-golem-run` runs any command as that account, for example
`lumo-golem-run golem plugins --db /var/lib/golem/golem.db`.

- The assistant's runs share the `golem` account and have no shell. There is no
  OS sandbox: they may read Golem's own tokens and world-readable host files.
  Keep `allow_shell` off.
- The assistant cannot build plugin changes here (no build sandbox on Linux).
- An installed plugin lives in the database, so an upgrade does not replace it.
  When upstream changes `plugins/conversation`, stop the service and run
  `echo :quit | lumo-golem-run golem dev --reinstall --db /var/lib/golem/golem.db
  --config /run/lumo-golem/golem.toml ../plugins/conversation`, then start it.
- Nothing backs up `/var/lib/golem` yet. Copy `golem.db` with SQLite's `.backup`,
  not `cp`, while the service runs; `plugins.git` can be copied.

## Forgejo and Woodpecker (offline)

Temporarily offline. The module, encrypted secrets, and persistent data are
retained. `lumo.forgejoWoodpecker.enable` defaults to `false`; activation stops
the stack and removes its default-runlevel entries, and Traefik omits its routes.
Re-enable only after resolving the image's auxiliary OpenSSH listener conflict
with host port 22. `just lumo-smoke` expects the stack to remain offline.

## Daily audit

The collector discovers OpenRC commands through the system PATH, collects
file-based sysklogd logs and bounded rotated-log tails, and records individual
service status exit codes. Missing or truncated logs do not establish complete
24-hour authentication coverage. It also records patch-level evidence:
`apk list --upgradable` after a repository refresh, the installed-vs-running
`linux-rpi` kernel, core APK versions, the Nix-provided service versions of the
active generation, and Trivy HIGH/CRITICAL scans of the Alpine package database
(`/nix`, `/var`, and container storage skipped) and of the images backing
running containers (fixed-only). Trivy caches its database root-only under
`/var/cache/trivy` and needs outbound access to ghcr.io; scan failures are
recorded as collector gaps, not clean results. Nix closures are not CVE-scanned.

The reporter uses an audit-only Claude Code runner (`claude-sonnet-5-5`) that
talks to Anthropic directly with a Claude subscription OAuth token from
`claude setup-token`, stored as `oauthToken` in
`sensitive/hosts/lumo/claude-code.yaml` and passed as `CLAUDE_CODE_OAUTH_TOKEN`.
The token is long-lived but expires; regenerate it with `claude setup-token`
and `just secret-edit sensitive/hosts/lumo/claude-code.yaml`. Root
collects evidence and sends mail through Resend; `runuser` runs the agent as the
non-login `homolab-audit` account, and
the runner refuses UID 0 or any other account. Root-owned evidence is
group-readable but not writable by that account. Each report uses a private 0700
temporary agent directory under `/run/homolab-audit`, a sanitized environment,
and a 0400 copy of only the OAuth token; the directory is removed on exit. The
account cannot read the root SOPS identity, original secrets, or Resend key.

The fixed runner invokes the pinned `claude-code-bin` directly with `--print
--restricted`, `--tools Read,Glob,Grep`, `--permission-mode dontAsk`, no session
persistence, and no MCP servers or slash commands. `--bare` is not used because
it never reads OAuth credentials; instead the empty temporary
`HOME`/`CLAUDE_CONFIG_DIR` carries no settings, hooks, or plugins, and
`--restricted` ignores settings files and confines file tools to the evidence
directory. This is Unix privilege separation, not an OS
sandbox: world-readable host files remain readable. Model stderr is saved as
root-only `agent-output.log`; reports and mail artifacts are also root-only.

Any reporter failure after the root check mails a short `FAILED` notice through
the same Resend sender. The notice names the failing step and includes the head
of `daily-report.md` and the tail of `agent-output.log`. The reporter also
fails, and notifies, when the latest bundle is more than 20 hours old, which
means the collector did not finish; a manual rerun later than that needs a fresh
`homolab-audit-collect` first. If Resend itself is unreachable, the notice
cannot be sent either.
Unmanaged `/root/.pi` settings/auth/sessions from the former Pi runner are left
untouched; old generations retain their previous closures until collected.

## Log rotation

`logrotate.nix` adds a root cron entry at 04:45, after the audit collector
(04:05) and reporter (04:25), so rotation never empties the logs the audit
samples. It rotates `/var/log/lumo/*.log` and `/var/log/tailscaled.log` only
once a file exceeds 50 MB, keeps four gzip rotations, and uses `copytruncate`
because supervise-daemon keeps each log open; those descriptors use `O_APPEND`,
so truncation does not leave sparse files. State lives in
`/var/lib/lumo-logrotate/status`. Logs of removed services are rotated by the
same rule but never deleted.
