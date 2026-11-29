# The M5 Mac mini: always-on home server, local LLMs, containers.
{ ... }:
{
  # macOS short username (`id -un`). bootstrap.sh offers to fix this if it's wrong.
  homestead.user = "krukah";

  homestead.profiles.server.enable = true;

  # Pulled automatically after `hs switch`; see what's there with `ollama list`.
  homestead.server.ollamaModels = [ "qwen3:8b" ];

  # A fresh machine, so Homebrew holds exactly what the config lists:
  # `brew install`-ing something by hand is undone on the next `hs switch`.
  homebrew.onActivation.cleanup = "uninstall";

  networking = {
    hostName = "mini";
    localHostName = "mini";
    computerName = "mini";
  };
}
