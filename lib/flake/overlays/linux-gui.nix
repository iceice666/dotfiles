{ inputs }:

final: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  harness = final.callPackage (inputs.harness + /nix/package.nix) { };
  niri-scratchpad-helper = final.callPackage (inputs."niri-scratchpad-helper" + /src/drv.nix) { };

  # Version 0.8.3 stops when the compositor removes a global that it never got. Tatami did this
  # at the end of an AI agent. Remove this with the next release.
  xwayland-satellite = prev.xwayland-satellite.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      (final.fetchpatch {
        name = "ignore-removal-of-unknown-globals.patch";
        url = "https://github.com/Supreeeme/xwayland-satellite/commit/79aaba68930a674540f7deac8a5dd6106cf15dd7.patch";
        hash = "sha256-IqhWwavs8UgLpRndOTLDsbuMbdGm2cxkqbf5QoB0dVs=";
      })
    ];
  });
}
