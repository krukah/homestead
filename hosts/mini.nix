# The M5 Mac mini: always-on home server, local LLMs, containers.
_: {
  # macOS short username (`id -un`). bootstrap.sh offers to fix this if it's wrong.
  homestead.user = "krukah";

  homestead.profiles.server.enable = true;

  # Pulled automatically after `hs switch`; see what's there with `ollama list`.
  # Each fits on the GPU alone with room for context; ~315 GB on disk in all.
  # Too big for 64 GB: Inkling (smallest quant ~75 GB), GLM-4.6/4.7/5 and
  # GLM-4.5-Air, Llama 4 Scout (67 GB). Needs MLX, which
  # nixpkgs' Ollama is built without: qwen3.8, and the default tags of some others
  # (hence nemotron's explicit GGUF tag below).
  #
  # Each model is pinned to the ID `ollama list` shows: a tag can be re-pushed
  # upstream, and the puller and `hs drift` say so if what's here stops matching.
  homestead.server.ollamaModels = {
    # generalists
    "qwen3:8b" = "500a1f067a9f"; # 5 GB, Alibaba: fast everyday chat
    "gemma3:27b" = "6be2e2ba6843"; # 17 GB, Google: reads images
    "mistral-small3.2:24b" = "5a408ab55df5"; # 15 GB, Mistral: reads images
    "glm-4.7-flash:latest" = "4475827791a2"; # 19 GB, Zhipu: quick (MoE, 3B active)
    "nemotron-3-nano:30b-a3b-q4_K_M" = "b725f1117407"; # 24 GB, NVIDIA: quick (MoE, 3B active), long context; the plain :30b tag is MLX-only

    # reasoning
    "gpt-oss:20b" = "f38aa0c53da5"; # 14 GB, OpenAI: quick (MoE)
    "phi4-reasoning:14b" = "47e2630ccbcd"; # 11 GB, Microsoft: math and logic
    "olmo-3:32b-think" = "e9f1ab1d201f"; # 20 GB, Ai2: fully open (weights, data and training code)

    # coding
    "qwen3-coder:30b" = "06c1097efce0"; # 19 GB, Alibaba: coding and agents, quick (MoE, 3B active)
    "devstral-small-2:24b" = "24277f07f62d"; # 15 GB, Mistral: agentic coding

    # bigger than the GPU's share: part runs on the CPU and the system swaps,
    # but it's MoE (5B active), so it still does ~14 tok/s (measured). Slow to
    # load (~20 s) and squeezes everything else while loaded; unload with
    # `ollama stop gpt-oss:120b`.
    "gpt-oss:120b" = "714d86958b6e"; # 65 GB, OpenAI

    # abliterated: community versions (huihui_ai) with the refusal behaviour
    # removed. Expect slightly weaker reasoning and confident making things up
    # where the originals would decline.
    "huihui_ai/mistral-small-abliterated:24b" = "87ab165db808"; # 14 GB
    "huihui_ai/gpt-oss-abliterated:20b" = "81c701845c49"; # 14 GB
    "huihui_ai/qwen3-abliterated:30b" = "45838c4ad568"; # 19 GB, quick (MoE)
    "huihui_ai/glm-4.7-flash-abliterated:latest" = "998f411fc8eb"; # 19 GB, quick (MoE)

    # embeddings, for Open WebUI document search
    "qwen3-embedding:latest" = "64b933495768"; # 5 GB
  };

  # 52 GB of the 64 for the GPU (Apple's default is 48 GB), so a chat model and
  # the embedding model can be loaded together; leaves 12 GB for macOS + OrbStack.
  homestead.server.gpuMemoryLimitMB = 53248;

  # A fresh machine, so Homebrew holds exactly what the config lists:
  # `brew install`-ing something by hand is undone on the next `hs switch`.
  homebrew.onActivation.cleanup = "uninstall";

  # Installed by `nix run github:krukah/sisyphus -- install`, which manages it.
  homestead.launchAgents = [ "io.github.krukah.sisyphus" ];

  # Apple's apps that came with the Mac, declared so `hs drift` stays quiet.
  homebrew.masApps = {
    GarageBand = 682658836;
    iMovie = 408981434;
    Keynote = 361285480;
    Numbers = 361304891;
    Pages = 361309726;
  };

  networking = {
    hostName = "mini";
    localHostName = "mini";
    computerName = "mini";
  };
}
