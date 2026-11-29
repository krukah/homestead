# The daily-driver app set: comms, browsers, editors, AI apps.
{ config, lib, ... }: {
  config = lib.mkIf config.homestead.profiles.workstation.enable {
    homebrew.casks = [
      # editors / terminals
      # keep-sorted start
      "cursor"
      "sublime-text"
      "warp"
      # keep-sorted end

      # dev tools (Docker is OrbStack, on every Mac)
      # keep-sorted start
      "msty"
      "ollama-app"
      "wireshark-app"
      # keep-sorted end

      # browsers (Firefox is on every Mac)
      "arc"

      # ai
      "chatgpt"

      # comms
      # keep-sorted start
      "discord"
      "linear"
      "microsoft-teams"
      "signal"
      "slack"
      "superhuman"
      "telegram"
      "whatsapp"
      "zoom"
      # keep-sorted end

      # utilities
      # keep-sorted start
      "adobe-acrobat-reader"
      "google-drive"
      "kap"
      "notion"
      "spotify"
      # keep-sorted end
    ];

    # Needs an Apple ID signed into the App Store, and the app already "purchased".
    homebrew.masApps = {
      Magnet = 441258766;
    };
  };
}
