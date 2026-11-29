# Nix itself: daemon settings, garbage collection, and pinning the registry
# so `nix shell nixpkgs#foo` reuses this flake's nixpkgs instead of downloading
# another one.
{ inputs, lib, ... }: {
  nix = {
    enable = true;

    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      # Admins can add binary caches from a project's flake (nixConfig).
      trusted-users = [ "@admin" ];
      warn-dirty = false;
    };

    # Weekly cleanup, Sunday 03:15. Keeps a month of generations to roll back to.
    gc = {
      automatic = true;
      interval = {
        Weekday = 0;
        Hour = 3;
        Minute = 15;
      };
      options = "--delete-older-than 30d";
    };
    # Hard-link identical files in the store. (The `auto-optimise-store`
    # setting can corrupt the store on macOS; this scheduled job is the safe
    # equivalent.)
    optimise.automatic = true;

    registry.nixpkgs.flake = inputs.nixpkgs;
    nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
    channel.enable = false;
  };

  # Only the unfree packages named here are allowed, so nothing unfree sneaks in.
  nixpkgs.config.allowUnfreePredicate = pkg: lib.elem (lib.getName pkg) [ "terraform" ];

  # Deprecated package aliases don't evaluate, so every package has one name.
  nixpkgs.config.allowAliases = false;

  nixpkgs.hostPlatform = "aarch64-darwin";
}
