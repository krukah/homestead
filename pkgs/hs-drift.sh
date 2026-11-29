# shellcheck shell=bash
# `hs drift`: everything installed on this Mac that the config doesn't declare.
# Reads what *is* declared from /etc/homestead/manifest.json (written by
# modules/darwin/hs.nix on every switch) and compares it with what's actually
# here. Exits 1 if it found anything, so it can run on a schedule.

manifest="${HOMESTEAD_MANIFEST:-/etc/homestead/manifest.json}"
repo="${HOMESTEAD_REPO:-$(cat /etc/homestead/repo 2>/dev/null || echo "$HOME/Code/homestead")}"

if [[ ! -r "$manifest" ]]; then
  echo "hs drift: $manifest is missing; run \`hs switch\` once first" >&2
  exit 2
fi

found=0

# report TITLE HINT BODY: print a section, only if BODY isn't empty.
report() {
  [[ -z "$3" ]] && return 0
  found=1
  printf '\n%s\n' "$1"
  while IFS= read -r line; do printf '  %s\n' "$line"; done <<<"$3"
  printf '  -> %s\n' "$2"
}

# declared KEY: one declared value per line (a "tap/name" formula or cask
# reduced to "name", as brew lists it).
declared() {
  jq -r --arg k "$1" '.[$k][]? | tostring
    | if $k == "brews" or $k == "casks" then split("/") | last else . end' "$manifest"
}

# undeclared KEY: lines of stdin that aren't declared under KEY.
undeclared() {
  comm -23 <(sort -u) <(declared "$1" | sort -u)
}

have() { command -v "$1" >/dev/null 2>&1; }

# --- the config itself ------------------------------------------------------

report "uncommitted changes in $repo (not under version control until committed)" \
  "commit them, or \`git restore\` what you don't want" \
  "$(git -C "$repo" status --porcelain 2>/dev/null || true)"

# --- package managers -------------------------------------------------------

if have brew; then
  report "Homebrew formulae not in the config" \
    "brew uninstall <name>; CLI tools belong in modules/home/packages.nix" \
    "$(brew leaves --installed-on-request 2>/dev/null | sed 's#.*/##' | undeclared brews || true)"
  report "Homebrew casks not in the config" \
    "brew uninstall --cask <name>, or add it to modules/darwin/homebrew.nix" \
    "$(brew list --cask -1 2>/dev/null | undeclared casks || true)"
fi

if have mas; then
  ids="$(declared masApps)"
  extra=""
  while read -r id name; do
    [[ -z "$id" ]] && continue
    grep -qxF "$id" <<<"$ids" || extra+="$id $name"$'\n'
  done < <(mas list 2>/dev/null || true)
  report "App Store apps not in homebrew.masApps" \
    "delete the app, or add its id to homebrew.masApps" "${extra%$'\n'}"
fi

# Apps in /Applications that no cask or the App Store put there.
if have brew; then
  casks="$(brew info --cask --json=v2 --installed 2>/dev/null || true)"
  cask_apps="$(jq -r '.casks[].artifacts[] | objects | .app // empty | .[] | if type == "object" then .target else . end' <<<"$casks" |
    sed 's#.*/##' || true)"
  # Casks that run a .pkg installer (tailscale-app) list no `app`; the apps
  # are in that installer's receipt, named by the cask's uninstall `pkgutil`.
  # Receipt paths are relative to its install location, e.g. "Applications".
  for id in $(jq -r '.casks[].artifacts[] | objects | .uninstall // empty | .[] | objects | .pkgutil // empty | if type == "array" then .[] else . end' <<<"$casks" 2>/dev/null); do
    loc="$(pkgutil --pkg-info "$id" 2>/dev/null | sed -n 's#^location: /*##p')"
    cask_apps+=$'\n'"$(pkgutil --only-dirs --files "$id" 2>/dev/null |
      sed 's#^#'"${loc:+$loc/}"'#' | sed -n 's#^Applications/\([^/]*\.app\)$#\1#p')"
  done
  extra=""
  for app in /Applications/*.app; do
    [[ -e "$app" ]] || continue
    base="${app##*/}"
    [[ "$base" == Safari.app ]] && continue          # part of macOS
    [[ -e "$app/Contents/_MASReceipt" ]] && continue # App Store, covered above
    grep -qxF "$base" <<<"$cask_apps" || extra+="$base"$'\n'
  done
  report "apps in /Applications that no cask installed" \
    "drag to the Trash, or install it as a cask instead" "${extra%$'\n'}"
fi

if have nix; then
  report "imperative \`nix profile\` packages" \
    "nix profile remove <name>; add it to modules/home/packages.nix instead" \
    "$(nix profile list --json 2>/dev/null |
      jq -r '.elements | if type == "object" then keys[] else .[].attrPath end' || true)"
fi

# Directories where `cargo install`, `go install`, `uv tool`, `curl | sh`
# installers and friends drop binaries. Nix never writes to any of these.
gopath="$(go env GOPATH 2>/dev/null || echo "$HOME/go")"
rustup_proxies="cargo cargo-clippy cargo-fmt cargo-miri clippy-driver rls rust-analyzer rust-gdb rust-gdbgui rust-lldb rustc rustdoc rustfmt rustup"
extra=""
for dir in "$HOME/.cargo/bin" "$gopath/bin" "$HOME/.local/bin" "$HOME/.bun/bin" \
  "$HOME/.deno/bin" "$HOME/.foundry/bin" "$HOME/.npm-global/bin" "$HOME/Library/pnpm" \
  "$HOME/Library/Application Support/Coursier/bin" "$HOME"/Library/Python/*/bin; do
  [[ -d "$dir" ]] || continue
  for bin in "$dir"/*; do
    [[ -e "$bin" ]] || continue
    name="${bin##*/}"
    [[ "$dir" == "$HOME/.cargo/bin" && " $rustup_proxies " == *" $name "* ]] && continue
    extra+="$bin"$'\n'
  done
done
report "binaries installed outside Nix" \
  "remove them (cargo uninstall, uv tool uninstall, rm …); add the package to modules/home/packages.nix" \
  "${extra%$'\n'}"

extra=""
for dir in .nvm .sdkman .ghcup .pyenv .rbenv .asdf .volta .oh-my-zsh .bun .deno; do
  [[ -e "$HOME/$dir" ]] && extra+="$HOME/$dir"$'\n'
done
report "old toolchain managers homestead replaced" \
  "delete them once nothing needs them" "${extra%$'\n'}"

# --- pinned toolchains ------------------------------------------------------

if have rustup; then
  report "rustup toolchains not in homestead.rust.toolchains" \
    "rustup toolchain uninstall <name> (fine to keep if a project's rust-toolchain.toml pins it)" \
    "$(rustup toolchain list 2>/dev/null | grep -v '^no installed' | sed -E 's/ .*//; s/-(aarch64|x86_64)-apple-darwin$//' |
      undeclared rustToolchains || true)"
fi

if have elan; then
  report "Lean toolchains other than homestead.lean.default" \
    "elan toolchain uninstall <name> (fine to keep if a project's lean-toolchain pins it)" \
    "$(elan toolchain list 2>/dev/null | grep -v '^no installed' | sed 's/ .*//' | undeclared leanToolchains || true)"
fi

# --- add-only lists ---------------------------------------------------------

if have ollama && ollama list >/dev/null 2>&1; then
  pulled="$(ollama list | awk 'NR > 1 { print $1 }')"
  wanted="$(jq -r '.ollamaModels[] | if test(":") then . else . + ":latest" end' "$manifest")"
  report "Ollama models not in homestead.server.ollamaModels" \
    "ollama rm <model>, or declare it in hosts/<host>.nix" \
    "$(comm -23 <(sort -u <<<"$pulled") <(sort -u <<<"$wanted") | grep . || true)"
  report "declared Ollama models not pulled yet" \
    "they download in the background; progress in ~/Library/Logs/ollama-models.log" \
    "$(comm -13 <(sort -u <<<"$pulled") <(sort -u <<<"$wanted") | grep . || true)"
fi

# --- background services ----------------------------------------------------

extra=""
for plist in "$HOME"/Library/LaunchAgents/*.plist; do
  [[ -e "$plist" ]] || continue
  [[ "${plist##*/}" == org.nixos.* ]] && continue
  extra+="$plist"$'\n'
done
report "launch agents not managed by homestead" \
  "usually put there by an app or installer; remove the app or the plist" "${extra%$'\n'}"

if [[ "$found" == 0 ]]; then
  echo "no drift: everything here is declared in $repo"
fi
exit "$found"
