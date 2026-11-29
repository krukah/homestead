{ inputs }: {
  # Build one Mac's system from the shared modules plus hosts/<host>.nix.
  mkDarwin =
    { host }:
    inputs.nix-darwin.lib.darwinSystem {
      specialArgs = { inherit inputs; };
      modules = [
        inputs.home-manager.darwinModules.home-manager
        inputs.nix-homebrew.darwinModules.nix-homebrew
        ../modules/darwin
        ../hosts/${host}.nix
        { homestead.host = host; }
      ];
    };
}
