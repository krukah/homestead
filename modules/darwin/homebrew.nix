# GUI apps come from Homebrew casks (most Mac apps aren't in nixpkgs, or update
# themselves anyway). Command-line tools come from Nix, in modules/home.
#
# nix-homebrew installs Homebrew itself; nix-darwin's `homebrew` module then
# runs `brew bundle` with the list below on every `hs switch`.
{
  config,
  inputs,
  lib,
  ...
}:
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

    # The taps come from flake.lock and are read-only, which also switches
    # Homebrew off its live API: what installs is what the lock pins.
    mutableTaps = false;
    taps = {
      "homebrew/homebrew-cask" = inputs.homebrew-cask;
      "homebrew/homebrew-core" = inputs.homebrew-core;
    };
  };

  # nix-homebrew refuses to replace a Taps directory left by an imperative
  # Homebrew (an older laptop install, a GitHub runner). Its contents are
  # just git checkouts of the same repos, so move them out of the way.
  system.activationScripts.preActivation.text = ''
    taps=/opt/homebrew/Library/Taps
    if [[ -e "$taps" && ! -L "$taps" ]]; then
      echo "moving the old Homebrew taps aside to $taps.pre-homestead" >&2
      rm -rf "$taps.pre-homestead"
      mv "$taps" "$taps.pre-homestead"
    fi
  '';

  homebrew = {
    enable = true;
    # Tell `brew bundle` about the pinned taps, so it doesn't try to untap them.
    taps = lib.attrNames config.nix-homebrew.taps;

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
