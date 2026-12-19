#!/usr/bin/env bash
# lastdl-inject.test.sh — offline tests for the Claude Code @lastdl hook
# (claude/.claude/hooks/lastdl-inject.sh, AI-131, AI-208).
#
# Feeds the hook UserPromptSubmit-style JSON on stdin with a scratch HOME
# under mktemp; the real ~/Downloads is never read or touched. Checks the
# birth-time selection, the ctime fallback (through a stand-in `stat` that
# reports no birth times), the directory/dotfile/partial-download skips, the
# token matching, the empty and missing Downloads messages, exit 0 on every
# path, and the time taken on a 3000-file Downloads (the hook has a 5 s
# timeout). /mac-home/Downloads is not exercised: it is a fixed path.
#
# Run from anywhere:
#   bash ~/.dotfiles/claude-setup/lastdl-inject.test.sh
#
# Exit 0 when every check passes, 1 when any fails (each failure is named).

set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="${HERE}/../claude/.claude/hooks/lastdl-inject.sh"
REAL_STAT="$(command -v stat)"
export REAL_STAT
[ -r "${HOOK}" ] || { echo "FATAL: cannot read ${HOOK}"; exit 2; }

ROOT="$(mktemp -d)"
trap 'rm -rf "${ROOT}"' EXIT
mkdir -p "${ROOT}/nobirth"
cat > "${ROOT}/nobirth/stat" <<'EOF'
#!/usr/bin/env bash
# pipefail: keep the real stat's exit status, or the GNU/BSD probe
# (`stat -c %Z /`) succeeds on macOS and the BSD branch is never taken (KTA-127).
set -o pipefail
"${REAL_STAT}" "$@" | sed -E 's/^-?[0-9]+ /0 /'
EOF
chmod +x "${ROOT}/nobirth/stat"

probe="${ROOT}/probe"; : > "${probe}"
if b=$("${REAL_STAT}" -c %W "${probe}" 2>/dev/null); then :; else b=$("${REAL_STAT}" -f %B "${probe}" 2>/dev/null || echo 0); fi
case "${b}" in ''|0|-*|*[!0-9]*) HAS_BIRTH=0 ;; *) HAS_BIRTH=1 ;; esac

pass=0 fail=0
ok()  { pass=$((pass + 1)); echo "ok   - $1"; }
bad() { fail=$((fail + 1)); echo "FAIL - $1"; echo "       expected: $2"; echo "       observed: $3"; }
fresh_home() { local h; h="$(mktemp -d "${ROOT}/home.XXXXXX")"; mkdir -p "${h}/Downloads"; echo "${h}"; }
tick() { sleep 1.1; }

# hook HOME JSON [PATH-prefix]: stdout of the hook; sets RC to its status.
RC=0
hook() {
    local out
    out="$(printf '%s' "$2" | HOME="$1" PATH="${3:+$3:}${PATH}" bash "${HOOK}" 2>/dev/null)"
    RC=$?
    printf '%s' "${out}"
}
P='{"prompt":"look at @lastdl"}'
picked() { printf '%s\n' "$1" | sed -n 's/^@lastdl = //p'; }

expect_pick() {   # NAME HOME BASENAME [PATH-prefix]
    local out got
    out="$(hook "$2" "${P}" "${4:-}")"; got="$(picked "${out}")"
    if [ "${RC}" -eq 0 ] && [ "${got}" = "$2/Downloads/$3" ]; then ok "$1"; else bad "$1" "$2/Downloads/$3, exit 0" "${got:-<nothing>}, exit ${RC}"; fi
}

# 1. Birth time beats mtime and ctime: the older file gets the newer mtime and
#    the newer ctime. Portable: nothing is back-dated (KTA-127).
if [ "${HAS_BIRTH}" = 1 ]; then
    h="$(fresh_home)"
    : > "${h}/Downloads/older.txt"; tick
    : > "${h}/Downloads/newest.txt"; tick
    touch "${h}/Downloads/older.txt"
    chmod 600 "${h}/Downloads/older.txt"
    expect_pick "birth time wins over mtime and ctime" "${h}" "newest.txt"
else
    echo "skip - birth time wins (this filesystem records no birth times)"
fi

# 1b. A back-dated mtime (wget, curl -R) keeps its birth time. Linux only: on
#     macOS, setting mtime earlier than the birth time moves the birth time
#     back too (KTA-127).
if [ "${HAS_BIRTH}" = 1 ] && [ "$(uname -s)" != Darwin ]; then
    h="$(fresh_home)"
    : > "${h}/Downloads/older.txt"; tick
    : > "${h}/Downloads/newest.txt"
    touch -t 202001010000 "${h}/Downloads/newest.txt"
    expect_pick "back-dated mtime keeps its birth time" "${h}" "newest.txt"
else
    echo "skip - back-dated mtime (macOS moves birth time back with it, or no birth times)"
fi

# 2. Directories, dotfiles and partial downloads never win.
h="$(fresh_home)"
: > "${h}/Downloads/real file.pdf"; tick
mkdir "${h}/Downloads/new-folder"
: > "${h}/Downloads/.hidden"
: > "${h}/Downloads/a.part"; : > "${h}/Downloads/b.crdownload"; : > "${h}/Downloads/c.download"
expect_pick "skips directories, dotfiles and partial downloads" "${h}" "real file.pdf"

# 3. No birth time recorded: ctime decides.
h="$(fresh_home)"
: > "${h}/Downloads/first.txt"; tick
: > "${h}/Downloads/second.txt"; tick
chmod 600 "${h}/Downloads/first.txt"
expect_pick "falls back to ctime without birth times" "${h}" "first.txt" "${ROOT}/nobirth"

# 4. Token matching.
h="$(fresh_home)"; : > "${h}/Downloads/x.txt"
for case in '{"prompt":"nothing here"}' '{"prompt":"mail me@lastdl"}' '{"prompt":"@lastdlfoo"}'; do
    out="$(hook "${h}" "${case}")"
    if [ "${RC}" -eq 0 ] && [ -z "${out}" ]; then ok "no output for ${case}"; else bad "no output for ${case}" "nothing, exit 0" "${out:-<nothing>}, exit ${RC}"; fi
done
out="$(hook "${h}" '{"prompt":"first line\n@lastdl second line"}')"
if [ "$(picked "${out}")" = "${h}/Downloads/x.txt" ]; then ok "token at the start of a new line"; else bad "token at the start of a new line" "${h}/Downloads/x.txt" "${out:-<nothing>}"; fi
if printf '%s' "${out}" | grep -q 'a file that arrived 20[0-9][0-9]-'; then ok "reports the arrival time"; else bad "reports the arrival time" "'a file that arrived YYYY-…'" "${out}"; fi

# 5. Nothing to offer: a message, still exit 0.
h="$(fresh_home)"; : > "${h}/Downloads/only.part"
out="$(hook "${h}" "${P}")"
if [ "${RC}" -eq 0 ] && printf '%s' "${out}" | grep -q 'no completed download found'; then ok "empty Downloads"; else bad "empty Downloads" "'no completed download found', exit 0" "${out:-<nothing>}, exit ${RC}"; fi
if [ ! -d /mac-home/Downloads ]; then
    h="$(mktemp -d "${ROOT}/home.XXXXXX")"
    out="$(hook "${h}" "${P}")"
    if [ "${RC}" -eq 0 ] && printf '%s' "${out}" | grep -q 'no Downloads directory exists'; then ok "no Downloads directory"; else bad "no Downloads directory" "'no Downloads directory exists', exit 0" "${out:-<nothing>}, exit ${RC}"; fi
fi

# 6. Speed: 3000 files, well inside the 5 s hook timeout.
h="$(fresh_home)"
( cd "${h}/Downloads" && i=0 && while [ "${i}" -lt 3000 ]; do : > "f${i}.dat"; i=$((i + 1)); done )
tick; : > "${h}/Downloads/latest.bin"
t0=$(date +%s)
expect_pick "3000-file Downloads picks the newest" "${h}" "latest.bin"
el=$(( $(date +%s) - t0 ))
if [ "${el}" -le 2 ]; then ok "3000 files in ${el}s"; else bad "speed" "<= 2s" "${el}s"; fi

echo "${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
