# Command-line tools, formerly the `brew` lines of the Brewfile. Libraries that
# were only there as dependencies (folly, fizz, wangle, fbthrift, fb303,
# edencommon, mvfst, librdkafka) are gone: Nix tracks dependencies itself.
{ lib, pkgs, ... }:
{
  home.packages = with pkgs; [
    # shell & files
    bat
    btop
    coreutils
    eza
    fd
    gawk
    gnused
    htop
    jq
    neovim
    ripgrep
    tree
    watch
    wget

    # build essentials
    autoconf
    automake
    bashInteractive # macOS ships bash 3.2
    binutils
    cmake
    libtool
    ninja
    pkgconf
    shellcheck
    shfmt
    watchman

    # cloud & infra
    auth0-cli
    awscli2
    awscurl
    flyctl
    google-cloud-sdk
    infisical
    pulumi
    ssm-session-manager-plugin
    terraform

    # containers: OrbStack (a cask) is the engine and ships the docker CLI
    lazydocker

    # data (databases themselves run as OrbStack containers, per project)
    dbmate
    kcat
    websocat

    # media & docs
    imagemagick
    poppler-utils

    # security
    gnupg

    # macOS
    blueutil # Bluetooth from the terminal
    cocoapods
    mas # Mac App Store CLI
  ];

  # Point native builds at libpq (psycopg, diesel, pq-sys, …) — the old
  # .zshrc did this for Homebrew's keg-only libpq.
  home.sessionVariables = {
    LDFLAGS = "-L${lib.getLib pkgs.libpq}/lib";
    CPPFLAGS = "-I${lib.getDev pkgs.libpq}/include";
    PKG_CONFIG_PATH = "${lib.getDev pkgs.libpq}/lib/pkgconfig";
  };
}
