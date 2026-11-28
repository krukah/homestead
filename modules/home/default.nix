# The user's environment: shell, git, CLI tools, toolchains, dotfiles.
{ inputs, ... }:
{
  imports = [
    inputs.nix-index-database.homeModules.nix-index
    ./shell.nix
    ./git.nix
    ./packages.nix
    ./toolchains.nix
    ./dotfiles.nix
    ./vscode.nix
  ];

  # Bump only after reading the home-manager release notes.
  home.stateVersion = "26.05";

  xdg.enable = true;
}
