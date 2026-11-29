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
  inherit (cfg) server;
  # The standalone Tailscale app (a cask on every Mac) and its CLI.
  tailscale = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";

  # Ollama only answers requests addressed to localhost while it listens on
  # localhost, so Tailscale Serve can't hand it a request for
  # mini.<tailnet>.ts.net directly. This readdresses them.
  ollamaProxy = pkgs.writeText "Caddyfile" ''
    {
      admin off
      auto_https off
    }
    http://:11435 {
      bind 127.0.0.1
      reverse_proxy 127.0.0.1:11434 {
        header_up Host localhost:11434
        flush_interval -1
      }
    }
  '';

  # Pulls every declared model that's missing, once Ollama is answering.
  # Add-only: `hs drift` lists models that aren't declared (`ollama rm` them).
  # System Settings → Login Items lists background jobs by the file name of the
  # program they start, so each job here starts a script with a readable name.
  named = name: text: lib.getExe (pkgs.writeShellScriptBin name text);

  pullModels = named "ollama-pull-models" ''
    ollama=${lib.getExe pkgs.ollama}
    for _ in $(seq 60); do
      $ollama list >/dev/null 2>&1 && break
      sleep 5
    done
    have="$($ollama list 2>/dev/null | awk 'NR > 1 { print $1 }')"
    while read -r model id; do
      if ! grep -qxF "$model" <<<"$have"; then
        echo "$(date): pulling $model"
        $ollama pull "$model" || echo "$(date): couldn't pull $model"
      fi
      got="$($ollama list 2>/dev/null | awk -v m="$model" '$1 == m { print $2 }')"
      if [[ -n "$got" && "$got" != "$id" ]]; then
        echo "$(date): $model is $got, but the config pins $id: the tag moved upstream"
      fi
    done <<'EOF'
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (model: id: "${model} ${id}") server.ollamaModels)}
    EOF
  '';
in
{
  options.homestead.server = {
    sshKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "ssh-ed25519 AAAA... you@laptop" ];
      description = "Public keys allowed to SSH in as the owner (e.g. from 1Password).";
    };

    gpuMemoryLimitMB = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      example = 28672;
      description = ''
        How much unified memory the GPU may wire for model weights. macOS caps
        it at roughly two thirds to three quarters of RAM; raising it lets
        bigger models fit. Leave ~8 GB for macOS. Null keeps Apple's default.
      '';
    };

    ollamaModels = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        "qwen3:8b" = "500a1f067a9f";
      };
      description = ''
        Ollama models to keep pulled (name:tag, as in `ollama pull`), each
        mapped to the ID `ollama list` shows for it. Ollama can only pull a
        tag's current version, so the ID is checked rather than fetched.
      '';
    };

    linuxBuilder.enable = lib.mkEnableOption ''
      a small always-on NixOS VM that builds Linux packages and container
      images for this Mac (costs a few GB of RAM)
    '';
  };

  config = lib.mkIf cfg.profiles.server.enable {
    # One LLM runner: Ollama, as a headless service (below). It serves an API
    # Open WebUI and anything else on the tailnet can use, and needs no GUI.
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

    # Tailscale is the standalone menu-bar app, not the open-source tailscaled:
    # it only connects once someone is logged in, but with FileVault on the
    # Mac can't boot past the unlock screen unattended anyway, and unlocking
    # logs you in. Open the app once and sign in; it starts at login after that.

    # Ollama on the GPU (Metal), as a user agent so it can reach the GPU.
    # Listens on localhost only; Tailscale Serve shares it on the tailnet at
    # https://<host>.<tailnet>.ts.net:11434 (below).
    launchd.user.agents.ollama.serviceConfig = {
      ProgramArguments = [
        (lib.getExe pkgs.ollama)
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

    # Runs at login and again whenever the model list changes (the script, and
    # so this agent's plist, changes with it). Log: ~/Library/Logs/ollama-models.log
    launchd.user.agents.ollama-models = lib.mkIf (server.ollamaModels != { }) {
      serviceConfig = {
        ProgramArguments = [ "${pullModels}" ];
        EnvironmentVariables.OLLAMA_HOST = "127.0.0.1:11434";
        RunAtLoad = true;
        StandardOutPath = "${cfg.home}/Library/Logs/ollama-models.log";
        StandardErrorPath = "${cfg.home}/Library/Logs/ollama-models.log";
      };
    };

    launchd.daemons.gpu-memory-limit = lib.mkIf (server.gpuMemoryLimitMB != null) {
      serviceConfig = {
        ProgramArguments = [
          (named "gpu-memory-limit" "exec /usr/sbin/sysctl iogpu.wired_limit_mb=${toString server.gpuMemoryLimitMB}")
        ];
        RunAtLoad = true;
      };
    };

    launchd.user.agents.ollama-proxy.serviceConfig = {
      ProgramArguments = [
        (named "ollama-proxy" "exec ${lib.getExe pkgs.caddy} run --adapter caddyfile --config ${ollamaProxy}")
      ];
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "${cfg.home}/Library/Logs/ollama-proxy.log";
      StandardErrorPath = "${cfg.home}/Library/Logs/ollama-proxy.log";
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

      # Open WebUI and the Ollama API on the tailnet, over HTTPS (tailnet only).
      # Needs the app signed in to homestead.tailnet, with Serve enabled there.
      # On any other tailnet `serve` waits forever for a browser approval, so
      # check first, and never let a call hold up the switch.
      ts() { sudo -u ${cfg.user} ${lib.getExe' pkgs.coreutils "timeout"} 20 ${tailscale} "$@"; }
      tailnet="$(ts status --json 2>/dev/null | ${lib.getExe pkgs.jq} -r '.MagicDNSSuffix // "no tailnet"' || true)"
      if [ "$tailnet" = ${lib.escapeShellArg config.homestead.tailnet} ]; then
        ts serve --bg --https=443 http://127.0.0.1:3000 >/dev/null || echo "tailscale serve failed for Open WebUI" >&2
        ts serve --bg --https=11434 http://127.0.0.1:11435 >/dev/null || echo "tailscale serve failed for Ollama" >&2
      else
        echo "Tailscale is on '$tailnet', not ${config.homestead.tailnet}: switch accounts in the Tailscale app, then hs switch" >&2
      fi

      # OrbStack (and so Open WebUI) comes back after a reboot.
      if [ -x /opt/homebrew/bin/orb ]; then
        sudo -u ${cfg.user} /opt/homebrew/bin/orb config set app.start_at_login true >/dev/null 2>&1 || true
      fi
    '';
  };
}
