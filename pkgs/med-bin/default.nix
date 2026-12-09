{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  unzip,
  dpkg,
  autoPatchelfHook,
  libGL,
  libxcb,
  libxkbcommon,
  vulkan-loader,
  wayland,
}:

let
  pname = "med-bin";
  version = "0.2.10";

  srcs = {
    "aarch64-darwin" = fetchurl {
      url = "https://github.com/iceice666/med/releases/download/v${version}/med_${version}_aarch64.app.zip";
      hash = "sha256-gYlhUUfK0Me+pGbA2gvd9PGAr2LPCnpQEMpqvYWs6t8=";
    };

    "x86_64-linux" = fetchurl {
      url = "https://github.com/iceice666/med/releases/download/v${version}/med_${version}_amd64.deb";
      hash = "sha256-kHrCfN0PBu0w0zlZ/VKN5Q1/OZIUwn87nYkY5zC+FE0=";
    };

    "aarch64-linux" = fetchurl {
      url = "https://github.com/iceice666/med/releases/download/v${version}/med_${version}_arm64.deb";
      hash = "sha256-EJrv5OuHiq+ZQ9NymWsCYCtrv3PbYq3Hf3o+F9n7Ii0=";
    };
  };

  src =
    srcs.${stdenv.hostPlatform.system}
      or (throw "med-bin: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  inherit pname version src;

  # nixpkgs' dpkg unpack hook extracts the .deb into ./root.
  sourceRoot = if stdenv.hostPlatform.isDarwin then "." else "root";
  dontConfigure = true;
  dontBuild = true;

  nativeBuildInputs =
    if stdenv.hostPlatform.isDarwin then
      [
        makeWrapper
        unzip
      ]
    else
      [
        dpkg
        autoPatchelfHook
      ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    libxcb
    libxkbcommon
    stdenv.cc.cc.lib
  ];

  # GPUI dlopens its graphics and Wayland libraries at run time.
  runtimeDependencies = lib.optionals stdenv.hostPlatform.isLinux [
    libGL
    libxkbcommon
    vulkan-loader
    wayland
  ];

  # The macOS bundle is ad-hoc signed; fixup would break its seal.
  dontFixup = stdenv.hostPlatform.isDarwin;

  installPhase =
    if stdenv.hostPlatform.isDarwin then
      ''
        runHook preInstall

        mkdir -p "$out/Applications" "$out/bin"
        cp -R med.app "$out/Applications/"
        makeWrapper "$out/Applications/med.app/Contents/MacOS/med" "$out/bin/med"

        completions="$out/Applications/med.app/Contents/Resources/completions"
        install -Dm644 "$completions/med.bash" "$out/share/bash-completion/completions/med"
        install -Dm644 "$completions/_med" "$out/share/zsh/site-functions/_med"
        install -Dm644 "$completions/med.fish" "$out/share/fish/vendor_completions.d/med.fish"

        runHook postInstall
      ''
    else
      ''
        runHook preInstall

        mkdir -p "$out"
        cp -R usr/. "$out/"
        chmod +x "$out/bin/med"
        # The packaged entry starts med without the files it is asked to open.
        substituteInPlace "$out/share/applications/med.desktop" \
          --replace-fail "Exec=med " "Exec=med %F"

        runHook postInstall
      '';

  meta = {
    description = "Prebuilt release binaries of med, a modal code editor built on GPUI";
    homepage = "https://github.com/iceice666/med";
    changelog = "https://github.com/iceice666/med/releases/tag/v${version}";
    license = lib.licenses.mit;
    mainProgram = "med";
    platforms = builtins.attrNames srcs;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
