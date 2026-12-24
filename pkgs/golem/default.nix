{
  lib,
  stdenv,
  autoPatchelfHook,
  beamPackages,
  cargo,
  fetchurl,
  git,
  gleam,
  gnutar,
  coreutils,
  lld,
  makeWrapper,
  rustPlatform,
  rustc,
  src,
}:

let
  # gleam.toml, manifest.toml and Cargo.lock pin every dependency by checksum,
  # so nothing here needs a hash of its own except through those files.
  gleamToml = lib.importTOML "${src}/core/gleam.toml";
  hexPackages = (lib.importTOML "${src}/core/manifest.toml").packages;

  fetchHexPackage =
    package:
    assert lib.assertMsg (package.source == "hex") "golem: ${package.name} does not come from Hex";
    fetchurl {
      url = "https://repo.hex.pm/tarballs/${package.name}-${package.version}.tar";
      sha256 = lib.toLower package.outer_checksum;
    };

  # Wasmex loads a precompiled NIF; its Hex package pins the same checksums.
  wasmexVersion = (lib.findFirst (p: p.name == "wasmex") null hexPackages).version;
  wasmexNif =
    {
      "aarch64-linux" = {
        target = "aarch64-unknown-linux-gnu";
        sha256 = "62ff04206472e6c8f470ae5a85e2dd9e8bdb2e7b7fa17939b93d11e33ded343e";
      };
      "x86_64-linux" = {
        target = "x86_64-unknown-linux-gnu";
        sha256 = "b85acda610b8023762f6c2b6344dc5ddbc09711633ab313f538250550da34588";
      };
    }
    .${stdenv.hostPlatform.system}
      or (throw "golem: unsupported platform ${stdenv.hostPlatform.system}");
  wasmexNifFile = "libwasmex-v${wasmexVersion}-nif-2.15-${wasmexNif.target}.so.tar.gz";
  wasmexNifArchive = fetchurl {
    url = "https://github.com/tessi/wasmex/releases/download/v${wasmexVersion}/${wasmexNifFile}";
    inherit (wasmexNif) sha256;
  };

  inherit (beamPackages) elixir erlang hex;
  # esqlite builds its NIF with the port compiler plugin.
  rebar3 = beamPackages.rebar3WithPlugins { plugins = [ beamPackages.pc ]; };

  # The WASM plugins, as `cargo build` leaves them in the checkout.
  plugins = stdenv.mkDerivation {
    pname = "golem-plugins";
    inherit (gleamToml) version;
    inherit src;

    cargoDeps = rustPlatform.importCargoLock { lockFile = "${src}/Cargo.lock"; };
    nativeBuildInputs = [
      cargo
      lld
      rustPlatform.cargoSetupHook
      rustc
    ];
    env.CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_LINKER = "wasm-ld";

    buildPhase = ''
      runHook preBuild
      cargo build --offline --release --target wasm32-unknown-unknown
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm644 -t "$out" target/wasm32-unknown-unknown/release/*.wasm
      runHook postInstall
    '';
    dontFixup = true;
  };
in
stdenv.mkDerivation {
  pname = "golem";
  inherit (gleamToml) version;
  inherit src;

  nativeBuildInputs = [
    autoPatchelfHook
    elixir
    erlang
    gleam
    makeWrapper
    rebar3
  ];
  buildInputs = [ stdenv.cc.cc.lib ];

  env = {
    ELIXIR_ERL_OPTIONS = "+fnu";
    LANG = "C.UTF-8";
    MIX_PATH = "${hex}/lib/erlang/lib/hex-${hex.version}/ebin";
  };

  # Lay out the Hex packages the way `gleam deps download` does.
  postConfigure = ''
    export HOME="$TMPDIR/home"
    export RUSTLER_PRECOMPILED_GLOBAL_CACHE_PATH="$TMPDIR/nif"
    mkdir -p "$HOME" "$RUSTLER_PRECOMPILED_GLOBAL_CACHE_PATH" core/build/packages
    cp ${wasmexNifArchive} "$RUSTLER_PRECOMPILED_GLOBAL_CACHE_PATH/${wasmexNifFile}"

    ${lib.concatMapStringsSep "\n" (package: ''
      mkdir core/build/packages/${package.name}
      tar -xOf ${fetchHexPackage package} contents.tar.gz \
        | tar -xz -C core/build/packages/${package.name}
    '') hexPackages}
    {
      echo '[packages]'
      ${lib.concatMapStringsSep "\n" (p: "echo '${p.name} = \"${p.version}\"'") hexPackages}
      echo
      echo '[git]'
    } > core/build/packages/packages.toml
  '';

  buildPhase = ''
    runHook preBuild

    (cd core && gleam export erlang-shipment)

    runHook postBuild
  '';

  # The core finds the plugins and the SDK relative to its working directory
  # (`../plugins`, `../target`), so keep the layout of the checkout.
  installPhase = ''
    runHook preInstall

    root="$out/share/golem"
    release=target/wasm32-unknown-unknown/release
    mkdir -p "$root/core" "$(dirname "$root/$release")" "$out/lib"
    cp -r plugins sdk "$root/"
    ln -s ${plugins} "$root/$release"
    cp -rL core/build/erlang-shipment "$out/lib/golem"

    # Paths given on the command line must be absolute: the wrapper changes
    # the working directory.
    makeWrapper ${erlang}/bin/erl "$out/bin/golem" \
      --chdir "$root/core" \
      --set-default LANG C.UTF-8 \
      --prefix PATH : ${
        lib.makeBinPath [
          coreutils
          git
          gnutar
        ]
      } \
      --add-flags "+fnu -pa $out/lib/golem/*/ebin ${elixir}/lib/elixir/lib/{elixir,logger}/ebin" \
      --add-flags "-eval 'golem@@main:run(golem)' -noshell -extra"

    runHook postInstall
  '';

  dontStrip = true;

  passthru = { inherit plugins; };

  meta = {
    description = "Personal assistant with a Gleam core and WASM plugins";
    homepage = "https://github.com/iceice666/golem";
    mainProgram = "golem";
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
}
