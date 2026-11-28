# VS Code itself comes from Homebrew (it self-updates). homestead owns the
# extension list: turn off "Extensions" in VS Code's Settings Sync so the two
# don't fight. This installs anything missing; it never removes extensions.
{ lib, ... }:
let
  extensions = [
    "anthropic.claude-code"
    "dbaeumer.vscode-eslint"
    "esbenp.prettier-vscode"
    "jnoortheen.nix-ide"
    "ms-azuretools.vscode-containers" # Docker via OrbStack
    "ms-python.python" # brings Pylance and the debugger with it
    "rust-lang.rust-analyzer"
    "vadimcn.vscode-lldb" # Rust/C debugger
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
