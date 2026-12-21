# Language toolchains. Every one comes from Nix, so flake.lock pins all of
# them the same way and `hs update` moves them together. Nothing here
# downloads a compiler on its own: no rustup, opam switches, stack's GHCs,
# Go's auto-toolchains or `uv python install`. The one exception is Lean (elan,
# below). Libraries still come
# from each ecosystem's registry (crates.io, Hackage, npm, …), pinned by the
# project's own lockfile.
#
# A project that needs a different version gets it from its own flake's dev
# shell:  nix flake init -t github:krukah/homestead#rust
{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  rustBin = inputs.rust-overlay.lib.mkRustBin { } pkgs;
  rust = rustBin.stable.latest.default.override {
    extensions = [
      "rust-analyzer"
      "rust-src"
    ];
    targets = [ "wasm32-unknown-unknown" ]; # trunk and cargo-leptos build for the browser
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

    # lean: elan, the exception to "every compiler from Nix". A Mathlib project
    # pins an exact release in lean-toolchain (often an rc nixpkgs never ships),
    # and Mathlib's prebuilt oleans (`lake exe cache get`) only load in that
    # exact build: nixpkgs' lean4 silently ignored the pin. elan reads
    # lean-toolchain and fetches the official release, like rust-toolchain.toml.
    pkgs.elan

    # jvm & scala
    # keep-sorted start
    pkgs.coursier
    pkgs.sbt
    pkgs.scala
    pkgs.scala-cli
    pkgs.scalafmt
    # keep-sorted end

    # ocaml & rocq: one compiler and its tools, all from the same package set
    # (ocaml-lsp must match the compiler). Libraries go in a project's flake.
    # keep-sorted start
    pkgs.dune_3
    pkgs.ocamlPackages.ocaml
    pkgs.ocamlPackages.ocaml-lsp
    pkgs.ocamlPackages.ocamlformat
    pkgs.ocamlPackages.utop
    pkgs.rocq-core
    # keep-sorted end

    # ethereum
    pkgs.foundry
  ];

  # stack uses Nix's GHC and never installs its own.
  home.file.".stack/config.yaml".text = lib.generators.toYAML { } {
    system-ghc = true;
    install-ghc = false;
  };

  programs.java = {
    enable = true;
    package = pkgs.temurin-bin-21;
  };

  home.sessionVariables = {
    # Use the Nix interpreter above (or a dev shell's) instead of letting uv
    # download its own builds; projects that need another Python declare it.
    UV_PYTHON_DOWNLOADS = "never";
    # Go 1.21+ downloads whatever toolchain a go.mod asks for; use Nix's.
    GOTOOLCHAIN = "local";
    # rust-analyzer and friends find the standard library sources here.
    RUST_SRC_PATH = "${rust}/lib/rustlib/src/rust/library";
  };
}
