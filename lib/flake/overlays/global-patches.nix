{ }:

final: prev: {
  # Explicit consumers use this bundle without rebuilding the entire package set.
  dotfiles-cacert = prev.cacert.override {
    blacklist = import ../../tls-ca-blacklist.nix prev.cacert.version;
  };

  # Fails closed if an upstream bundle reintroduces a distrusted root. Kept out
  # of dotfiles-cacert itself so its hash (and the Node overlay) stays cached.
  dotfiles-cacert-distrust-check =
    final.runCommand "dotfiles-cacert-distrust-check" { nativeBuildInputs = [ final.openssl ]; }
      ''
        bash ${../../../scripts/tests/check-cacert-distrust.sh} \
          ${final.dotfiles-cacert}/etc/ssl/certs/ca-no-trust-rules-bundle.crt
        touch "$out"
      '';

  # Temporary stable pin until nixpkgs ships a Bun that includes the CA
  # revocations (oven-sh/bun#46159, first released in 1.4.4).
  bun = prev.bun.overrideAttrs (old: {
    version = "1.4.5";
    src =
      let
        sources = {
          aarch64-darwin = {
            file = "bun-darwin-aarch64.zip";
            hash = "sha256-tda8LhPK8U5XyJZh6J79Bz/xYWW0G/5DiCYWQQYJzRA=";
          };
          aarch64-linux = {
            file = "bun-linux-aarch64.zip";
            hash = "sha256-GGVqO/DqVkH1eWrkITt1JVV5pwoP3tLzN5M3hVaM34Q=";
          };
          x86_64-linux = {
            file = "bun-linux-x64-baseline.zip";
            hash = "sha256-3LI6GKHC//EtV7zvaW27tC62f94p9DgW7LWVRZokxGM=";
          };
          x86_64-darwin = {
            file = "bun-darwin-x64-baseline.zip";
            hash = "sha256-+wEhc5p+gOdRG2v+TSEWQitIuhigE6yt7wxCU0jpWJE=";
          };
        };
        source = sources.${final.stdenv.hostPlatform.system};
      in
      final.fetchurl {
        url = "https://github.com/oven-sh/bun/releases/download/bun-v1.4.5/${source.file}";
        inherit (source) hash;
      };
    meta = old.meta // {
      changelog = "https://github.com/oven-sh/bun/releases/tag/bun-v1.4.5";
    };
  });

  # Strips -linkmode=external from the Makefile — build fix for direnv on macOS.
  direnv = prev.direnv.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      for makefile in Makefile GNUmakefile; do
        if [ -f "$makefile" ]; then
          substituteInPlace "$makefile" --replace "-linkmode=external" ""
        fi
      done
    '';
  });
}
