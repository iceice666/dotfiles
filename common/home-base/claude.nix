{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Canonical source lives alongside this module under ./claude/
  # mkOutOfStoreSymlink keeps the targets writable so Claude Code can update
  # settings.json in place, and edits to dotfiles are reflected immediately.
  dotfilesHome = "${config.home.homeDirectory}/dotfiles/common/home-base/claude";

  # The team directory is selected with CLAUDE_CONFIG_DIR. Login, history, and
  # MCP servers stay separate in each directory's own unmanaged state.
  teamDir = ".claude-team";
  configDirs = [
    ".claude"
    teamDir
  ];

  managedFiles = [
    "settings.json"
    "statusline.sh"
  ];

  mkConfigDir =
    dir:
    map (file: {
      name = "${dir}/${file}";
      value = {
        source = config.lib.file.mkOutOfStoreSymlink "${dotfilesHome}/${file}";
        force = true;
      };
    }) managedFiles
    ++ [
      {
        name = "${dir}/CLAUDE.md";
        value = {
          source = ./agent-instructions.md;
          force = true;
        };
      }
    ];

  # agent-skills.nix and browser.nix already link these into ~/.claude/skills.
  mkTeamSkill = skill: {
    name = "${teamDir}/skills/${skill}";
    value = {
      source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.skills/${skill}";
      force = true;
    };
  };
  teamSkills = builtins.attrNames (builtins.readDir ./agent-skills/skills);
in
{
  home.packages = [ pkgs.claude-code-bin ];

  home.file = builtins.listToAttrs (
    lib.concatMap mkConfigDir configDirs ++ map mkTeamSkill teamSkills
  );

  # Ensure statusline.sh is executable in the dotfiles source.
  home.activation.claude-statusline-executable = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    chmod +x "${dotfilesHome}/statusline.sh" 2>/dev/null || true
  '';

  # Drop launchers left by Claude Code's native self-installer or earlier
  # generations so the Nix-managed binary on PATH is the only `claude`.
  home.activation.claude-remove-managed-shim = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    claude_shim="${config.home.homeDirectory}/.local/bin/claude"
    claude_target="$(${pkgs.coreutils}/bin/readlink "$claude_shim" 2>/dev/null || true)"

    case "$claude_target" in
      /nix/store/*-claude-code-bin-*/bin/claude|"${config.home.homeDirectory}/.local/share/claude/"*)
        ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
          /usr/bin/chflags -h nouchg "$claude_shim"
        ''}
        ${pkgs.coreutils}/bin/rm -f "$claude_shim"
        ;;
    esac
  '';
}
