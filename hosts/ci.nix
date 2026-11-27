# A GitHub Actions macOS runner. CI runs the real bootstrap.sh against this
# host, so it mirrors the mini as closely as a throwaway VM allows.
{ lib, ... }:
{
  homestead.user = "runner";
  homestead.repo = "/Users/runner/work/homestead/homestead";

  homestead.profiles.server.enable = true;
  homebrew.onActivation.cleanup = "none"; # the runner image ships its own brew packages

  # Keep the run short: one small cask proves the Homebrew path works, and
  # App Store installs need an Apple ID.
  homebrew.casks = lib.mkForce [ "stats" ];
  homebrew.masApps = lib.mkForce { };

  # A VM has no power-failure or freeze-restart hardware for systemsetup to set.
  power.restartAfterPowerFailure = lib.mkForce null;
  power.restartAfterFreeze = lib.mkForce null;
}
