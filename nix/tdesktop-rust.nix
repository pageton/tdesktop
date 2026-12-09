# The tdesktop_rust umbrella archive: every Rust library the CMake build
# links (tlottie, wallet-engine, tinyasr, tinylid, tmath, tmarkdown) built
# into one staticlib, plus the generated C++ binding for wallet_engine.
# Mirrors the `tdesktop_rust` stage of Telegram/build/prepare/prepare.py and
# the centos_env Dockerfile: one archive because a Rust staticlib carries a
# full copy of the Rust standard library, so separate archives would define
# the runtime symbols twice. The single archive satisfies every
# cmake/external/<lib>/CMakeLists.txt: once the desktop-app::
# external_tdesktop_rust target exists, each one skips its own find_library
# and only needs its headers under <prefix>/include/<lib>/.
#
# Sources and the umbrella Cargo.toml/Cargo.lock are pinned to the revisions
# upstream's prepare.py pins; bump them together with the version comment in
# that stage when updating.
{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  rustPlatform,
  cargo,
  rustc,
}:

let
  # desktop-app/patches revision holding the umbrella manifest, lock and the
  # wallet-engine patch that prepare.py applies.
  patchesRev = "f7397eae1c8582ae8d177df3e68ec2d1a830cd4c";
  patchesRaw = "https://raw.githubusercontent.com/desktop-app/patches/${patchesRev}";
  umbrellaCargoToml = fetchurl {
    url = "${patchesRaw}/tdesktop_rust/Cargo.toml";
    hash = "sha256-zEoNBpoT0djLcjh18DVQjvmKYEYB2Z2BZYPoGxjvjlc=";
  };
  umbrellaCargoLock = fetchurl {
    url = "${patchesRaw}/tdesktop_rust/Cargo.lock";
    hash = "sha256-ygRKfuI+18uDrLDwLOTriSFNTJab4a6aEBQd0BM3KLs=";
  };
  walletEnginePatch = fetchurl {
    url = "${patchesRaw}/wallet-engine.patch";
    hash = "sha256-GbDbGYcyiBxIiAJhlkPLLHG5XQYPFFivZ9QeUBQAB+Y=";
  };

  # The library revisions are the ones pinned in prepare.py.
  tlottie = fetchFromGitHub {
    owner = "dkaraush";
    repo = "tlottie";
    rev = "92df98dc209bc39b1e567ec74a8c86a0af5239de";
    hash = "sha256-WtYyyf7AL+jtYY368X26PTnKSBUSZ9+IZjod/T5Oceg=";
  };
  walletEngine = fetchFromGitHub {
    owner = "i582";
    repo = "wallet-engine";
    rev = "e59e0d89d7ee90c388bf36e3334c5b276f396697";
    hash = "sha256-729W7YCjkUCdL8Xk8BPHKdjpK6F+x1C9wnk/17TGhx4=";
  };
  tinyasr = fetchFromGitHub {
    owner = "dkaraush";
    repo = "tinyasr";
    rev = "e034289132667fa8e87dd8d474a4dc59d447b2dc";
    hash = "sha256-7dLdnG+XDUqfY5zned139Jk80sMcl0VduXx1MCyRYwc=";
  };
  tinylid = fetchFromGitHub {
    owner = "dkaraush";
    repo = "tinylid";
    rev = "dc720ee2289ff0cbf5959a888294be1b928ac072";
    hash = "sha256-TkcjSxOD2fCSXPLwhI7aHKNgEakmUAm6DGlMpLxSuRQ=";
  };
  tmath = fetchFromGitHub {
    owner = "desktop-app";
    repo = "tmath";
    rev = "07d318749f99f6fb876d94191fb816595eb32eb3";
    hash = "sha256-Ce1x3Xhawp0h5wSi3GDwrxDMD7jMCIXygvD5XwFSOKs=";
  };
  tmarkdown = fetchFromGitHub {
    owner = "desktop-app";
    repo = "tmarkdown";
    rev = "dd7cf4866be733acc1e22becc257143f4720c198";
    hash = "sha256-CUKGiB0XCuGtEI50Ebmkr4aIX1GH+FdC8PpeunYGxU4=";
  };

  # The C++ binding generator, a workspace member of wallet-engine. The
  # binding itself is generated below against the umbrella cdylib.
  uniffi-bindgen-cpp = rustPlatform.buildRustPackage {
    pname = "uniffi-bindgen-cpp";
    version = "0-unstable-2026-12-03";
    src = walletEngine;
    sourceRoot = "source/bindgen/cpp";
    cargoLock.lockFile = "${walletEngine}/bindgen/cpp/Cargo.lock";
    cargoBuildFlags = [
      "-p"
      "uniffi-bindgen-cpp"
    ];
    doCheck = false;
  };

  walletEnginePatched = stdenv.mkDerivation {
    name = "wallet-engine-patched";
    src = walletEngine;
    patches = [ walletEnginePatch ];
    installPhase = ''
      runHook preInstall
      cp -r . $out
      runHook postInstall
    '';
  };

in
stdenv.mkDerivation {
  pname = "tdesktop_rust";
  version = "0.1.0";

  nativeBuildInputs = [
    cargo
    rustc
    rustPlatform.cargoSetupHook
    uniffi-bindgen-cpp
  ];

  cargoRoot = "tdesktop_rust";
  cargoDeps = rustPlatform.importCargoLock {
    lockFile = umbrellaCargoLock;
  };

  # The umbrella crate ships only in the desktop-app/patches repository; the
  # [lib] crate-type line is added here so a plain cargo build emits both the
  # staticlib (linked into Telegram) and the cdylib (read by the binding
  # generator), which prepare.py otherwise passes to `cargo rustc`.
  unpackPhase = ''
    runHook preUnpack
    mkdir -p tlottie wallet-engine tinyasr tinylid tmath tmarkdown tdesktop_rust/src
    cp -r ${tlottie}/. tlottie/
    cp -r ${walletEnginePatched}/. wallet-engine/
    cp -r ${tinyasr}/. tinyasr/
    cp -r ${tinylid}/. tinylid/
    cp -r ${tmath}/. tmath/
    cp -r ${tmarkdown}/. tmarkdown/
    chmod -R u+w .
    cp ${umbrellaCargoToml} tdesktop_rust/Cargo.toml
    cp ${umbrellaCargoLock} tdesktop_rust/Cargo.lock
    chmod u+w tdesktop_rust/Cargo.toml tdesktop_rust/Cargo.lock
    printf '\n[lib]\ncrate-type = ["staticlib", "cdylib"]\n' >> tdesktop_rust/Cargo.toml
    printf 'pub use ::tlottie;\npub use ::wallet_engine;\npub use ::tinyasr;\npub use ::tinylid;\npub use ::tmath_c;\npub use ::tmarkdown_c;\n' > tdesktop_rust/src/lib.rs
    runHook postUnpack
  '';

  buildPhase = ''
    runHook preBuild
    (cd tdesktop_rust && cargo build --offline --locked --release)
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib $out/include/tlottie $out/include/tinyasr $out/include/tinylid $out/include/tmath $out/include/tmarkdown $out/include/wallet_engine
    cp tdesktop_rust/target/release/libtdesktop_rust.a $out/lib/
    cp tlottie/include/tlottie.h $out/include/tlottie/
    cp tinyasr/include/tinyasr.h $out/include/tinyasr/
    cp tinylid/include/tinylid.h $out/include/tinylid/
    cp tmath/include/tmath.h $out/include/tmath/
    cp -R tmath/replay/. $out/include/tmath/
    cp tmarkdown/include/tmarkdown.h $out/include/tmarkdown/
    # library mode reads the umbrella workspace's uniffi configs via cargo
    # metadata, so it runs from the crate directory
    (cd tdesktop_rust && uniffi-bindgen-cpp --library \
      --out-dir $out/include/wallet_engine \
      target/release/libtdesktop_rust.so)
    runHook postInstall
  '';

  meta = {
    description = "Umbrella static archive of Telegram Desktop's Rust libraries";
    license = lib.licenses.free;
    platforms = lib.platforms.linux;
  };
}
