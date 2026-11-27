# The daily-driver laptop: every app, every toolchain.
{ ... }:
{
  # macOS short username (`id -un`). bootstrap.sh offers to fix this if it's wrong.
  homestead.user = "kelechi";

  homestead.profiles.workstation.enable = true;

  # This Mac already has Homebrew packages that predate homestead. Leave
  # anything not listed here alone until you've reviewed it:
  #   brew bundle cleanup --file=/opt/homebrew/Brewfile   (dry run, lists strays)
  # then switch this to "uninstall" so the config is the source of truth.
  homebrew.onActivation.cleanup = "none";
}
