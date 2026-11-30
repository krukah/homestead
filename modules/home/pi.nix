# pi (pi.dev), the coding-agent harness, wired to the mini's Ollama.
#
# models.json is generated: one entry per chat model the mini declares
# (homestead.server.ollamaModels), so pulling a model there makes it appear in
# pi everywhere. On the mini pi talks to Ollama on localhost; on other Macs it
# goes over the tailnet. settings.json is a live dotfile (home/.pi/agent/), and
# auth.json (`/login` to Anthropic, OpenAI, …) stays local, out of the repo.
#
# Two fixes for qwen3-coder behind Ollama, which pi's defaults trip over:
# - SYSTEM.md replaces pi's default system prompt, which makes the model write
#   tool calls out as text instead of making them.
# - extensions/edit.ts (from sisyphus, pinned by flake.lock) replaces pi's
#   `edit`: its array-of-objects argument is something qwen3-coder can't emit,
#   Ollama's parser fails and ends the stream with no finish_reason.
{
  lib,
  pkgs,
  osConfig,
  inputs,
  ...
}:
let
  os = osConfig.homestead;
  onServer = os.profiles.server.enable;
  # The models live on the mini: read its list straight from its config.
  server = if onServer then osConfig else inputs.self.darwinConfigurations.mini.config;

  baseUrl = if onServer then "http://127.0.0.1:11434/v1" else "https://mini.${os.tailnet}:11434/v1";

  # Models that think before answering, and models that read images.
  reasons = [
    "gpt-oss"
    "phi4-reasoning"
    "-think"
    "qwen3:"
    "qwen3-abliterated"
    "glm-4.7-flash"
    "nemotron"
  ];
  sees = [
    "gemma3"
    "mistral-small3.2"
  ];
  matches = needles: id: lib.any (n: lib.hasInfix n id) needles;

  chatModels = lib.filter (id: !lib.hasInfix "embedding" id) (
    lib.attrNames server.homestead.server.ollamaModels
  );

  model = id: {
    inherit id;
    reasoning = matches reasons id;
    input = [ "text" ] ++ lib.optional (matches sees id) "image";
  };
in
{
  home.packages = [ pkgs.pi-coding-agent ];

  home.file.".pi/agent/models.json".text = lib.toJSON {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers.ollama = {
      name = "Ollama (mini)";
      inherit baseUrl;
      api = "openai-completions";
      apiKey = "ollama"; # Ollama ignores it; pi needs one to list the models
      models = map model chatModels;
    };
  };

  home.file.".pi/agent/SYSTEM.md".text = ''
    You are a coding agent working in the repository in the current directory.

    Tools: `read` shows a file, `edit` replaces exact text (oldText must match the file exactly and uniquely; keep it short), `write` creates or rewrites a whole file, `bash` runs commands. Call the tools directly; never write a tool call out as text.

    Make the change, check it (build, lint, tests; for Lean, `lake env lean <file>` elaborates one file fast), and stop with a short summary of what you changed. Don't add notes or summary files.
  '';

  home.file.".pi/agent/extensions/edit.ts".source = "${inputs.sisyphus}/sandbox/edit.ts";
}
