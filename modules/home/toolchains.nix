# Language toolchains, formerly scripts/toolchains.sh. These are the global
# defaults; for a project that needs specific versions, start it from a
# template instead:  nix flake init -t ~/Code/homestead#rust
{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [
    # rust: rustup manages stable + nightly (see activation below)
    rustup
    cargo-flamegraph
    cargo-leptos
    cargo-llvm-cov
    cargo-nextest
    cargo-show-asm
    leptosfmt
    samply
    sqlx-cli
    trunk
    wasm-bindgen-cli # must match the project's wasm-bindgen version; pin per project if it doesn't
    binaryen # wasm-opt

    # javascript
    nodejs # current LTS
    pnpm

    # python: uv installs and manages interpreters (`uv python install 3.13`)
    uv

    # go, zig
    go
    zig

    # haskell
    ghc
    cabal-install
    stack
    haskell-language-server

    # lean: elan picks the toolchain from each project's lean-toolchain file
    elan

    # jvm & scala
    coursier
    sbt
    scala
    scala-cli
    scalafmt

    # ocaml & rocq
    opam
    rocq-core

    # ethereum
    foundry
  ];

  programs.java = {
    enable = true;
    package = pkgs.temurin-bin-21;
  };

  # rustup from Nix ships no toolchain. Install stable + nightly once; after
  # that rustup manages them (`rustup update`). Never fails the switch.
  home.activation.rustupToolchains = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if ! ${pkgs.rustup}/bin/rustup default >/dev/null 2>&1; then
      export RUSTUP_HOME="${config.home.homeDirectory}/.rustup" CARGO_HOME="${config.home.homeDirectory}/.cargo"
      run ${pkgs.rustup}/bin/rustup default stable || echo "rustup: will retry next switch" >&2
      run ${pkgs.rustup}/bin/rustup toolchain install nightly --profile default || true
    fi
  '';
}
