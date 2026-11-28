# The daily-driver app set: comms, browsers, editors, AI apps.
{ config, lib, ... }:
{
  config = lib.mkIf config.homestead.profiles.workstation.enable {
    homebrew.casks = [
      # editors / terminals
      "cursor"
      "sublime-text"
      "warp"

      # dev tools (Docker is OrbStack, on every Mac)
      "msty"
      "ollama-app"
      "wireshark-app"

      # browsers (Firefox is on every Mac)
      "arc"

      # ai
      "chatgpt"

      # comms
      "discord"
      "linear"
      "microsoft-teams"
      "signal"
      "slack"
      "superhuman"
      "telegram"
      "whatsapp"
      "zoom"

      # utilities
      "adobe-acrobat-reader"
      "google-drive"
      "kap"
      "notion"
      "spotify"
      "tailscale-app"
    ];

    # Needs an Apple ID signed into the App Store, and the app already "purchased".
    homebrew.masApps = {
      Magnet = 441258766;
    };
  };
}
