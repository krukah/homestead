# sisyphus (github:krukah/sisyphus), the coding loop, wired to this machine:
# its owner, the Rust toolchain homestead pins, and the Ollama models the
# server profile pulls. Hosts turn it on with `services.sisyphus.enable`.
{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.homestead;
  hm = config.home-manager.users.${cfg.user};
  sisyphus = config.services.sisyphus;
in
{
  imports = [ inputs.sisyphus.darwinModules.default ];

  config = lib.mkIf sisyphus.enable {
    services.sisyphus = {
      inherit (cfg) user home;
      rustVersion = lib.head hm.homestead.rust.toolchains;
    };

    assertions = [
      {
        assertion = cfg.profiles.server.enable;
        message = "services.sisyphus needs homestead.profiles.server (Ollama).";
      }
      {
        assertion = lib.elem (lib.removePrefix "ollama/" sisyphus.model) cfg.server.ollamaModels;
        message = "services.sisyphus.model (${sisyphus.model}) must be one of homestead.server.ollamaModels.";
      }
    ];
  };
}
