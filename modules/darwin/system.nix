# macOS itself: the owner account, sudo, and the System Settings that used to
# live in scripts/defaults.sh.
{ config, pkgs, ... }:
let
  cfg = config.homestead;
in
{
  system.primaryUser = cfg.user;
  users.users.${cfg.user}.home = cfg.home;

  # Bump only after reading the nix-darwin changelog for the new version.
  system.stateVersion = 6;

  # Touch ID for sudo (Magic Keyboard or MacBook), and keep it working inside
  # tmux/zellij sessions.
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  # /etc/zshrc etc. are generated so every shell finds Nix, even with an empty ~/.zshrc.
  programs.zsh.enable = true;

  environment.systemPackages = [
    # keep-sorted start
    pkgs.git
    pkgs.vim
    # keep-sorted end
  ];

  system.defaults = {
    finder = {
      AppleShowAllFiles = true;
      AppleShowAllExtensions = true;
      ShowPathbar = true;
      ShowStatusBar = true;
    };

    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      # Fast key repeat; holding a key repeats it instead of showing accents.
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
      ApplePressAndHoldEnabled = false;
    };

    screencapture = {
      location = "${cfg.home}/Pictures/Screenshots";
      type = "png";
    };
  };
}
