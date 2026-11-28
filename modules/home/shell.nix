# zsh + oh-my-zsh, translated from the old home/.zshrc, .zprofile and .zshenv.
{ config, lib, ... }:
{
  programs.zsh = {
    enable = true;

    # Classic layout (~/.zshrc, ~/.zsh_history). home-manager would otherwise
    # move both under ~/.config/zsh, and existing history would seem to vanish.
    dotDir = config.home.homeDirectory;
    history = {
      path = "${config.home.homeDirectory}/.zsh_history";
      size = 50000;
      save = 50000;
      extended = true; # timestamps
      share = true; # across open terminals
    };

    oh-my-zsh = {
      enable = true;
      theme = "robbyrussell";
      plugins = [
        "git"
        "vscode"
      ];
    };

    # Set before oh-my-zsh loads.
    localVariables = {
      # Skip oh-my-zsh's compinit permissions audit; Nix store paths on $fpath trip it.
      ZSH_DISABLE_COMPFIX = "true";
    };

    shellAliases = {
      gca = "git commit --amend";
      gcan = "git commit --amend --no-edit";
      gco = "git checkout";
      gcb = "git checkout -b";
      gst = "git status";
      gp = "git push";
      gpl = "git pull";
      glog = "git log --oneline --graph --decorate";
    };

    # After oh-my-zsh, so the prompt tweak wraps the theme's prompt.
    initContent = lib.mkAfter ''
      # Homebrew: casks' CLIs (code, docker, …) and anything brew-installed.
      if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
        # brew shellenv prepends itself; keep Nix-managed tools in front.
        path=(/etc/profiles/per-user/$USER/bin /run/current-system/sw/bin ''${path:#/etc/profiles/per-user/$USER/bin})
      fi

      # opam (OCaml), once `opam init` has run.
      [[ -r "$HOME/.opam/opam-init/init.zsh" ]] && source "$HOME/.opam/opam-init/init.zsh" >/dev/null 2>&1

      # AWS prompt: show the active profile, green if the session looks live.
      aws_prompt_info() {
        if [ -n "$AWS_PROFILE" ]; then
          if [ -d ~/.aws/sso/cache ] && [ -n "$(find ~/.aws/sso/cache -type f -mmin -60 2>/dev/null)" ]; then
            echo "%F{green}☁ $AWS_PROFILE%f "
          elif grep -q "aws_access_key_id" ~/.aws/credentials 2>/dev/null; then
            echo "%F{green}☁ $AWS_PROFILE%f "
          else
            echo "%F{red}☁ $AWS_PROFILE%f "
          fi
        else
          echo "%F{yellow}☁ none%f "
        fi
      }
      setopt PROMPT_SUBST
      PROMPT='$(aws_prompt_info)'$PROMPT

      # Secrets (API keys) live outside the repo.
      [[ -f "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
    '';
  };

  # Things installed outside Nix on purpose: `cargo install`, `uv tool`,
  # foundryup, elan toolchains.
  home.sessionPath = [
    "${config.home.homeDirectory}/.local/bin"
    "${config.home.homeDirectory}/.cargo/bin"
    "${config.home.homeDirectory}/.elan/bin"
    "${config.home.homeDirectory}/.foundry/bin"
  ];

  home.sessionVariables = {
    EDITOR = "nvim";
  };

  # Per-project environments: a flake.nix + `.envrc` with `use flake` loads
  # automatically on cd. nix-direnv caches them so it's instant after the first time.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    config.global.hide_env_diff = true;
  };

  # Ctrl-R fuzzy history, Ctrl-T fuzzy file picker.
  programs.fzf.enable = true;

  # `, cowsay hi` runs any nixpkgs program once without installing it, and a
  # mistyped/missing command says which package provides it.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;
}
