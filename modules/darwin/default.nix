# Everything every Mac gets. Hosts pick a profile and set their username.
{
  config,
  inputs,
  lib,
  ...
}:
{
  imports = [
    ./nix.nix
    ./system.nix
    ./homebrew.nix
    ./home.nix
    ./hs.nix
    ./profiles/workstation.nix
    ./profiles/server.nix
    # services.sisyphus (github:krukah/sisyphus), off unless a host enables it.
    inputs.sisyphus.darwinModules.default
  ];

  options.homestead = {
    host = lib.mkOption {
      type = lib.types.str;
      description = "This machine's name in `darwinConfigurations`.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      description = "macOS short username (`id -un`) that owns this machine.";
    };

    home = lib.mkOption {
      type = lib.types.str;
      default = "/Users/${config.homestead.user}";
      defaultText = lib.literalExpression ''"/Users/''${config.homestead.user}"'';
      description = "The user's home directory.";
    };

    repo = lib.mkOption {
      type = lib.types.str;
      default = "${config.homestead.home}/Code/homestead";
      defaultText = lib.literalExpression ''"''${config.homestead.home}/Code/homestead"'';
      description = ''
        Where this repo is checked out. Live-editable dotfiles under `home/`
        are symlinked from here, and `hs` rebuilds from here.
      '';
    };

    tailnet = lib.mkOption {
      type = lib.types.str;
      default = "tail90b957.ts.net";
      description = ''
        The tailnet's MagicDNS domain, for reaching the mini from other Macs.
        Not a secret: Tailscale's HTTPS certificates publish it in the public
        certificate-transparency logs.
      '';
    };

    profiles.workstation.enable = lib.mkEnableOption "the full desktop app set (comms, browsers, editors)";
    profiles.server.enable = lib.mkEnableOption "always-on home-server settings and services";
  };
}
