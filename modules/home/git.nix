# git identity and behavior. Written to ~/.config/git/config (read-only, from
# Nix). ~/.gitconfig stays a normal local file so `git config --global` and
# tools that write to it keep working; it's created empty if missing.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.git = {
    enable = true;
    lfs.enable = true;

    settings = {
      user = {
        name = "Kelechi Ukah";
        email = "ukahkelechi@gmail.com";
      };

      init.defaultBranch = "main";
      push.autoSetupRemote = true;

      # HTTPS pushes authenticate through `gh auth login`.
      credential = lib.genAttrs [ "https://github.com" "https://gist.github.com" ] (_: {
        helper = [
          ""
          "${lib.getExe pkgs.gh} auth git-credential"
        ];
      });
    };
  };

  home.packages = [
    # keep-sorted start
    pkgs.gh
    pkgs.git-filter-repo
    pkgs.lazygit
    # keep-sorted end
  ];

  # `git config --global` writes to ~/.gitconfig only if that file exists;
  # otherwise it tries the read-only Nix-managed file and fails.
  home.activation.gitconfigLocal = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [[ ! -e "${config.home.homeDirectory}/.gitconfig" ]]; then
      run rm -f "${config.home.homeDirectory}/.gitconfig"  # a dangling old stow symlink
      run install -m 0644 /dev/null "${config.home.homeDirectory}/.gitconfig"
    fi
  '';
}
