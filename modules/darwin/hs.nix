# The `hs` command, plus the two facts it needs: which host this is, and where
# the repo lives.
{ config, pkgs, ... }:
let
  cfg = config.homestead;
in
{
  environment.systemPackages = [
    (pkgs.callPackage ../../pkgs/hs.nix { })
    pkgs.nh
  ];

  environment.etc."homestead/host".text = cfg.host;
  environment.etc."homestead/repo".text = cfg.repo;

  environment.variables.NH_FLAKE = cfg.repo;
}
