# AGENTS.md - Repository Guide

Multi-host Nix dotfiles built on `flake.nix`, `nix-darwin`, `home-manager`,
`sops-nix`, `treefmt-nix`, and `just`. This file is the working agreement for
coding agents: how to change, validate, and commit. Architecture and subsystem
background live in the docs listed below. Read the relevant one before changing
that area.

## Where Things Live

| Path | Contents | Details |
|---|---|---|
| `flake.nix`, `lib/flake/` | inputs, host auto-discovery, `mk-host`, feature flags, overlays | `lib/flake/README.md` |
| `lib/lab.nix` | shared hostnames, ports, domains, IP ranges for lumo/worker | — |
| `common/system*/` | NixOS/nix-darwin system modules | `lib/flake/README.md` |
| `common/home-base/` | CLI baseline for every HM host | — |
| `common/home-base/agent-*` | agent-neutral global instructions (`~/.agents/AGENTS.md`, `~/.claude/CLAUDE.md`) and skills (`~/.skills` → `~/.agents/skills`, `~/.claude/skills`) | — |
| `common/home-base/claude*` | Claude Code binary, settings, statusline; shared by `~/.claude` and `~/.claude-team` (`CLAUDE_CONFIG_DIR`) | — |
| `common/home-alpine/` | root HM baseline for Alpine hosts | `common/home-alpine/README.md` |
| `common/home-gui/` | GUI workstation baseline (ghostty, med, vscodium, rime, themegen) | `rime/README.md`, `themegen/README.md` |
| `themegen/` | `$HOME`-relative theme templates (`common/`, `m5pro/`, `framework/`) | `common/home-gui/themegen/README.md` |
| `hosts/m5pro/` | macOS (nix-darwin) | `hosts/m5pro/README.md` |
| `hosts/framework/` | NixOS laptop | `hosts/framework/README.md` |
| `hosts/framework-installer/` | UEFI reinstall ISO | `hosts/framework-installer/README.md` |
| `hosts/lumo/` | Alpine data/apps/DNS/edge server | `hosts/lumo/README.md` |
| `hosts/worker/` | Alpine disposable-work / agent-runtime host | `common/home-alpine/README.md` |
| `pkgs/<name>/` | overlay packages | per-package `README.md` where present |
| `scripts/` | implementations for complex `just` recipes, plus `scripts/tests/` | — |
| `sensitive/` | sops-encrypted secrets (`shared/`, `hosts/<name>/`) | — |
| `docs/tls-trust.md` | CA distrust, Node.js/Bun security pins | — |

Hosts are auto-discovered from `hosts/*/host.nix`; adding a host means creating
that one file (see `lib/flake/README.md`).

## Commands

Run from the repository root. Prefer `just` recipes over direct `nix build`,
`darwin-rebuild`, `nixos-rebuild`, or `home-manager`.

```sh
just build / just switch     # current platform host (macOS → m5pro, Linux → by hostname)
just boot                    # Linux only: set next-boot generation
just fmt / just fmt-check    # treefmt (nixfmt + just)
just check                   # format, Justfile metadata, nix flake check --all-systems
just theme / theme-preview   # local themegen cache / palette preview (inspection only)
just update [input]          # e.g. just update nixpkgs
just search <query> / just gc / just store-size
just claude-memory-gc [apply]   # drop Claude memory of projects gone from ~/code
just <lumo|worker>-build / -switch / -bootstrap / -upgrade [apply]
just lumo-smoke
just framework-iso / just framework-install-test
just secret-encrypt|secret-decrypt|secret-edit|secret-refresh <path>
```

Recipes use `just` attributes such as `[group('host')]`, `[macos]`, `[linux]`.

## Validation

There is no unit-test suite for Nix modules; the closest equivalent is the
narrowest host build that covers the change. Before building, `git add` new or
untracked files so flake evaluation can see them, and confirm with `git status`.

Framework's DE10-Lite workflow uses `quartus-prime-lite` from the locked nixpkgs
in `hosts/framework/home/default.nix`, with only `MAX 10 FPGA` device support and
no Questa simulator. Its FHS profile forces `QT_QPA_PLATFORM=xcb` for Niri/XWayland.
A host-local fetch override replaces retired Intel download URLs with Altera's
official endpoint with a compatible user agent, preserving nixpkgs' hashes; remove it when the
locked nixpkgs includes that fix.
`hosts/framework/configuration/default.nix` grants the on-board USB-Blaster
(`09fb:6001`) access only to `plugdev` members, including the primary user. After
`just switch`, replug the board and start a fresh login if group membership changed.
Run `quartus` for the GUI and `jtagconfig` to check detection without programming.
Select device `10M50DAF484C7G` and use course/Terasic DE10-Lite pin assignments;
JTAG `.sof` downloads are volatile, while `.pof` programming changes internal flash.
Do not run Quartus as root or flash a board as an automated validation step.

Fingerprint authentication is configured in
`hosts/framework/configuration/default.nix` through `services.fprintd.enable`
and `security.pam.services.{greetd,polkit-1}.fprintAuth`. Keep `fprintd` in the
Framework system packages so `fprintd-enroll` and related tools are available
for enrollment and troubleshooting.

Framework uses `run0` instead of sudo (`security.sudo.enable = false`).
`run0-sudo-shim` provides a `sudo` command that calls `run0`. Every `run0` call
authenticates again, so put related root steps in one call, as
`scripts/nixos-activate` does. macOS and the Alpine hosts have no `run0`.

Framework appearance scheduling is configured in `hosts/framework/home/gui.nix`
with Home Manager's `services.darkman`. It uses coarse Taipei coordinates from
the Framework timezone, exposes darkman through the XDG Settings portal, and
runs GTK/GNOME color-scheme scripts on sunrise/sunset transitions.

Framework wallpaper rotation lives in `hosts/framework/home/wallpaper.nix`.
`host.nix` lists the set as `desktopWallpapers` (files under `assets/`, unique
stems); `desktopWallpaper` is the source of the static themegen render. Every
wallpaper gets its own themegen render plus `Themegen{,-dark}` GTK
theme dirs at build time. The `framework-wallpaper` helper copies the chosen
bundle to `~/.local/state/themegen/current`, which all themegen Home Manager
links point at, then reloads apps (darkman appearance links, GTK name bounce,
link nudges for med/Pi/Equibop dir watchers, kitty `SIGUSR1`, fish
`themegen_generation` uvar, Tatami color reload, `awww img`). The darkman hook rotates to a
random different wallpaper only when the mode actually changes (sunrise/sunset
or a manual toggle); logins and `just switch` keep the current one.
`framework-wallpaper next` rotates manually. awww replaces swaybg.
libadwaita apps pick up new colors only after restarting.

### Primary workflows

```sh
just build
just switch
just boot

just theme
just theme-preview
just fmt
just fmt-check
just check
```

- `just build` and `just switch` are platform-gated duplicate recipes: macOS maps to `m5pro`, and Linux detects the hostname to pick the NixOS host (`framework`).
- `just boot` is Linux-only and sets the current NixOS host generation for next boot.
- Theme files are generated inside the host build by a Nix derivation.
- `just theme` generates a local concrete theme cache for inspection only.
- `just fmt` runs `nix fmt` through `treefmt-nix` (nixfmt + just formatters).
- `just check` runs format, Justfile metadata, and `nix flake check --all-systems`.
- Recipe groups and platform guards use official `just` attributes such as `[group('host')]`, `[macos]`, and `[linux]`.

### Dry builds / targeted validation

Before building any Nix configuration, run `git add` on new or untracked files so Nix's flake evaluation can see them. Verify with `git status` that no required `.nix` files remain untracked.

There is no unit-test suite. The closest equivalent is the narrowest host build that covers the change.

```sh
just build
```

Run it on the platform that owns the changed host. For shared changes, dry-build
on both `m5pro` and `framework`.

Which build to run for a given change:

| Changed path | Dry-build target(s) |
|---|---|
| `hosts/m5pro/**`, `common/system-darwin/**` | `m5pro` build |
| `hosts/framework/**`, `common/system-nixos/**` | `framework` build |
| `hosts/framework-installer/**`, `scripts/framework-install` | `just framework-install-test` + `just framework-iso` |
| `hosts/lumo/**` | `just lumo-build` |
| `hosts/worker/**` | `just worker-build` |
| `common/home-alpine/**` | `lumo` + `worker` |
| `lib/lab.nix` | `m5pro` + `framework` + `lumo` + `worker` |
| `common/system/**`, `common/home-gui/**` | `m5pro` + `framework` |
| `common/home-base/**` | all Home Manager-enabled hosts |
| `common/home-base/claude*` | `m5pro` + `framework` |
| `pkgs/<name>` | `nix build .#<name>` or a host that uses it |
| TLS trust paths | `scripts/tests/test-alpine-trust.py`, `test-tls-trust-macos.py` (see `docs/tls-trust.md`) |

Run each build on the platform that owns the host. Then:

- formatting-sensitive files touched → `just fmt`;
- flake wiring or `common/` touched → `just check`;
- docs-only changes → careful reread and consistency pass.

Report which hosts were and were not actually built.

## Change Strategy

- Make the smallest structural change that matches existing patterns.
- Prefer extending an existing host/common module over adding parallel abstractions.
- `hosts/<name>/` holds machine-specific choices only; shared behavior goes in `common/`.
- Update the relevant doc when structure, commands, host wiring, or a documented
  invariant changes.

## Guardrails

### Secrets

- Never commit plaintext secrets; secret material lives encrypted under `sensitive/`.
- `m5pro` and `framework` are admin recipients on every `.sops.yaml` rule; server
  secrets also carry the owning host key. After changing recipients, run
  `just secret-refresh <path>`.
- Wire secrets through `config.sops.secrets.*.path` or `config.sops.placeholder.*`;
  set `owner`, `group`, `mode`, and `restartUnits` deliberately.

### Servers (lumo, worker)

Misconfiguration here affects reachability or trust boundaries. Read
`hosts/lumo/README.md` and `common/home-alpine/README.md` first.

- `lib/lab.nix` ripples through every service on every host.
- `scripts/alpine-bootstrap` controls root SSH, addresses, Tailscale, cgroups,
  kernel hardening, and nftables reachability. Mirror changes to
  `hosts/lumo/home/services/edge/nftables.nix` into it.
- Backends bind to loopback behind Traefik. Do not reintroduce blanket interface
  trust or wildcard listeners.
- No Nix-managed lumo service runs as root except rootful Podman (`podman.nix`).
- Container images are digest-pinned; bump digests deliberately.
- Activation never runs `apk upgrade`; only `just <host>-upgrade apply` does.
- Keep Forgejo/Woodpecker disabled until the port 22 conflict is resolved.

### Claude Code and agent tooling

- Edit `common/home-base/claude/settings.json` in the repo; `~/.claude/settings.json`
  is an out-of-store symlink to it, so runtime `/config` changes land in the repo.
- Claude Code is the Nix-pinned `claude-code-bin`; its self-updater is disabled.
  Bump it with `scripts/update-pkgs claude-code-bin` (all four platforms; lumo's
  audit runs the `aarch64-linux` build).
- Claude Code is a compiled Bun binary with an embedded CA store; the
  `dotfiles-cacert` distrust list does not apply to it.
- Skills under `common/home-base/agent-skills/` keep `SKILL.md` agent-neutral;
  Claude Code-specific mappings go in `workflows/claude.md` beside it.
- Do not manage generated system skills, sessions, memory data, auth state, or
  plugin caches from this repo.

### Other

- Framework: never run the destructive install path on a real host as validation;
  do not pin an end-of-life kernel series.
- TLS: preserve local/custom CA requirements; blacklist labels must exist in the
  target cacert version.
- Managed browser: use unique session names, close only owned sessions, never
  copy personal profiles or disable the browser sandbox (`pkgs/playwright-cli/README.md`).
- Temporary pins (Node.js, Bun) must be removed once upstream catches up;
  keep their regression tests.

## Code Style

### Formatting

- 2-space indentation, never tabs; `just fmt` enforces formatting.
- One blank line between major top-level bindings in large attrsets.
- Closing `}` and `]` align with the opening expression.

### Module shape

Returned attrsets start with `imports` when imports exist:

```nix
{ pkgs, dotfiles, ... }:
{
  imports = [ (dotfiles + /common/home-base) ./local-file.nix ];
  programs.foo.enable = true;
}
```

### Arguments, `inherit`, and `let`

- Inline short argument sets: `{ pkgs, ... }:`.
- For 3 or more arguments, one name per line with `...` last.
- Inline `inherit` for 1–2 names; vertical blocks for 3+.
- Use `let` only for reused values or to name an otherwise opaque expression.

### Lists, attrs, and naming

- Short lists on one line; longer lists one item per line.
- Align related assignments vertically when it improves readability.
- File and package names use `kebab-case`; Nix attribute keys use upstream casing
  (usually `camelCase`); preserve native external keys like `NSGlobalDomain`.
- Fish function module names match the function name.

### Data generation

- Prefer native Nix values over pre-serialized strings; generate JSON with `builtins.toJSON`.
- Build attrsets from lists with `builtins.listToAttrs` plus `map`.
- Auto-import with `builtins.readDir` plus filtering.
- Limit `with pkgs;` to clear package-list contexts.

### Packages and overlays

- New derivations live under `pkgs/<name>/default.nix` and are registered once in
  the matching `lib/flake/overlays/*.nix` file.
- Set `meta.mainProgram` and `meta.platforms`.
- Respect `runHook pre*` / `runHook post*` in custom phases.
- Use `lib.optionals` for platform-specific inputs; for platform-specific sources
  follow the `srcs.${stdenvNoCC.hostPlatform.system} or (throw ...)` pattern.

### Safety

- Fail clearly for unsupported platforms with `throw`.
- Reference executables in activation scripts by Nix store path, not ambient `PATH`.
- Keep comments sparse and useful.

## Documentation Scope

- `README.md`: concise, operator-facing overview.
- `AGENTS.md`: agent working rules, validation, guardrails. Not architecture.
- Subsystem detail goes next to the code (`hosts/<name>/README.md`,
  `pkgs/<name>/README.md`, `lib/flake/README.md`) or in `docs/` when cross-cutting.
- No other editor rule files (`.cursor/rules/`, `.cursorrules`,
  `.github/copilot-instructions.md`) exist; `AGENTS.md` is canonical.

## Commit Messages

Conventional Commits with this subject format:

```text
topic(machine/scope): subject
```

- `topic`: `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `build`, `ci`, `chore`, …
- `machine`: affected host or layer, such as `m5pro`, `framework`, `lumo`, `common`, `pkgs`, or `repo`.
- `scope`: focused area, such as `home`, `niri`, `themegen`, `rime`, or `flake`.
- Keep `subject` short, imperative, and lowercase unless it contains proper nouns.

```text
feat(framework/niri): add workspace keybindings
fix(m5pro/default-apps): update browser associations
docs(repo/agents): document commit message format
```
