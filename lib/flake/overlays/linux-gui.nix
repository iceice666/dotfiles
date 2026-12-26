{ inputs }:

final: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
  harness = final.callPackage (inputs.harness + /nix/package.nix) { };
  niri-scratchpad-helper = final.callPackage (inputs."niri-scratchpad-helper" + /src/drv.nix) { };
}
