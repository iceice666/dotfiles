{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Out-of-store links keep the config writable: med's own writes
  # (plugins.lock, :install_default_config) land in the repo.
  dotfilesMed = "${config.home.homeDirectory}/dotfiles/common/home-gui/med";

  # themes/themegen.json comes from themegen, so files are linked one by one.
  managedFiles = [
    "init.mlisp"
    "commands.mlisp"
    "keys.mlisp"
    "lsp.mlisp"
    "options.mlisp"
    "statusline.mlisp"
    "titlebar.mlisp"
    "vim.mlisp"
    "plugins.lock"
    "themes/catppuccin.json"
  ];

  # med's CLI is the GUI binary. On macOS, start the copied app bundle so a
  # /nix/store bundle is never launched (see unregisterStoreApps on m5pro).
  medLauncher =
    if pkgs.stdenv.hostPlatform.isDarwin then
      lib.hiPrio (
        pkgs.writeShellApplication {
          name = "med";
          text = ''
            app="$HOME/Applications/Home Manager Apps/med.app/Contents/MacOS/med"
            if [ -x "$app" ]; then
              exec "$app" "$@"
            fi
            exec ${lib.getExe pkgs.med-bin} "$@"
          '';
        }
      )
    else
      pkgs.med-bin;

  gvimWrapper = pkgs.writeShellApplication {
    name = "gvim";
    text = ''
      exec ${lib.getExe medLauncher} "$@"
    '';
  };
in
{
  home.packages = [
    pkgs.med-bin
    medLauncher
    gvimWrapper
  ];

  home.sessionVariables.VISUAL = lib.mkForce "med -w";

  home.file = builtins.listToAttrs (
    map (file: {
      name = ".config/med/${file}";
      value = {
        source = config.lib.file.mkOutOfStoreSymlink "${dotfilesMed}/${file}";
        force = true;
      };
    }) managedFiles
  );
}
