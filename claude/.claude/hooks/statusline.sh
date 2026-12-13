#!/usr/bin/env bash
# Claude Code status line (AI-198). Replaces the get-shit-done (GSD) status line.
#
# Shows:  <model> │ <directory> (<git branch>) │ ctx <used>%
#
# Claude Code pipes the session's JSON on stdin and prints whatever this writes. It reads
# .model.display_name, .workspace.current_dir and .context_window.remaining_percentage; a field
# that is missing is left out. Uses jq when present, otherwise python3, and always exits 0 so a
# missing tool never breaks the prompt.
#
# Registered per host in ~/.claude/settings.json (never tracked):
#   "statusLine": { "type": "command", "command": "bash \"$HOME/.claude/hooks/statusline.sh\"" }

input="$(cat)"

if command -v jq >/dev/null 2>&1; then
  IFS=$'\t' read -r model dir remaining < <(
    printf '%s' "$input" | jq -r '[
      (.model.display_name // "Claude"),
      (.workspace.current_dir // .cwd // ""),
      ((.context_window.remaining_percentage // "") | tostring)
    ] | @tsv' 2>/dev/null
  )
elif command -v python3 >/dev/null 2>&1; then
  IFS=$'\t' read -r model dir remaining < <(
    printf '%s' "$input" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    d = {}
m = (d.get("model") or {}).get("display_name") or "Claude"
w = (d.get("workspace") or {}).get("current_dir") or d.get("cwd") or ""
r = (d.get("context_window") or {}).get("remaining_percentage")
print("\t".join([m, w, "" if r is None else str(r)]))
' 2>/dev/null
  )
fi

model="${model:-Claude}"
dir="${dir:-$PWD}"

dim=$'\033[2m'
reset=$'\033[0m'

shown="$dir"
case "$dir" in
  "$HOME"|"$HOME"/*) shown="~${dir#"$HOME"}" ;;
esac

out="${dim}${model}${reset} │ ${dim}${shown}${reset}"

branch="$(git -C "$dir" symbolic-ref --quiet --short HEAD 2>/dev/null \
  || git -C "$dir" rev-parse --short HEAD 2>/dev/null)"
[ -n "$branch" ] && out="${out} ${dim}(${branch})${reset}"

if [[ "$remaining" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  used=$(( 100 - ${remaining%.*} ))
  if   [ "$used" -ge 80 ]; then color=$'\033[31m'
  elif [ "$used" -ge 60 ]; then color=$'\033[33m'
  else                          color=$'\033[32m'
  fi
  out="${out} │ ${color}ctx ${used}%${reset}"
fi

printf '%s' "$out"
exit 0
