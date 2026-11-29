# Language toolchains, formerly scripts/toolchains.sh. These are the global
# defaults; for a project that needs specific versions, start it from a
# template instead:  nix flake init -t github:krukah/templates#rust
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homestead;
  home = config.home.homeDirectory;
in
{
  # rustup and elan download toolchains outside Nix, so the global ones are
  # pinned here by exact version. Bump them by editing these and `hs switch`.
  # Projects pin their own (rust-toolchain.toml, lean-toolchain) on top.
  options.homestead = {
    rust.toolchains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "1.100.1"
        "nightly-2026-11-29"
      ];
      description = "rustup toolchains installed globally. The first is the default.";
    };
    lean.default = lib.mkOption {
      type = lib.types.str;
      default = "leanprover/lean4:v4.36.0";
      description = "elan's global default Lean toolchain.";
    };
  };

  config.home.packages = [
    # rust: rustup manages stable + nightly (see activation below)
    # keep-sorted start
    pkgs.binaryen # wasm-opt
    pkgs.cargo-flamegraph
    pkgs.cargo-leptos
    pkgs.cargo-llvm-cov
    pkgs.cargo-nextest
    pkgs.cargo-show-asm
    pkgs.leptosfmt
    pkgs.rustup
    pkgs.samply
    pkgs.sqlx-cli
    pkgs.trunk
    pkgs.wasm-bindgen-cli_0_2_130 # must match the project's wasm-bindgen version; pin per project if it doesn't
    # keep-sorted end

    # javascript
    # keep-sorted start
    pkgs.nodejs # current LTS
    pkgs.pnpm
    # keep-sorted end

    # python: uv installs and manages interpreters (`uv python install 3.13`)
    pkgs.uv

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

    # lean: elan picks the toolchain from each project's lean-toolchain file
    pkgs.elan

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

  config.programs.java = {
    enable = true;
    package = pkgs.temurin-bin-21;
  };

  # Install the pinned toolchains and make them the defaults. Downloads only
  # what's missing; a network failure never fails the switch.
  config.home.activation.pinnedToolchains = lib.hm.dag.entryAfter [ "installPackages" ] ''
    export RUSTUP_HOME="${home}/.rustup" CARGO_HOME="${home}/.cargo"
    rustup=${lib.getExe pkgs.rustup}
    have="$($rustup toolchain list 2>/dev/null || true)"
    for tc in ${lib.escapeShellArgs cfg.rust.toolchains}; do
      if ! grep -q "^$tc-" <<<"$have"; then
        run $rustup toolchain install "$tc" --profile default \
          || echo "rustup: couldn't install $tc (will retry next switch)" >&2
      fi
    done
    if ! $rustup default 2>/dev/null | grep -q "^${lib.head cfg.rust.toolchains}-"; then
      run $rustup default ${lib.escapeShellArg (lib.head cfg.rust.toolchains)} || true
    fi

    elan=${lib.getExe pkgs.elan}
    if ! grep -qxF ${lib.escapeShellArg ''default_toolchain = "${cfg.lean.default}"''} "${home}/.elan/settings.toml" 2>/dev/null \
      || ! $elan toolchain list 2>/dev/null | grep -qxF ${lib.escapeShellArg cfg.lean.default}; then
      run $elan default ${lib.escapeShellArg cfg.lean.default} \
        || echo "elan: couldn't install ${cfg.lean.default} (will retry next switch)" >&2
    fi
  '';
}
