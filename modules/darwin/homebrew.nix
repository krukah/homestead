# GUI apps come from Homebrew casks (most Mac apps aren't in nixpkgs, or update
# themselves anyway). Command-line tools come from Nix, in modules/home.
#
# nix-homebrew installs Homebrew itself; nix-darwin's `homebrew` module then
# runs `brew bundle` with the list below on every `hs switch`.
{ config, ... }:
let
  cfg = config.homestead;
in
{
  nix-homebrew = {
    enable = true;
    inherit (cfg) user;
    # Take over an existing /opt/homebrew (the laptop, GitHub runners) without
    # uninstalling what's already there.
    autoMigrate = true;
  };

  homebrew = {
    enable = true;

    # Switching is fast and predictable: no `brew update` or upgrades during
    # `hs switch`. `hs upgrade` does that on purpose.
    onActivation = {
      autoUpdate = false;
      upgrade = false;
    };
    global.autoUpdate = false;

    # On every Mac.
    casks = [
      # keep-sorted start
      "1password"
      "claude"
      "claude-code"
      "firefox"
      "ghostty"
      "orbstack" # the one Docker engine (+ Linux VMs); provides the docker CLI
      "stats"
      "tailscale-app" # standalone Tailscale (menu bar); see profiles/server.nix
      "visual-studio-code"
      "zed"
      # keep-sorted end
    ];
  };
}
