# The overnight coding loop: a launchd agent that works through each listed
# repo's TASKS.md with pi and the local qwen3-coder, around the clock.
#
#   TASKS.md item -> plan (subtasks) -> for each: implement -> verify -> commit
#
# Every step runs in a fresh OrbStack container (server/sisyphus/Dockerfile) that
# sees only sisyphus's own clone of the repo. Progress is checkpointed in
# SQLite, so a crash or reboot resumes the subtask it was on. Each pi run is a
# new process with no session: the only memory between steps is the plan, the
# commits, and the last verifier error.
#
# Sisyphus never touches your checkout's working tree and never pushes to
# GitHub. Finished tasks land on a `sisyphus` branch in your checkout; failures
# are in ~/.local/state/sisyphus/FAILED.md. `sisyphus status` shows where it is.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homestead;
  sisyphus = cfg.sisyphus;
  hm = config.home-manager.users.${cfg.user};
  package = pkgs.callPackage ../../pkgs/sisyphus.nix { };

  # pi inside the sandbox: only sisyphus's model, reached via the Mac.
  modelId = lib.removePrefix "ollama/" sisyphus.model;
  piModels = pkgs.writeText "sisyphus-pi-models.json" (
    builtins.toJSON {
      providers.ollama = {
        name = "Ollama (mini)";
        baseUrl = "http://host.docker.internal:11434/v1";
        api = "openai-completions";
        apiKey = "ollama";
        models = [
          {
            id = modelId;
            reasoning = false;
            input = [ "text" ];
            contextWindow = sisyphus.contextWindow;
          }
        ];
      };
    }
  );

  context = builtins.path {
    path = ../../server/sisyphus;
    name = "sisyphus-sandbox";
  };
  buildArgs = {
    RUST_VERSION = lib.head hm.homestead.rust.toolchains;
    PI_VERSION = pkgs.pi-coding-agent.version;
  };
  # Changes whenever the Dockerfile, verify.sh or a pin does, so `sisyphus`
  # rebuilds the image (and starts fresh toolchain volumes) by itself.
  tag =
    "homestead-sisyphus:"
    + lib.substring 0 12 (builtins.hashString "sha256" "${context}${builtins.toJSON buildArgs}");

  stateDir = "${cfg.home}/.local/state/sisyphus";

  repo = lib.types.submodule (
    { config, ... }:
    {
      options = {
        path = lib.mkOption {
          type = lib.types.str;
          example = "/Users/me/Code/noether-labs";
          description = "Your checkout. Sisyphus clones it and pushes finished work back as the `sisyphus` branch.";
        };
        name = lib.mkOption {
          type = lib.types.str;
          default = baseNameOf config.path;
          defaultText = lib.literalExpression "baseNameOf path";
        };
        base = lib.mkOption {
          type = lib.types.str;
          default = "main";
          description = "Branch to start from and read TASKS.md on.";
        };
      };
    }
  );
in
{
  options.homestead.sisyphus = {
    enable = lib.mkEnableOption "the overnight coding loop (needs the server profile)";

    repos = lib.mkOption {
      type = lib.types.listOf repo;
      default = [ ];
      description = "Repos with a TASKS.md (`- [ ] …` lines) for sisyphus to work through.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      default = "ollama/qwen3-coder:30b";
      description = "pi model; must be in homestead.server.ollamaModels.";
    };

    contextWindow = lib.mkOption {
      type = lib.types.ints.positive;
      default = 65536;
      description = "Context pi assumes. qwen3-coder:30b handles 256k, but every 32k costs ~3 GB of KV cache.";
    };

    maxAttempts = lib.mkOption {
      type = lib.types.ints.positive;
      default = 3;
      description = "Failed tries per subtask (or plan) before the task is rolled back and logged to FAILED.md.";
    };

    maxSubtasks = lib.mkOption {
      type = lib.types.ints.positive;
      default = 8;
    };

    breaker = {
      failures = lib.mkOption {
        type = lib.types.ints.positive;
        default = 4;
        description = "Tasks failing in a row before sisyphus pauses and notifies.";
      };
      pauseMinutes = lib.mkOption {
        type = lib.types.ints.positive;
        default = 60;
      };
    };

    timeoutMinutes = {
      plan = lib.mkOption {
        type = lib.types.ints.positive;
        default = 5; # one model call, no tools
      };
      implement = lib.mkOption {
        type = lib.types.ints.positive;
        default = 45;
      };
      verify = lib.mkOption {
        type = lib.types.ints.positive;
        default = 40;
      };
    };

    container = {
      cpus = lib.mkOption {
        type = lib.types.str;
        default = "8";
      };
      memory = lib.mkOption {
        type = lib.types.str;
        default = "12g";
        description = "Per container. The GPU wires up to gpuMemoryLimitMB; OrbStack's VM must fit in the rest.";
      };
    };
  };

  config = lib.mkIf sisyphus.enable {
    assertions = [
      {
        assertion = cfg.profiles.server.enable;
        message = "homestead.sisyphus needs homestead.profiles.server (Ollama).";
      }
      {
        assertion = lib.hasPrefix "ollama/" sisyphus.model && lib.elem modelId cfg.server.ollamaModels;
        message = "homestead.sisyphus.model (${sisyphus.model}) must be ollama/<one of homestead.server.ollamaModels>.";
      }
    ];

    environment.systemPackages = [ package ];

    environment.etc."homestead/sisyphus.json".text = builtins.toJSON {
      inherit stateDir;
      image = {
        inherit tag context buildArgs;
      };
      piModels = piModels;
      inherit (sisyphus) model maxAttempts maxSubtasks;
      ollama = "127.0.0.1:11434";
      breakerFailures = sisyphus.breaker.failures;
      breakerPauseSecs = sisyphus.breaker.pauseMinutes * 60;
      idleSecs = 300;
      timeouts = lib.mapAttrs (_: m: m * 60) sisyphus.timeoutMinutes;
      inherit (sisyphus) container;
      repos = sisyphus.repos;
    };

    # Starts at login, restarts if it dies (at most once a minute). It waits by
    # itself for OrbStack and Ollama to come up. Log: ~/Library/Logs/sisyphus.log
    launchd.user.agents.sisyphus.serviceConfig = {
      ProgramArguments = [
        "${package}/bin/sisyphus"
        "run"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 60;
      # It only waits on containers and the GPU; keep it off the P-cores.
      ProcessType = "Background";
      EnvironmentVariables.PATH = lib.concatStringsSep ":" [
        "${pkgs.git}/bin"
        "/usr/local/bin" # OrbStack's docker
        "${cfg.home}/.orbstack/bin"
        "/usr/bin"
        "/bin"
      ];
      StandardOutPath = "${cfg.home}/Library/Logs/sisyphus.log";
      StandardErrorPath = "${cfg.home}/Library/Logs/sisyphus.log";
    };
  };
}
