#!/usr/bin/env bash
# New Mac → homestead, from nothing. Safe to re-run if anything fails partway.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/krukah/homestead/main/bootstrap.sh) [host]
#
# Use `bash <(curl …)`, not `curl … | bash`. A pipe takes the keyboard away from
# the script, and the installers below need it to ask for your password.
#
# What it does: Command Line Tools → Nix → clone this repo → build the host's
# system → activate it (nix-darwin + home-manager + Homebrew apps). After that,
# day to day is just `hs switch`.
#
# Overrides (mostly for CI):
#   HOMESTEAD_HOST       which machine (a darwinConfigurations entry: laptop, mini, …)
#   HOMESTEAD_REPO_DIR   checkout location (default ~/Code/homestead)
#   HOMESTEAD_REF        branch or commit to check out on first clone (default main)
#   HOMESTEAD_YES=1      never prompt; take the default answer
set -euo pipefail

REPO_URL="https://github.com/krukah/homestead.git"
REPO_DIR="${HOMESTEAD_REPO_DIR:-$HOME/Code/homestead}"
REF="${HOMESTEAD_REF:-main}"
HOST="${1:-${HOMESTEAD_HOST:-}}"
YES="${HOMESTEAD_YES:-}"
NIX_INSTALLER_URL="https://channels.nixos.org/nix-latest/nix-installer"
NIX_BIN=/nix/var/nix/profiles/default/bin

# Files nix-darwin takes over. Pre-existing copies (from macOS, the Nix
# installer, or the old Brewfile bootstrap) are moved aside, and put back if
# activation fails, so a failed run never leaves shells without Nix.
ETC_FILES=(/etc/nix/nix.conf /etc/bashrc /etc/zshrc /etc/zshenv /etc/zprofile /etc/pam.d/sudo_local)

step() { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die() {
  printf '\033[1;31mxx\033[0m %s\n' "$*" >&2
  exit 1
}
ask() { # yes/no, default yes
  [[ -n "$YES" ]] && return 0
  local reply=""
  read -r -p "    $1 [Y/n] " reply </dev/tty || true
  [[ -z "$reply" || "$reply" =~ ^[Yy] ]]
}
nix() { "$NIX_BIN/nix" --extra-experimental-features 'nix-command flakes' "$@"; }

keepalive=""
moved=()
cleanup() {
  [[ -n "$keepalive" ]] && kill "$keepalive" 2>/dev/null || true
}
trap cleanup EXIT

restore_etc() {
  local f
  # ${a[@]+…}: macOS's bash 3.2 treats an empty array as unset under `set -u`.
  for f in ${moved[@]+"${moved[@]}"}; do
    warn "restoring $f"
    sudo mv -f "$f.before-nix-darwin" "$f"
  done
  moved=()
}

# --- preflight ---------------------------------------------------------------

[[ "$(uname -s)" == Darwin ]] || die "homestead is for macOS"
[[ "$(uname -m)" == arm64 ]] || die "homestead targets Apple silicon (aarch64-darwin)"
[[ "$EUID" -ne 0 ]] || die "run as your normal user, not root (it asks for sudo when needed)"

step "sudo (asked once, kept alive until this script exits)"
sudo -v
(while kill -0 "$$" 2>/dev/null; do
  sudo -n true
  sleep 50
done) 2>/dev/null &
keepalive=$!

# --- Command Line Tools ------------------------------------------------------
# git, clang and the macOS SDK that cargo, cc and friends link against. Installed
# headlessly (no dialog), the same way Homebrew's installer does it, so this
# also works over SSH.

step "Xcode Command Line Tools"
if xcode-select -p >/dev/null 2>&1; then
  info "already installed"
else
  placeholder=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
  sudo touch "$placeholder"
  label="$(/usr/sbin/softwareupdate -l 2>/dev/null |
    grep -B 1 -E 'Command Line Tools' |
    awk -F'*' '/^ *\*/ {print $2}' |
    sed -e 's/^ *Label: //' -e 's/^ *//' |
    sort -V |
    tail -n1 || true)"
  if [[ -n "$label" ]]; then
    info "installing $label"
    sudo /usr/sbin/softwareupdate -i "$label"
  fi
  sudo rm -f "$placeholder"
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install 2>/dev/null || true
    die "finish the Command Line Tools install in the dialog that just opened, then re-run"
  fi
fi

# --- Nix -----------------------------------------------------------------------

step "Nix"
if [[ -x "$NIX_BIN/nix" ]]; then
  info "already installed: $("$NIX_BIN/nix" --version)"
else
  curl -sSfL "$NIX_INSTALLER_URL" | sh -s -- install --no-confirm
fi
set +u # the profile script isn't written for `set -u`
# shellcheck disable=SC1091
. /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
set -u

# --- the repo ------------------------------------------------------------------

step "homestead → $REPO_DIR"
if [[ -d "$REPO_DIR/.git" ]]; then
  info "already cloned ($(git -C "$REPO_DIR" rev-parse --abbrev-ref HEAD) @ $(git -C "$REPO_DIR" rev-parse --short HEAD))"
else
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone "$REPO_URL" "$REPO_DIR"
  git -C "$REPO_DIR" checkout -q "$REF"
fi

hosts="$(nix eval --raw "$REPO_DIR#darwinConfigurations" --apply 'c: toString (builtins.attrNames c)')"
if [[ -z "$HOST" ]]; then
  [[ -z "$YES" ]] || die "set HOMESTEAD_HOST (one of: $hosts)"
  printf '    Which machine is this? (%s): ' "$hosts"
  read -r HOST </dev/tty
fi
[[ " $hosts " == *" $HOST "* ]] || die "unknown host '$HOST' (have: $hosts)"
info "host: $HOST"

# The config names the account it manages. Offer to fix it rather than
# configure a user that doesn't exist.
want="$(nix eval --raw "$REPO_DIR#darwinConfigurations.$HOST.config.homestead.user")"
me="$(id -un)"
if [[ "$want" != "$me" ]]; then
  warn "hosts/$HOST.nix manages user '$want', but you are '$me'"
  ask "Change it to \"$me\" in hosts/$HOST.nix?" || die "edit homestead.user in hosts/$HOST.nix, then re-run"
  sed -i '' "s/homestead.user = \"$want\";/homestead.user = \"$me\";/" "$REPO_DIR/hosts/$HOST.nix"
  info "updated; commit that when convenient"
fi

repo_cfg="$(nix eval --raw "$REPO_DIR#darwinConfigurations.$HOST.config.homestead.repo")"
if [[ "$(cd "$REPO_DIR" && pwd -P)" != "$repo_cfg" ]]; then
  warn "dotfiles will link to $repo_cfg, but the checkout is at $REPO_DIR"
  warn "move the checkout there, or set homestead.repo in hosts/$HOST.nix"
fi

# --- build + activate ----------------------------------------------------------

step "Building $HOST (first run downloads a few GB; later runs are incremental)"
system="$(nix build --no-link --print-out-paths "$REPO_DIR#darwinConfigurations.$HOST.system")"
info "$system"

# The pre-Nix bootstrap used GNU stow, which links whole directories into the
# checkout when it can ("folding": ~/.config → ~/Code/homestead/home/.config).
# Through such a link, home-manager would write into the repo itself and
# replace tracked files with symlinks to themselves. So turn each folded
# directory back into a real one first, copying its contents out (that keeps
# any app state written through the link). Plain file links are fine as they
# are: home-manager relinks them. A no-op on a fresh Mac.
step "Retiring old stow directory links"
repo_name="$(basename "$REPO_DIR")"
unfolded=0
while IFS= read -r rel; do
  link="$HOME/$rel"
  [[ -L "$link" && -d "$link" ]] || continue
  target="$(readlink "$link")"
  [[ "$target" == /* ]] || target="$(dirname "$link")/$target"
  case "$target" in
    */"$repo_name"/home | */"$repo_name"/home/*) ;;
    *) continue ;;
  esac
  src="$(cd "$link" && pwd -P)"
  info "$link: was a link into the repo; making it a real directory"
  rm "$link"
  mkdir -p "$link"
  cp -Rp "$src/." "$link/"
  unfolded=$((unfolded + 1))
done < <(cd "$REPO_DIR/home" && find . -type f | sed 's|^\./||' |
  awk -F/ '{ p = ""; for (i = 1; i < NF; i++) { p = (p == "" ? $i : p "/" $i); print p } }' |
  sort -u)
if [[ $unfolded -gt 0 ]]; then
  info "app state written through those links is still in the repo as untracked"
  info "files; once things work, \`git -C $REPO_DIR status\` shows what to clean up"
else
  info "none"
fi

step "Activating"
for f in "${ETC_FILES[@]}"; do
  if [[ -e "$f" && ! -L "$f" ]]; then
    info "moving aside $f → $f.before-nix-darwin"
    sudo mv "$f" "$f.before-nix-darwin"
    moved+=("$f")
  fi
done

# Exactly what `darwin-rebuild switch` does, minus needing it on PATH yet.
# -H: run with root's HOME so nothing root-owned lands in yours.
if sudo -H "$NIX_BIN/nix-env" -p /nix/var/nix/profiles/system --set "$system" &&
  sudo -H "$system/activate"; then
  moved=()
else
  restore_etc
  die "activation failed (output above). /etc is back as it was; fix and re-run."
fi

# --- after ---------------------------------------------------------------------

step "GitHub auth"
gh="/etc/profiles/per-user/$me/bin/gh"
if [[ -n "$YES" ]]; then
  info "skipped (non-interactive)"
elif "$gh" auth status >/dev/null 2>&1; then
  info "already logged in"
else
  "$gh" auth login --git-protocol https --web || warn "gh auth login failed; run it later"
fi

step "Done. Open a new terminal (or run: exec zsh), then:"
cat <<EOF
    hs status            what this machine is and where its config lives
    hs switch            apply edits to the repo
    hs help              everything else

  Still manual (secrets and sign-ins never live in the repo):
    - 1Password: sign in; turn on its SSH agent for git/ssh keys
    - ~/.zshrc.local: API keys (OPENAI_API_KEY, ANTHROPIC_API_KEY, …)
    - claude: run once to sign in; VS Code: Settings Sync
    - aws configure sso; gcloud auth login (if needed)
    - App Store sign-in (Mac App Store apps install on the next hs switch)
EOF
if [[ "$HOST" == mini ]]; then
  cat <<'EOF'
  Mini only:
    - sudo tailscale up                 join your tailnet
    - hs server up                      start Open WebUI (open OrbStack once first)
    - ollama pull <model>               then chat at http://localhost:3000
    - System Settings → Users & Groups → Automatically log in (so Ollama starts
      after a power cut; FileVault must be off for that)
EOF
fi
