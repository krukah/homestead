# Stow, in Nix: every file under home/ is symlinked into $HOME at the same
# relative path. The links point at the live checkout (not a read-only store
# copy), so tools that rewrite their config (btop, htop, gitk, Zed, Claude
# Code) keep working, and editing ~/.config/zed/settings.json edits the repo.
#
# New dotfile: put it under home/, `git add` it (flakes only see tracked
# files), then `hs switch`.
{
  config,
  lib,
  osConfig,
  ...
}:
let
  src = ../../home;
  repoHome = "${osConfig.homestead.repo}/home";

  files = map (path: lib.removePrefix "${toString src}/" (toString path)) (
    lib.filesystem.listFilesRecursive src
  );
in
{
  home.file = lib.genAttrs files (rel: {
    source = config.lib.file.mkOutOfStoreSymlink "${repoHome}/${rel}";
  });

  # Screenshots land here (see system.defaults.screencapture).
  home.activation.screenshotDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${config.home.homeDirectory}/Pictures/Screenshots"
  '';
}
