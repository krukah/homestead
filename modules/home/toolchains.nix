# Language toolchains. Every one comes from Nix, so flake.lock pins all of
# them the same way and `hs update` moves them together. Nothing here
# downloads a compiler on its own (no rustup, elan or `uv python install`).
#
# A project that needs a different version gets it from its own flake's dev
# shell:  nix flake init -t github:krukah/templates#rust
{ inputs, pkgs, ... }:
let
  rustBin = inputs.rust-overlay.lib.mkRustBin { } pkgs;
  rust = rustBin.stable.latest.default.override {
    extensions = [
      "rust-analyzer"
      "rust-src"
    ];
  };
  # Nightly stays off PATH so it can't shadow stable: `nightly cargo miri test`.
  nightlyToolchain = rustBin.selectLatestNightlyWith (
    toolchain:
    toolchain.default.override {
      extensions = [
        "miri"
        "rust-src"
      ];
    }
  );
  nightly = pkgs.writeShellScriptBin "nightly" ''
    PATH=${nightlyToolchain}/bin:$PATH exec "$@"
  '';
in
{
  home.packages = [
    # rust: the latest stable and nightly as of flake.lock
    # keep-sorted start
    nightly
    pkgs.binaryen # wasm-opt
    pkgs.cargo-flamegraph
    pkgs.cargo-leptos
    pkgs.cargo-llvm-cov
    pkgs.cargo-nextest
    pkgs.cargo-show-asm
    pkgs.leptosfmt
    pkgs.samply
    pkgs.sqlx-cli
    pkgs.trunk
    pkgs.wasm-bindgen-cli_0_2_130 # must match the project's wasm-bindgen version; pin per project if it doesn't
    rust
    # keep-sorted end

    # javascript
    # keep-sorted start
    pkgs.nodejs # current LTS
    pkgs.pnpm
    # keep-sorted end

    # python: uv uses this interpreter (see UV_PYTHON_DOWNLOADS below)
    # keep-sorted start
    pkgs.python3
    pkgs.uv
    # keep-sorted end

    # go, zig
    # keep-sorted start
    pkgs.go
    pkgs.zig
    # keep-sorted end

    # haskell
    # keep-sorted start
    pkgs.cabal-install
    pkgs.ghc
    pkgs.haskell-language-server
    pkgs.stack
    # keep-sorted end

    # lean: lean and lake from nixpkgs
    pkgs.lean4

    # jvm & scala
    # keep-sorted start
    pkgs.coursier
    pkgs.sbt
    pkgs.scala
    pkgs.scala-cli
    pkgs.scalafmt
    # keep-sorted end

    # ocaml & rocq
    # keep-sorted start
    pkgs.opam
    pkgs.rocq-core
    # keep-sorted end

    # ethereum
    pkgs.foundry
  ];

  programs.java = {
    enable = true;
    package = pkgs.temurin-bin-21;
  };

  home.sessionVariables = {
    # Use the Nix interpreter above (or a dev shell's) instead of letting uv
    # download its own builds; projects that need another Python declare it.
    UV_PYTHON_DOWNLOADS = "never";
    # rust-analyzer and friends find the standard library sources here.
    RUST_SRC_PATH = "${rust}/lib/rustlib/src/rust/library";
  };
}
