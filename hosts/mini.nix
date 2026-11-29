# The M5 Mac mini: always-on home server, local LLMs, containers.
{ ... }:
{
  # macOS short username (`id -un`). bootstrap.sh offers to fix this if it's wrong.
  homestead.user = "krukah";

  homestead.profiles.server.enable = true;

  # Pulled automatically after `hs switch`; see what's there with `ollama list`.
  # Each fits on the GPU alone with room for context; ~78 GB on disk in all.
  # Inkling doesn't fit: even Inkling 2 Small's smallest quant is ~75 GB.
  homestead.server.ollamaModels = [
    "qwen3:8b" # 5 GB: fast everyday chat
    "gpt-oss:20b" # 14 GB: OpenAI's open-weight reasoning model, quick (MoE)
    "qwen3-coder:30b" # 19 GB: coding and agents, quick (MoE, 3B active)
    "qwen3.8:27b" # 18 GB: newest Qwen generalist; reads images
    "gemma3:27b" # 17 GB: Google's generalist; reads images
    "qwen3-embedding" # 5 GB: embeddings for Open WebUI document search
  ];

  # 52 GB of the 64 for the GPU (Apple's default is 48 GB), so a chat model and
  # the embedding model can be loaded together; leaves 12 GB for macOS + OrbStack.
  homestead.server.gpuMemoryLimitMB = 53248;

  # A fresh machine, so Homebrew holds exactly what the config lists:
  # `brew install`-ing something by hand is undone on the next `hs switch`.
  homebrew.onActivation.cleanup = "uninstall";

  networking = {
    hostName = "mini";
    localHostName = "mini";
    computerName = "mini";
  };
}
