# Command-line tools, formerly the `brew` lines of the Brewfile. Libraries that
# were only there as dependencies (folly, fizz, wangle, fbthrift, fb303,
# edencommon, mvfst, librdkafka) are gone: Nix tracks dependencies itself.
{ lib, pkgs, ... }: {
  home.packages = [
    # shell & files
    # keep-sorted start
    pkgs.bat
    pkgs.btop
    pkgs.coreutils
    pkgs.eza
    pkgs.fd
    pkgs.gawk
    pkgs.gnused
    pkgs.htop
    pkgs.jq
    pkgs.neovim
    pkgs.ripgrep
    pkgs.tree
    pkgs.watch
    pkgs.wget
    # keep-sorted end

    # nix itself
    # keep-sorted start
    pkgs.nix-init # turn a URL into a derivation
    pkgs.nix-tree # browse a closure: what's in it, and why
    pkgs.nurl # print the fetcher call + hash for a URL
    # keep-sorted end

    # build essentials
    # keep-sorted start
    pkgs.autoconf
    pkgs.automake
    pkgs.bashInteractive # macOS ships bash 3.2
    pkgs.binutils
    pkgs.cmake
    pkgs.libtool
    pkgs.ninja
    pkgs.pkgconf
    pkgs.shellcheck
    pkgs.shfmt
    pkgs.watchman
    # keep-sorted end

    # cloud & infra
    # keep-sorted start
    pkgs.auth0-cli
    pkgs.awscli2
    pkgs.awscurl
    pkgs.flyctl
    pkgs.google-cloud-sdk
    pkgs.infisical
    pkgs.pulumi
    pkgs.ssm-session-manager-plugin
    pkgs.terraform
    # keep-sorted end

    # containers: OrbStack (a cask) is the engine and ships the docker CLI
    pkgs.lazydocker

    # data (databases themselves run as OrbStack containers, per project)
    # keep-sorted start
    pkgs.dbmate
    pkgs.kcat
    pkgs.websocat
    # keep-sorted end

    # media & docs
    # keep-sorted start
    pkgs.imagemagick
    pkgs.poppler-utils
    # keep-sorted end

    # security
    pkgs.gnupg

    # macOS
    # keep-sorted start
    pkgs.cocoapods
    pkgs.mas # Mac App Store CLI
    # keep-sorted end
  ];

  # Point native builds at libpq (psycopg, diesel, pq-sys, …) — the old
  # .zshrc did this for Homebrew's keg-only libpq.
  home.sessionVariables = {
    LDFLAGS = "-L${lib.getLib pkgs.libpq}/lib";
    CPPFLAGS = "-I${lib.getDev pkgs.libpq}/include";
    PKG_CONFIG_PATH = "${lib.getDev pkgs.libpq}/lib/pkgconfig";
  };
}
