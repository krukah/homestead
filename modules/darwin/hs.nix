# The `hs` command, plus the facts it needs: which host this is, where the
# repo lives, and (for `hs drift`) what this host's config declares.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homestead;
  hs = pkgs.callPackage ../../pkgs/hs.nix { };

  # Named script for the weekly check: System Settings → Login Items lists
  # background jobs by the file name of the program they start.
  drift = pkgs.writeShellScriptBin "homestead-drift" ''
    ${lib.getExe hs} drift > "$HOME/Library/Logs/homestead-drift.log" 2>&1 \
      || /usr/bin/osascript -e 'display notification "Things are installed that the config doesn'"'"'t declare. Run: hs drift" with title "homestead"'
  '';
in
{
  options.homestead.launchAgents = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "io.github.krukah.sisyphus" ];
    description = ''
      Labels of launch agents in ~/Library/LaunchAgents that a tool installs and
      manages itself (outside homestead), so `hs drift` doesn't report them.
    '';
  };

  config.environment.systemPackages = [
    hs
    pkgs.nh
  ];

  config.environment.etc."homestead/host".text = cfg.host;
  config.environment.etc."homestead/repo".text = cfg.repo;

  # Everything installed outside the Nix store that the config asks for.
  # `hs drift` compares this against what's actually on the machine.
  config.environment.etc."homestead/manifest.json".text = lib.toJSON {
    brews = map (b: b.name) config.homebrew.brews;
    casks = map (c: c.name) config.homebrew.casks;
    masApps = lib.attrValues config.homebrew.masApps;
    ollamaModels = cfg.server.ollamaModels;
    inherit (cfg) launchAgents;
  };

  config.environment.variables.NH_FLAKE = cfg.repo;

  # Weekly drift check, Monday 09:00: a notification if anything turned up.
  # Full report: ~/Library/Logs/homestead-drift.log
  config.launchd.user.agents.homestead-drift.serviceConfig = {
    ProgramArguments = [ (lib.getExe drift) ];
    EnvironmentVariables.PATH = lib.concatStringsSep ":" [
      "/etc/profiles/per-user/${cfg.user}/bin"
      "/run/current-system/sw/bin"
      "/nix/var/nix/profiles/default/bin"
      "/opt/homebrew/bin"
      "/usr/bin"
      "/bin"
      "/usr/sbin"
      "/sbin"
    ];
    StartCalendarInterval = [
      {
        Weekday = 1;
        Hour = 9;
        Minute = 0;
      }
    ];
  };
}
