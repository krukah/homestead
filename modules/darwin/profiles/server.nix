# Always-on home server: never sleeps, comes back after a power cut, reachable
# over SSH and Tailscale, and serves local LLMs on the GPU.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homestead;
  server = cfg.server;
in
{
  options.homestead.server = {
    sshKeys = lib.mkOption {
      type = with lib.types; listOf str;
      default = [ ];
      example = [ "ssh-ed25519 AAAA... you@laptop" ];
      description = "Public keys allowed to SSH in as the owner (e.g. from 1Password).";
    };

    gpuMemoryLimitMB = lib.mkOption {
      type = with lib.types; nullOr ints.positive;
      default = null;
      example = 28672;
      description = ''
        How much unified memory the GPU may wire for model weights. macOS caps
        it at roughly two thirds to three quarters of RAM; raising it lets
        bigger models fit. Leave ~8 GB for macOS. Null keeps Apple's default.
      '';
    };

    linuxBuilder.enable = lib.mkEnableOption ''
      a small always-on NixOS VM that builds Linux packages and container
      images for this Mac (costs a few GB of RAM)
    '';
  };

  config = lib.mkIf cfg.profiles.server.enable {
    homebrew.casks = [
      "lm-studio" # MLX models, fastest path on Apple silicon
      "orbstack" # Docker engine + Linux VMs; runs server/compose.yaml
    ];

    environment.systemPackages = [ pkgs.ollama ];

    # Never sleep, but let the display turn off.
    power = {
      sleep = {
        computer = "never";
        harddisk = "never";
        display = 10;
      };
      restartAfterPowerFailure = true;
      restartAfterFreeze = true;
    };

    # Remote Login.
    services.openssh.enable = true;
    users.users.${cfg.user}.openssh.authorizedKeys.keys = server.sshKeys;

    # The open-source tailscaled, as a system daemon: up at boot before anyone
    # logs in, which the GUI app can't do. Run `sudo tailscale up` once.
    services.tailscale.enable = true;

    # Ollama on the GPU (Metal), as a user agent so it can reach the GPU.
    # Listens on localhost only; share it over Tailscale with
    #   tailscale serve --bg --https=11434 http://127.0.0.1:11434
    launchd.user.agents.ollama.serviceConfig = {
      ProgramArguments = [
        "${pkgs.ollama}/bin/ollama"
        "serve"
      ];
      EnvironmentVariables = {
        OLLAMA_HOST = "127.0.0.1:11434";
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_KV_CACHE_TYPE = "q8_0"; # half the context memory, ~no quality loss
        OLLAMA_KEEP_ALIVE = "30m";
      };
      RunAtLoad = true;
      KeepAlive = true;
      # launchd runs "Background" jobs on the efficiency cores. Inference wants
      # the performance cores.
      ProcessType = "Interactive";
      StandardOutPath = "${cfg.home}/Library/Logs/ollama.log";
      StandardErrorPath = "${cfg.home}/Library/Logs/ollama.log";
    };

    launchd.daemons.gpu-memory-limit = lib.mkIf (server.gpuMemoryLimitMB != null) {
      serviceConfig = {
        ProgramArguments = [
          "/usr/sbin/sysctl"
          "iogpu.wired_limit_mb=${toString server.gpuMemoryLimitMB}"
        ];
        RunAtLoad = true;
      };
    };

    nix.linux-builder.enable = server.linuxBuilder.enable;

    # Screen Sharing, so a monitor is never needed. Same mechanism as the
    # System Settings toggle; non-fatal if macOS refuses.
    system.activationScripts.postActivation.text = ''
      if ! launchctl print system/com.apple.screensharing >/dev/null 2>&1; then
        echo "enabling Screen Sharing..." >&2
        launchctl enable system/com.apple.screensharing || true
        launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist 2>/dev/null || true
      fi
    '';
  };
}
