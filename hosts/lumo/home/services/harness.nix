{
  config,
  dotfiles,
  lab,
  lib,
  pkgs,
  ...
}:

let
  stateDir = "/var/lib/harness";
  # The standalone HM sops module cannot set owners, so start_pre (root) stages
  # copies that the service account can read.
  runDir = "/run/lumo-harness";
  sopsFile = dotfiles + /sensitive/hosts/lumo/harness.yaml;

  proxySecretPath = config.sops.secrets.harness-proxy-secret.path;
  opencodeKeyPath = config.sops.secrets.harness-opencode-api-key.path;

  harnessConfig = pkgs.writeText "harness.config.ts" ''
    import { bubblewrap, defineConfig, opencode } from "${pkgs.harness}/lib/harness/src/index.ts";

    export default defineConfig({
      // The key is in OPENCODE_GO_API_KEY. For example `go/glm-5.3-flash`.
      models: { go: opencode() },
      sandbox: bubblewrap(),
    });
  '';

  # Keeps the key out of argv and of the init script.
  harnessWrapper = pkgs.writeShellScript "lumo-harness-wrapper" ''
    set -eu
    export HOME=${stateDir}
    OPENCODE_GO_API_KEY="$(tr -d '\r\n' < ${runDir}/opencode-api-key)"
    export OPENCODE_GO_API_KEY
    exec ${lib.getExe pkgs.harness} ui \
      --config ${harnessConfig} \
      --workflows ${stateDir}/workflows \
      --port ${toString lab.ports.harness} \
      --no-open \
      --address ${lab.urls.harness} \
      --forward-auth iceice666 \
      --secret-file ${runDir}/proxy-secret \
      --machines 127.0.0.1:${toString lab.ports.harnessNodes} \
      --machines-address ${lab.urls.harness}/nodes
  '';

  harnessService = pkgs.writeText "lumo-harness" ''
    #!/sbin/openrc-run
    name="lumo-harness"
    description="Lumo agent harness"
    supervisor=supervise-daemon
    command="${harnessWrapper}"
    command_user="harness:harness"
    directory="${stateDir}"
    umask=0077
    output_log="/var/log/lumo/harness.log"
    error_log="/var/log/lumo/harness.log"
    respawn_delay=5
    respawn_max=0

    depend() {
      need net
      before lumo-traefik
    }

    start_pre() {
      checkpath -d -m 0755 -o root:root /var/log/lumo
      checkpath -f -m 0640 -o harness:harness /var/log/lumo/harness.log
      checkpath -d -m 0700 -o harness:harness ${stateDir}
      checkpath -d -m 0700 -o harness:harness ${runDir}
      install -m 0400 -o harness -g harness '${proxySecretPath}' ${runDir}/proxy-secret
      install -m 0400 -o harness -g harness '${opencodeKeyPath}' ${runDir}/opencode-api-key
    }
  '';
in
{
  sops.secrets = {
    # Traefik sends it too; see edge/traefik.nix.
    harness-proxy-secret = {
      inherit sopsFile;
      key = "proxySecret";
      mode = "0400";
    };

    harness-opencode-api-key = {
      inherit sopsFile;
      key = "opencodeApiKey";
      mode = "0400";
    };
  };

  home.packages = [ pkgs.harness ];

  home.activation.lumoHarness = lib.hm.dag.entryAfter [ "lumoDirectories" "sopsAlpine" ] ''
    if ! /usr/bin/getent group harness >/dev/null; then
      /usr/sbin/addgroup -S harness
    fi
    if ! /usr/bin/id harness >/dev/null 2>&1; then
      /usr/sbin/adduser -S -D -H -h ${stateDir} -s /sbin/nologin -G harness harness
    fi

    # A restart ends running jobs, so only do it after a change.
    if ! cmp -s ${harnessService} /etc/init.d/lumo-harness \
      || ! cmp -s '${proxySecretPath}' ${runDir}/proxy-secret \
      || ! cmp -s '${opencodeKeyPath}' ${runDir}/opencode-api-key \
      || ! /sbin/rc-service lumo-harness status >/dev/null 2>&1; then
      install -Dm755 ${harnessService} /etc/init.d/lumo-harness
      /sbin/rc-update add lumo-harness default
      /sbin/rc-service lumo-harness restart
    fi
  '';
}
