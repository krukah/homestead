#!/bin/bash
# Caches Claude subscription usage for the status line. The status line runs on
# every render, so it must never make a network call itself.
set -u

cache="$HOME/.claude/usage-cache.json"
lock="$HOME/.claude/.usage-refresh.lock"

# Reclaim a lock left behind by a killed refresh.
if [ -d "$lock" ] && [ -z "$(find "$lock" -maxdepth 0 -mmin -2 2>/dev/null)" ]; then
  rmdir "$lock" 2>/dev/null
fi
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock" 2>/dev/null' EXIT

token=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null |
  jq -r '.claudeAiOauth.accessToken // empty')
[ -n "$token" ] || exit 0

tmp=$(mktemp "${TMPDIR:-/tmp}/claude-usage.XXXXXX") || exit 0
if curl -sf --max-time 10 \
  -H "Authorization: Bearer $token" \
  -H "anthropic-beta: oauth-2025-04-20" \
  https://api.anthropic.com/api/oauth/usage >"$tmp" 2>/dev/null &&
  jq -e '.limits' "$tmp" >/dev/null 2>&1; then
  mv "$tmp" "$cache"
fi
rm -f "$tmp"

# Back off for a full interval even when the fetch failed.
touch "$cache" 2>/dev/null
