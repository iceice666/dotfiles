---
name: update-pkgs
description: Update custom Nix packages under pkgs/ to their latest upstream releases or revisions, compute new Nix hashes, validate builds, and commit the result.
globs:
  - "pkgs/**/*.nix"
  - "pkgs/**/Cargo.lock"
  - "pkgs/**/flake.nix"
---

# Update Packages

Update the custom packages under `pkgs/` to their latest upstream release. The
script does almost all of the work. Do not investigate packages by hand, and do
not start subagents, unless the script reports an error.

## 1. Run the script

```sh
git status --short              # note unrelated user changes first
scripts/update-pkgs --dry-run   # about 1 second: versions only, no downloads
scripts/update-pkgs             # writes new versions and hashes
```

Pass package names to limit the run: `scripts/update-pkgs claude-code-bin`.

Output lines: `✓` updated, `-` already current, `✗` error (exit code 1). If
every line is `-`, there is nothing to do: stop here and say so.

The script covers `blocky-bin`, `claude-code-bin`, `default-browser`,
`equibop-bin`, `helium-bin`, `med-bin`, `rime-frost`, and `utiluti`.

How it decides what to change:

- The Nix file is the source of truth. Every `fetchurl` / `fetchzip` whose URL
  interpolates `${version}` gets a new hash, on every platform. A URL pinned to
  a literal version (for example `helium-bin` on `x86_64-darwin`) is left alone.
- `fetchurl` of a GitHub release asset uses the sha256 digest that GitHub
  publishes, so nothing is downloaded. Other `fetchurl` URLs go through
  `nix store prefetch-file`. `fetchzip` runs the real fetcher from the locked
  nixpkgs with a fake hash and reads the hash Nix reports; this is the only
  slow step (`equibop-bin` downloads about 220 MB).
- To add a package, add one `Package(name, repo)` line to `PACKAGES`. To stop
  a platform from following new releases, write its URL with a literal version.

On `✗`, read the reason and fix only that package. Typical causes: a release
without the expected asset (for example `helium-linux` has not published the
tag that `helium-macos` has), or a URL that interpolates something other than
`${version}`. Do not hash by hand what the script already wrote.

## 2. Packages the script does not cover

Leave these alone during a routine update, unless the user names one:

| Package | Why |
|---|---|
| `rime-octagram-zh-hant-essay-bgw` | Pinned to a commit of `lotem/rime-octagram-data`. To bump: new commit in the URL, `version` = commit date, hash from `scripts/prefetch-hashes <url>`. |
| `cliproxyapi-bin` | Runs auth and routing on lumo; bump it only on request. Hashes: GitHub release digests, or `scripts/prefetch-hashes`. Validate with `just lumo-build`. |
| `ghostty-bin` | Personal fork; needs a new release build first. See `pkgs/ghostty-bin/README.md`. |
| `nodejs-bin` | Security pin. See `pkgs/nodejs-bin/README.md` and `docs/tls-trust.md`. |
| `cliproxyapi-usage-keeper-plugin` | Tied to the lumo database migration state. See `hosts/lumo/README.md`. |
| `playwright-cli` | npm package with `package-lock.json` and `npmDepsHash`. See `pkgs/playwright-cli/README.md`. |
| `appearance-scheduler`, `framework-shell-state`, `themegen`, `cliproxyapi-account-quota`, `sleepguard` | Local source with no upstream release. |

Do not update top-level flake inputs, and do not touch plaintext secrets.

## 3. Validate

Build only the packages that changed, in one `nix build` call, on the current
platform. The build downloads each source once and checks it against the new
hash.

```sh
nix build --no-link .#claude-code-bin .#equibop-bin .#med-bin
```

- Flake outputs exist for `claude-code-bin`, `equibop-bin`, `rime-frost`, and
  `med-bin` (where supported), plus `blocky-bin` on Linux, and `utiluti` and
  `default-browser` on macOS.
- `helium-bin` has no flake output. Validate it with `just build`, and only
  when it changed.
- Hashes for other platforms cannot be built here. Digest hashes come straight
  from GitHub and need no further check; say in the final response which
  platforms were not built.
- `just fmt` is not needed when only versions and hashes changed. Run it if
  you edited a Nix file by hand.

## 4. Commit

- Stage only the `pkgs/` files the update changed. Do not include unrelated
  user changes.
- Review the staged diff, then commit directly with `git commit`.
- Use this repository's Conventional Commit format. One package:
  `chore(pkgs/med-bin): update to 0.2.16`. Several:
  `chore(pkgs/flake): update custom package versions`, with one
  `name: old → new` line per package in the body.
