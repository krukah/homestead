{
  description = "homestead: my Macs, declared with nix-darwin + home-manager";

  inputs = {
    # The Hydra-tested nixpkgs-unstable channel. The channel tarball is smaller
    # and faster to fetch than GitHub's, and only advances once CI is green.
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Installs and pins Homebrew itself, so a fresh Mac needs nothing but Nix.
    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
      inputs.brew-src.follows = "brew-src";
    };

    # Homebrew itself, plus its formula and cask definitions, locked like any
    # other input: a cask installs the version flake.lock says, not whatever
    # Homebrew's API serves today. The taps are written against Homebrew's
    # main branch, so all three move together (`hs upgrade`).
    brew-src = {
      url = "github:Homebrew/brew";
      flake = false;
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    # Exact Rust releases (stable by version, nightly by date) as Nix packages.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Prebuilt nix-index database: `, cowsay` runs anything in nixpkgs without
    # installing it, and unknown commands suggest the package that provides them.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # `nix fmt` and the format/lint check: one way to write each thing.
    lint = {
      url = "github:krukah/lint";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Only for its pi extension (sandbox/edit.ts, see modules/home/pi.nix).
    sisyphus = {
      url = "github:krukah/sisyphus";
      flake = false;
    };
  };

  outputs =
    inputs@{ self, nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      homestead = import ./lib { inherit inputs; };
      # home/ is other tools' config files, not ours to restyle.
      treefmt =
        pkgs:
        inputs.lint.lib.treefmt {
          inherit pkgs;
          excludes = [ "home/**" ];
        };

      # Darwin is the real target. The Linux systems exist so the helper
      # package and dev shell can be built and tested anywhere.
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
      # Deprecated package aliases don't evaluate, so every package has one name.
      forAllSystems =
        f:
        lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
              config.allowAliases = false;
            }
          )
        );
    in
    {
      # One entry per machine. `hs switch` picks the right one automatically.
      darwinConfigurations = {
        laptop = homestead.mkDarwin { host = "laptop"; };
        mini = homestead.mkDarwin { host = "mini"; };
        # Throwaway GitHub Actions runner: proves a from-scratch bootstrap works.
        ci = homestead.mkDarwin { host = "ci"; };
      };

      packages = forAllSystems (pkgs: {
        hs = pkgs.callPackage ./pkgs/hs.nix { };
      });

      # Tools for hacking on this repo: `nix develop`, or just cd in with direnv.
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = [
            pkgs.nixd
            (treefmt pkgs)
          ];
        };
      });

      # `nix fmt`: format, then lint (github:krukah/lint).
      formatter = forAllSystems treefmt;

      checks =
        lib.recursiveUpdate
          (forAllSystems (pkgs: {
            # The tree is already exactly what `nix fmt` would make it, lints included.
            fmt = (treefmt pkgs).check self;
            lockfile = inputs.lint.lib.lockfile {
              inherit pkgs;
              lockfile = ./flake.lock;
            };
          }))
          {
            # On a Mac, also build every machine's full system closure.
            aarch64-darwin = lib.mapAttrs (_: cfg: cfg.system) self.darwinConfigurations;
          };
    };
}
