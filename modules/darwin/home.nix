# Wire home-manager into nix-darwin: one `hs switch` applies both the system
# and the user's dotfiles, so they can never drift apart.
{ config, inputs, ... }:
{
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = { inherit inputs; };

    # Files that existed before homestead managed them (e.g. old stow symlinks,
    # an installer-written ~/.zshrc) get moved aside instead of failing the switch.
    backupFileExtension = "before-homestead";
    overwriteBackup = true;

    users.${config.homestead.user} = import ../home;
  };
}
