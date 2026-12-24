# Golem, the personal assistant (https://github.com/iceice666/golem).
#
# The assistant's Claude Code runs share the service account, so that account
# owns nothing but Golem's own state. See "Golem" in hosts/lumo/README.md.
{
  config,
  dotfiles,
  lab,
  lib,
  pkgs,
  unstablePkgs,
  ...
}:

let
  user = "golem";
  dataDir = "/var/lib/golem";
  runDir = "/run/lumo-golem";
  configFile = "${runDir}/golem.toml";
  database = "${dataDir}/golem.db";

  httpTokenPath = config.sops.secrets.golem-http-token.path;
  phoneTokenPath = config.sops.secrets.golem-phone-token.path;

  settings = (pkgs.formats.toml { }).generate "golem.toml" {
    backend = {
      claude = lib.getExe pkgs.claude-code-bin;
      workspaces = "${dataDir}/work";
      env.DISABLE_AUTOUPDATER = "1";
    };
    http = {
      port = lab.ports.golem;
      token = "@httpToken@";
    };
    clients.phone = {
      token_file = "${runDir}/phone-token";
      scopes = [
        "read"
        "send"
        "answer"
        "memory"
        "work"
      ];
    };
    tools.port = lab.ports.golemTools;
    plugins.repo = "${dataDir}/plugins.git";
    build = {
      dir = "${dataDir}/build";
      vendor = "${dataDir}/vendor";
    };
  };

  # Runs a command as the service account with only what Golem needs in its
  # environment. `lumo-golem-run claude auth login` logs the account in.
  run = pkgs.writeShellScriptBin "lumo-golem-run" ''
    set -eu
    cd ${dataDir}
    umask 0077
    set -- ${pkgs.coreutils}/bin/env -i \
      HOME=${dataDir} \
      USER=${user} \
      LANG=C.UTF-8 \
      TZ=Asia/Taipei \
      TERM="''${TERM:-dumb}" \
      DISABLE_AUTOUPDATER=1 \
      PATH=${
        lib.makeBinPath [
          unstablePkgs.golem
          pkgs.claude-code-bin
          pkgs.git
          pkgs.gnutar
          pkgs.coreutils
        ]
      }:/usr/bin:/bin \
      "$@"
    if [ "$(${pkgs.coreutils}/bin/id -u)" -eq 0 ]; then
      exec ${pkgs.util-linux}/bin/setpriv --reuid ${user} --regid ${user} \
        --init-groups --bounding-set -all --inh-caps -all --no-new-privs -- "$@"
    fi
    exec "$@"
  '';

  golemService = pkgs.writeText "lumo-golem" ''
    #!/sbin/openrc-run
    name="lumo-golem"
    description="Lumo Golem personal assistant"
    supervisor=supervise-daemon
    command="${lib.getExe run}"
    command_args="golem serve --db ${database} --config ${configFile}"
    command_user="${user}:${user}"
    directory="${dataDir}"
    no_new_privs=yes
    output_log="/var/log/lumo/golem.log"
    error_log="/var/log/lumo/golem.log"
    respawn_delay=5
    respawn_max=0

    depend() {
      need net
      before lumo-traefik
    }

    start_pre() {
      checkpath -d -m 0755 -o root:root /var/log/lumo
      checkpath -f -m 0640 -o ${user}:${user} /var/log/lumo/golem.log
      checkpath -d -m 0700 -o ${user}:${user} ${dataDir}
      # Root-owned, so the assistant can read its settings but not change them.
      checkpath -d -m 0750 -o root:${user} ${runDir}

      install -m 0440 -o root -g ${user} '${phoneTokenPath}' ${runDir}/phone-token
      install -m 0600 -o root -g root ${settings} ${configFile}
      ${lib.getExe pkgs.replace-secret} '@httpToken@' '${httpTokenPath}' ${configFile} || return 1
      chown root:${user} ${configFile}
      chmod 0440 ${configFile}
    }
  '';
in
{
  home.packages = [ run ];

  sops.secrets = {
    golem-http-token = {
      sopsFile = dotfiles + /sensitive/hosts/lumo/golem.yaml;
      key = "httpToken";
      mode = "0400";
    };

    golem-phone-token = {
      sopsFile = dotfiles + /sensitive/hosts/lumo/golem.yaml;
      key = "phoneToken";
      mode = "0400";
    };
  };

  home.activation.lumoGolem = lib.hm.dag.entryAfter [ "lumoDirectories" "sopsAlpine" ] ''
    if ! /usr/bin/getent group ${user} >/dev/null; then
      /usr/sbin/addgroup -S ${user}
    fi
    if ! /usr/bin/id ${user} >/dev/null 2>&1; then
      /usr/sbin/adduser -S -D -H -h ${dataDir} -s /sbin/nologin -G ${user} ${user}
    fi

    install -Dm755 ${golemService} /etc/init.d/lumo-golem
    /sbin/rc-update add lumo-golem default
    /sbin/rc-service lumo-golem restart
  '';
}
