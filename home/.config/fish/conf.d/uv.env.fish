
# uv used to come from its own installer, which wrote env.fish; Nix puts uv on PATH now.
test -f "$HOME/.local/bin/env.fish"; and source "$HOME/.local/bin/env.fish"
