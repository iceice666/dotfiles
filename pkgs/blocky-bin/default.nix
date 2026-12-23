{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  pname = "blocky-bin";
  version = "0.38.0";

  srcs = {
    "aarch64-darwin" = fetchurl {
      url = "https://github.com/0xERR0R/blocky/releases/download/v${version}/blocky_v${version}_Darwin_arm64.tar.gz";
      hash = "sha256-VbgoFj1mctwxCflWwds/XbbVK985f2AGDVvtZVQdbYQ=";
    };

    "aarch64-linux" = fetchurl {
      url = "https://github.com/0xERR0R/blocky/releases/download/v${version}/blocky_v${version}_Linux_arm64.tar.gz";
      hash = "sha256-Ff6Awf1BNu+npQZnh3IL0KTRcEZafRW+DXzeMKzhH9I=";
    };
    "x86_64-linux" = fetchurl {
      url = "https://github.com/0xERR0R/blocky/releases/download/v${version}/blocky_v${version}_Linux_x86_64.tar.gz";
      hash = "sha256-IoETA+Bt57auj0FE5wFs/NKiLiJIqlwDzCiPcC02lTY=";
    };
  };

  src =
    srcs.${stdenvNoCC.hostPlatform.system}
      or (throw "blocky-bin: unsupported platform ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  inherit pname version src;

  sourceRoot = ".";

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 blocky "$out/bin/blocky"

    runHook postInstall
  '';

  meta = {
    description = "Official prebuilt Blocky DNS proxy release binary";
    homepage = "https://github.com/0xERR0R/blocky";
    changelog = "https://github.com/0xERR0R/blocky/releases/tag/v${version}";
    license = lib.licenses.asl20;
    mainProgram = "blocky";
    platforms = builtins.attrNames srcs;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
