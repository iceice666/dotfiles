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
  # A Verilog module drawn as an SVG schematic, for med's
  # user.verilog-schematic. The directory's other sources are read too, so
  # instantiated submodules resolve; testbenches (*_tb.*, tb_*) are skipped.
  verilogSchematic = pkgs.writeShellApplication {
    name = "verilog-schematic";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gnused
      pkgs.yosys
      pkgs.netlistsvg
    ];
    text = ''
      if [ $# -lt 1 ] || [ $# -gt 2 ]; then
        echo "usage: verilog-schematic <file.v|file.sv> [top-module]" >&2
        exit 2
      fi

      file=$(realpath "$1")
      top=''${2:-$(sed -nE 's/^[[:space:]]*module[[:space:]]+([A-Za-z_][A-Za-z0-9_$]*).*/\1/p' "$file" | head -n 1)}
      if [ -z "$top" ]; then
        echo "verilog-schematic: no module in $file" >&2
        exit 1
      fi

      sources=("$file")
      while IFS= read -r -d "" source; do
        [ "$source" = "$file" ] || sources+=("$source")
      done < <(find "$(dirname "$file")" -maxdepth 1 -type f \
        \( -name '*.v' -o -name '*.sv' \) \
        ! -name '*_tb.*' ! -name 'tb_*' -print0 | sort -z)

      out="''${XDG_CACHE_HOME:-$HOME/.cache}/verilog-schematic"
      mkdir -p "$out"
      # A new name each run, so an image tab never shows a stale drawing.
      rm -f "$out/$top".*.json "$out/$top".*.svg
      stamp=$(date +%s)
      json="$out/$top.$stamp.json"
      svg="$out/$top.$stamp.svg"

      yosys -q -p "prep -top $top; write_json $json" "''${sources[@]}" >&2

      # netlistsvg recurses once per connected bit, which overflows node's
      # default stack on wide buses. The larger stack stays under the 8 MiB
      # thread stack.
      if ! errors=$(${lib.getExe pkgs.nodejs} --stack-size=4000 \
        ${pkgs.netlistsvg}/lib/node_modules/netlistsvg/bin/netlistsvg.js \
        "$json" -o "$svg" 2>&1 >/dev/null); then
        echo "$errors" >&2
        # Last, so med's status line shows the cause rather than node's version.
        echo "netlistsvg: $(grep -m 1 -E '^[A-Za-z]*Error' <<<"$errors" || echo failed)" >&2
        exit 1
      fi
      echo "$svg"
    '';
  };
in
{
  home.packages = [
    pkgs.med-bin
    medLauncher
    gvimWrapper
    pkgs.yosys
    pkgs.netlistsvg
    verilogSchematic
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
