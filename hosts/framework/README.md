# framework

NixOS laptop managed by `nixosConfigurations.framework`. The system imports
`home-manager.nixosModules.home-manager`, so user configuration lives under
`home/`, but the active switch path is the NixOS system target (`just build`,
`just switch`, `just boot`).

- `configuration/` — active NixOS entrypoint, hardware, and `grub-theme.nix` (GRUB theme built from repo assets).
- `home/` — GUI/Niri/Tatami Home Manager modules.
- `home/niri-config.kdl` — Niri compositor config installed through Home Manager.

## Kernel

Framework uses nixpkgs' `linuxPackages_zen` directly so kernel security fixes
arrive with `just update nixpkgs`. Do not reintroduce a local pin to an
end-of-life kernel series; if a pin is ever needed, keep it on a supported
kernel.org branch and remove it once nixpkgs catches up.

## Fingerprint authentication

Configured in `configuration/default.nix` through `services.fprintd.enable` and
`security.pam.services.{greetd,polkit-1}.fprintAuth`. Keep `fprintd` in the system
packages so `fprintd-enroll` and related tools are available for enrollment and
troubleshooting.

## run0 instead of sudo

`security.sudo.enable` is off. Use `run0`, which authenticates through polkit.
`run0-sudo-shim` provides a `sudo` command that translates the common sudo options
for `run0`; it does not support `sudoedit`, `-k`, or `/etc/sudoers` rules. Unlike
sudo, each `run0` call authenticates again.

## Tatami

`home/gui.nix` enables `programs.tatami` from the `tatami` flake input. Its
Home Manager module runs `tatami-core.service` and `tatami-shell.service`, and
writes `~/.config/niri/tatami.kdl`. `niri-config.kdl` includes that file last,
so its `Mod+Space` (launcher), `Mod+A` (control center), `Mod+P` (external
display), `Mod+T`, and `Alt+G` binds replace the earlier ones. The binds for
`Alt+J` (just recipes), `Alt+N` (name of the workspace), and `Mod+Shift+V`
(clipboard) are only in that file.

Tatami also draws the bar, the tray, and the notifications, and it handles the
`XF86*` keys. A D-Bus activation file starts `tatami-core.service` for the first
notification. `programs.tatami.settings` has the lock command and the font
of the bar. The colors come from `themegen/framework/.config/tatami/`.
Tatami also shows the password dialogs of polkit, so do not enable a different
polkit agent.

The control center needs two settings in `configuration/default.nix`:
`services.tlp.pd` for the power mode, and the Tailscale operator.

The NixOS module of Tatami adds the lock screen and the login screen. greetd
starts `tatami login`. `Mod+Alt+L` and swayidle start `tatami lock`, also in
Niri. Both use the bundled picture, not the wallpaper.

The login screen has two sessions: Niri, and Tatami with its own compositor. Both
use the same services, except that the compositor starts the core and the shell
in a Tatami session. If Tatami has a problem, log out and select Niri. The log is
in `journalctl -t tatami`. If the login screen does not work, press `Ctrl+Alt+F2`
and log in there; its log is in `journalctl -u greetd`.

To update it, push to `github:iceice666/tatami`, then run `just update tatami`.

## Appearance scheduling

`home/gui.nix` uses Home Manager's `services.darkman` with coarse Taipei
coordinates, exposes darkman through the XDG Settings portal, and runs
GTK/GNOME color-scheme scripts on sunrise/sunset transitions.

## Wallpaper rotation

`home/wallpaper.nix`. `host.nix` lists the set as `desktopWallpapers` (files
under `assets/`, unique stems); `desktopWallpaper` is the source of the static
themegen render. Every wallpaper gets its own themegen render plus
`Themegen{,-dark}` GTK theme dirs at build time.

The `framework-wallpaper` helper copies the chosen bundle to
`~/.local/state/themegen/current`, which all themegen Home Manager links point
at, then reloads apps (darkman appearance links, GTK name bounce, link nudges
for med/Equibop dir watchers, kitty `SIGUSR1`, fish `themegen_generation`
uvar, Tatami color reload, `awww img`). The darkman hook rotates to a random different
wallpaper only when the mode actually changes (sunrise/sunset or a manual
toggle); logins and `just switch` keep the current one. `framework-wallpaper
next` rotates manually. awww replaces swaybg. libadwaita apps pick up new colors
only after restarting.

## Reinstallation

`just framework-iso` builds the `framework-installer` host without activating
it. Its source snapshot includes tracked encrypted secrets but never identities.
`scripts/framework-install` requires a local console, UEFI, an unused whole
disk, an explicit swap size and exact erasure confirmation; it dry-runs the
online build plan before wiping, then builds into the target disk store after
erasure. It creates the existing Btrfs subvolumes and patches only the installed
source copy's EFI UUID to `NIXOS_BOOT`. No destructive command runs on boot.

Run `just framework-install-test` for safe fixture tests; never execute the
destructive path on a real host as validation. See
`../framework-installer/README.md` for backups, credential recovery, and
disposable UEFI VM validation.
