# VS Code itself comes from Homebrew (it self-updates, and Settings Sync keeps
# working). This makes sure these extensions are installed; it never removes
# ones you add by hand.
{ lib, ... }:
let
  extensions = [
    "1yib.rust-bundle"
    "adamsome.vscode-theme-gruvbox-minor"
    "amazonwebservices.aws-toolkit-vscode"
    "anthropic.claude-code"
    "dbaeumer.vscode-eslint"
    "dustypomerleau.rust-syntax"
    "esbenp.prettier-vscode"
    "fill-labs.dependi"
    "foxundermoon.shell-format"
    "github.vscode-github-actions"
    "jnoortheen.nix-ide"
    "mhutchie.git-graph"
    "mkhl.direnv"
    "ms-azuretools.vscode-containers"
    "ms-azuretools.vscode-docker"
    "ms-python.debugpy"
    "ms-python.isort"
    "ms-python.python"
    "ms-python.vscode-pylance"
    "ms-python.vscode-python-envs"
    "ms-toolsai.jupyter"
    "ms-toolsai.jupyter-keymap"
    "ms-toolsai.jupyter-renderers"
    "ms-vscode-remote.vscode-remote-extensionpack"
    "ms-vscode.vscode-typescript-next"
    "pkief.material-icon-theme"
    "redhat.java"
    "rust-lang.rust-analyzer"
    "vadimcn.vscode-lldb"
    "vscjava.vscode-java-pack"
    "yzhang.markdown-all-in-one"
  ];
in
{
  home.activation.vscodeExtensions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    code=/opt/homebrew/bin/code
    if [[ -x "$code" ]]; then
      installed="$("$code" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
      for ext in ${lib.escapeShellArgs extensions}; do
        if ! grep -qxF "$ext" <<<"$installed"; then
          run "$code" --install-extension "$ext" >/dev/null 2>&1 \
            || echo "vscode: couldn't install $ext (will retry next switch)" >&2
        fi
      done
    fi
  '';
}
