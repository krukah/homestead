#!/bin/bash
input=$(cat)

dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd' | sed "s|^$HOME|~|")
model=$(echo "$input" | jq -r '.model.display_name // "?"')
effort=$(echo "$input" | jq -r '.effort.level // empty')
pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
branch=$(git -C "$(echo "$input" | jq -r '.workspace.current_dir // .cwd')" --no-optional-locks branch --show-current 2>/dev/null)

cache="$HOME/.claude/usage-cache.json"
if [ -z "$(find "$cache" -maxdepth 0 -mmin -1 2>/dev/null)" ]; then
  ("$HOME/.claude/usage-refresh.sh" >/dev/null 2>&1 &) 2>/dev/null
fi

# One segment per limit window: session, week, and each per-model week.
usage=$(jq -r '
  def winlabel: if .kind == "session" then "5h"
    elif .kind == "weekly_all" then "7d"
    else (.scope.model.display_name // "7d") end;
  def paint(s): if .percent >= 90 then "\u001b[31m" + s + "\u001b[39m"
    elif .percent >= 75 then "\u001b[33m" + s + "\u001b[39m"
    else s end;
  [.limits // [] | .[] | paint("\(winlabel) \(.percent)%")] | join("  ")
' "$cache" 2>/dev/null)

out="$dir"
[ -n "$branch" ] && out="$out  ⎇ $branch"
out="$out  ◆ $model"
[ -n "$effort" ] && out="$out ($effort)"
[ -n "$pct" ] && out="$out  ▮ $(printf '%.0f' "$pct")%"
[ -n "$usage" ] && out="$out  ⧗ $usage"

printf '%s' "$out"
