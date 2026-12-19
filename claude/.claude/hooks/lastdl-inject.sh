#!/usr/bin/env bash
# lastdl-inject.sh — Claude Code UserPromptSubmit hook (AI-131).
#
# When a prompt contains the token @lastdl, print the absolute path of the
# most recent download so Claude Code adds it to the model's context. Same
# rule as the `lastdl` shell function in ~/.bash.d/20_bashrc_aliases and
# `lastmv` in ~/private-tools (newest birth time, ctime fallback, regular
# files only, dotfiles and partial downloads skipped), but self-contained:
# hooks run in a non-interactive shell where that function does not exist.
#
# One difference from `lastdl`, on purpose: every Downloads directory that
# exists is checked and the newest file wins (mac-container can have an
# empty ~/Downloads beside /mac-home's).
#
# Portable: bash 3.2 (macOS) and GNU bash, BSD and GNU stat, no jq and no
# Homebrew coreutils.
# macOS limit (KTA-127): there, back-dating mtime (wget, curl -R) moves the
# birth time back too, so such a download is not picked.
# A prompt without @lastdl costs one string match and prints nothing.
# This hook never blocks a prompt: every path out exits 0.

input=$(cat 2>/dev/null) || exit 0

# Fast path: no @lastdl anywhere in the payload.
case "$input" in
  *@lastdl*) ;;
  *) exit 0 ;;
esac

# Token check on the JSON text. JSON escapes (\n, \t, \r) become spaces
# first, so "@lastdl" at the start of a new line still counts; "x@lastdl"
# or "@lastdlfoo" do not.
flat=$(printf '%s' "$input" | sed 's/\\[ntr]/ /g')
if ! printf '%s' "$flat" | grep -Eq '(^|[^[:alnum:]_@.-])@lastdl([^[:alnum:]_-]|$)'; then
  exit 0
fi

# Selection (AI-208): the regular file with the newest birth (creation) time,
# or its ctime where the filesystem records no birth time (stat reports 0, as
# a /mac-home mount in mac-container can). The same rule as `lastmv` and the
# `lastdl` shell function (KTA-120), so all three name the same file.
# Birth time is when the file arrived; mtime can be back-dated (wget, curl -R)
# and ctime moves on any chmod or rename. Directories never win.
#
# One stat call per batch of files (find -exec ... +): Downloads directories
# hold thousands of entries and this hook has a 5-second timeout.
searched=""
for d in "$HOME/Downloads" /mac-home/Downloads; do
  [ -d "$d" ] || continue
  searched="$searched $d"
done

best=""
if [ -n "$searched" ]; then
  if stat -c %Z / >/dev/null 2>&1; then
    stat_gnu=1
  else
    stat_gnu=0
  fi
  best=$(
    for d in "$HOME/Downloads" /mac-home/Downloads; do
      [ -d "$d" ] || continue
      if [ "$stat_gnu" = 1 ]; then
        find "$d" -mindepth 1 -maxdepth 1 -type f ! -name '.*' \
          -exec stat -c '%W %Z %n' {} + 2>/dev/null
      else
        find "$d" -mindepth 1 -maxdepth 1 -type f ! -name '.*' \
          -exec stat -f '%B %c %N' {} + 2>/dev/null
      fi
    done | awk '
      {
        b = $1; c = $2; name = $0
        sub(/^[^ ]* [^ ]* /, "", name)
        if (name ~ /\.(part|crdownload|download)$/) next
        k = (b ~ /^[0-9]+$/ && b + 0 > 0) ? b + 0 : c + 0
        if (!seen || k > bk || (k == bk && c + 0 > bc)) {
          seen = 1; bk = k; bc = c + 0; best = name
        }
      }
      END { if (seen) print bk " " best }
    '
  )
fi

best_k=""
if [ -n "$best" ]; then
  best_k=${best%% *}
  best=${best#* }
fi

if [ -z "$best" ]; then
  if [ -z "$searched" ]; then
    echo "@lastdl: no Downloads directory exists on this host ($(hostname -s 2>/dev/null)); tell Kevin there is nothing for @lastdl to refer to."
  else
    echo "@lastdl: no completed download found in:$searched; tell Kevin there is nothing for @lastdl to refer to."
  fi
  exit 0
fi

# best_k is epoch seconds: GNU date takes -d @N, BSD date takes -r N.
when=$(date -d "@$best_k" '+%Y-%m-%d %H:%M' 2>/dev/null ||
  date -r "$best_k" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "an unknown time")

echo "@lastdl = $best"
echo "(Kevin's most recent download, a file that arrived $when. Wherever his prompt says @lastdl, it means this path. Open it with Read if the request needs its contents.)"
exit 0
