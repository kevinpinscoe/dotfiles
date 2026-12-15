#!/usr/bin/env bash
# Regression tests for the github.com credential helpers in git/.gitconfig (KSA-279).
#
#   bash tests/github-credential-helper.test.sh [WRAPPER]
#
# WRAPPER is the KSA-174 brokered gh wrapper to test the full chain with (default
# ~/private-tools/gh). It is copied into a scratch HOME; without it the brokered-chain cases are
# skipped and a stub wrapper stands in for the rest.
#
# Every credential here is synthetic. gh, parzival and uname are stubs, so the Darwin and Linux
# cases run on either OS. Nothing outside the scratch directory is read or written, and no real
# gh, keyring, OpenBao or parzival is touched: git runs under `env -i` with a scratch HOME,
# GIT_CONFIG_NOSYSTEM=1 and GIT_CONFIG_GLOBAL pointing at this repository's git/.gitconfig.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
GITCONFIG="$REPO/git/.gitconfig"
HELPER="$REPO/git/.config/git/github-credential-helper"
WRAPPER_SRC="${1:-$HOME/private-tools/gh}"

pass=0 fail=0 skip=0
ok()   { pass=$((pass + 1)); printf 'ok   %s\n' "$*"; }
bad()  { fail=$((fail + 1)); printf 'FAIL %s\n' "$*"; }
skp()  { skip=$((skip + 1)); printf 'skip %s\n' "$*"; }
check() { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }

T="$(mktemp -d "${TMPDIR:-/tmp}/gh-cred-helper-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT

SYN_BROKERED="SYNTHETIC-brokered-agent-pat-0001"
SYN_ENV="SYNTHETIC-env-token-0002"
SYN_KEYRING="SYNTHETIC-keyring-login-0003"

STUB="$T/stub"; mkdir -p "$STUB"

# The "real" gh. Inside a parzival-rendered GH_CONFIG_DIR it answers with the brokered PAT;
# otherwise with GH_TOKEN if set, else a keyring login: what ordinary gh would hand out.
cat > "$STUB/gh" <<'EOF'
#!/bin/sh
printf 'gh %s|GH_TOKEN=%s|GH_CONFIG_DIR=%s\n' "$*" "${GH_TOKEN:+set}" "${GH_CONFIG_DIR:-}" >> "$LOG_GH"
cat >/dev/null
[ "$1 $2 $3" = "auth git-credential get" ] || exit 0
case "${GH_CONFIG_DIR:-}" in
    */parzival-[0-9]*) printf 'username=x-access-token\npassword=%s\n' "$SYN_BROKERED" ;;
    *) if [ -n "${GH_TOKEN:-}" ]; then t="$GH_TOKEN"; else t="$SYN_KEYRING"; fi
       printf 'username=kevin\npassword=%s\n' "$t" ;;
esac
EOF
# parzival: `exec --as ai ROLE -- CMD...` renders a temporary GH_CONFIG_DIR and runs CMD in it.
cat > "$STUB/parzival" <<'EOF'
#!/bin/sh
printf 'parzival %s\n' "$*" >> "$LOG_PZ"
[ -n "${PZ_FAIL:-}" ] && { echo "parzival: synthetic failure" >&2; exit 1; }
while [ $# -gt 0 ] && [ "$1" != -- ]; do shift; done; shift
d="$TMPDIR/parzival-4242"; mkdir -p "$d"
GH_CONFIG_DIR="$d" exec "$@"
EOF
cat > "$STUB/uname" <<'EOF'
#!/bin/sh
echo "${FAKE_UNAME:-Darwin}"
EOF
chmod +x "$STUB"/*

GITS=()
for g in "$(command -v git)" /usr/bin/git /opt/homebrew/bin/git; do
    [[ -x "$g" ]] || continue
    dup=0; for h in "${GITS[@]:-}"; do [[ "$h" -ef "$g" ]] && dup=1; done
    (( dup )) || GITS+=("$g")
done

# A fresh scratch HOME: helper "stowed", wrapper copied (or a stub wrapper), parzival profiles.
# new_home [real|stub|none]
new_home() {
    H="$T/home.$RANDOM$RANDOM"; mkdir -p "$H/.config/git" "$H/private-tools" "$H/tmp" "$H/work"
    ln -s "$HELPER" "$H/.config/git/github-credential-helper"
    case "$1" in
        real) cp "$WRAPPER_SRC" "$H/private-tools/gh"; chmod +x "$H/private-tools/gh" ;;
        stub) cat > "$H/private-tools/gh" <<'EOF'
#!/bin/sh
printf 'wrapper %s|GH_TOKEN=%s\n' "$*" "${GH_TOKEN:+set}" >> "$LOG_WR"
cat >/dev/null
[ -n "${WR_FAIL:-}" ] && { printf 'username=x\npassword=SYNTHETIC-partial\n'; exit 1; }
printf 'username=x-access-token\npassword=%s\n' "$SYN_BROKERED"
EOF
              chmod +x "$H/private-tools/gh" ;;
        none) ;;
    esac
    local P="$H/.config/parzival"; mkdir -p "$P/profiles"
    for r in github-readonly github-kevin; do
        echo '{}' > "$P/profiles/$r.json"
        echo "SYNTHETIC-role-id-$r" > "$P/$r.role-id"
        echo "SYNTHETIC-secret-id-$r" > "$P/$r.secret-id"
    done
    LOG_GH="$H/gh.log" LOG_PZ="$H/pz.log" LOG_WR="$H/wr.log"
    : > "$LOG_GH"; : > "$LOG_PZ"; : > "$LOG_WR"
}

# fill GIT [VAR=VAL ...]: `git credential fill` for $FILL_HOST (default github.com); sets OUT, ERR, RC.
fill() {
    local git="$1"; shift
    OUT="$(cd "$H/work" && printf 'protocol=https\nhost=%s\n\n' "${FILL_HOST:-github.com}" | env -i \
        HOME="$H" PATH="$STUB:/usr/bin:/bin" TMPDIR="$H/tmp" \
        GIT_CONFIG_GLOBAL="$GITCONFIG" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 \
        LOG_GH="$LOG_GH" LOG_PZ="$LOG_PZ" LOG_WR="$LOG_WR" \
        SYN_BROKERED="$SYN_BROKERED" SYN_KEYRING="$SYN_KEYRING" \
        "$@" "$git" credential fill 2>"$H/err")"
    RC=$?; ERR="$(cat "$H/err")"
}
# op GIT OP [VAR=VAL ...]: `git credential approve|reject` for github.com.
op() {
    local git="$1" o="$2"; shift 2
    (cd "$H/work" && printf 'protocol=https\nhost=github.com\nusername=x\npassword=SYNTHETIC-store-0005\n\n' | env -i \
        HOME="$H" PATH="$STUB:/usr/bin:/bin" TMPDIR="$H/tmp" \
        GIT_CONFIG_GLOBAL="$GITCONFIG" GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 \
        LOG_GH="$LOG_GH" LOG_PZ="$LOG_PZ" LOG_WR="$LOG_WR" "$@" "$git" credential "$o" >/dev/null 2>&1)
}

has()   { grep -q -- "$2" <<<"$1"; }
empty() { [[ ! -s "$1" ]]; }
nopw()  { ! grep -q '^password=' <<<"$OUT"; }
pw()    { grep -qx "password=$1" <<<"$OUT"; }

# ---- static checks ------------------------------------------------------------------------
for f in "$GITCONFIG" "$HELPER"; do
    check "static: $(basename "$f") never names a human-only credential" \
        bash -c '! grep -q -E "github-kevin|parzival-human" "$1"' _ "$f"
done
check "static: no 'store' or 'osxkeychain' credential helper in .gitconfig" \
    bash -c '[[ -z "$(git config -f "$1" --get-regexp "^credential\..*helper$" | grep -E " (store|osxkeychain)" )" ]]' _ "$GITCONFIG"
for h in https://github.com https://gist.github.com; do
    check "static: $h clears inherited helpers first" \
        bash -c '[[ "$(git config -f "$1" --get-all "credential.$2.helper" | head -1)" == "" ]]' _ "$GITCONFIG" "$h"
done
check "static: helper is executable" test -x "$HELPER"

for G in "${GITS[@]}"; do
    gv="$("$G" --version | awk '{print $3}')"
    t() { printf '[git %s] %s' "$gv" "$1"; }

    # 1. Normal brokered agent authentication (full chain through the real wrapper).
    if [[ -f "$WRAPPER_SRC" ]]; then
        new_home real
        fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV" GITHUB_TOKEN="$SYN_ENV"
        check "$(t '1 agent: brokered PAT returned through the wrapper')" pw "$SYN_BROKERED"
        check "$(t '1 agent: parzival exec --as ai github-readonly')" grep -q -- 'exec --as ai github-readonly --' "$LOG_PZ"
        check "$(t '1 agent: gh ran inside the parzival config dir, GH_TOKEN dropped')" \
            grep -qx 'gh auth git-credential get|GH_TOKEN=|GH_CONFIG_DIR=.*/parzival-4242' "$LOG_GH"
        check "$(t '1 agent: the environment token was never used')" bash -c '! grep -q "$1" <<<"$2"' _ "$SYN_ENV" "$OUT"
        check "$(t '1 agent: no human-only profile used')" bash -c '! grep -q github-kevin "$1"' _ "$LOG_PZ"
    else
        skp "$(t "1 agent brokered chain: wrapper $WRAPPER_SRC not present")"
    fi
    new_home stub
    fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV"
    check "$(t '1 agent (stub wrapper): brokered answer returned')" pw "$SYN_BROKERED"
    check "$(t '1 agent (stub wrapper): GH_TOKEN not passed to the wrapper')" grep -qx 'wrapper auth git-credential get|GH_TOKEN=' "$LOG_WR"
    check "$(t '1 agent (stub wrapper): ordinary gh not run')" empty "$LOG_GH"

    # 2. Missing brokered wrapper.
    new_home none
    fill "$G" CLAUDECODE=1
    check "$(t '2 wrapper missing: git gets no credential')" nopw
    check "$(t '2 wrapper missing: git fails')" test "$RC" -ne 0
    check "$(t '2 wrapper missing: fail-closed message')" has "$ERR" 'missing or not executable'
    # 2b. helper itself not installed (dotfiles not re-stowed).
    rm "$H/.config/git/github-credential-helper"
    fill "$G" CLAUDECODE=1
    check "$(t '2 helper not installed: git gets no credential')" nopw
    check "$(t '2 helper not installed: ordinary gh not run')" empty "$LOG_GH"

    # 3. Brokered wrapper failure.
    if [[ -f "$WRAPPER_SRC" ]]; then
        new_home real
        fill "$G" CLAUDECODE=1 PZ_FAIL=1
        check "$(t '3 parzival fails: git gets no credential')" nopw
        check "$(t '3 parzival fails: git fails')" test "$RC" -ne 0
        check "$(t '3 parzival fails: ordinary gh not run outside the broker')" \
            bash -c '! grep -v "GH_CONFIG_DIR=.*/parzival-" "$1" | grep -q .' _ "$LOG_GH"
    else
        skp "$(t "3 parzival failure through the real wrapper: wrapper not present")"
    fi
    new_home stub
    fill "$G" CLAUDECODE=1 WR_FAIL=1
    check "$(t '3 wrapper fails after partial output: nothing reaches git')" nopw
    check "$(t '3 wrapper fails: fail-closed message')" has "$ERR" 'brokered wrapper failed'

    # 4. Ordinary gh on PATH, brokered wrapper unavailable (missing and not executable).
    new_home none
    fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV"
    check "$(t '4 wrapper missing, gh on PATH: no credential')" nopw
    check "$(t '4 wrapper missing, gh on PATH: gh never run')" empty "$LOG_GH"
    new_home stub; chmod -x "$H/private-tools/gh"
    fill "$G" CLAUDECODE=1
    check "$(t '4 wrapper not executable, gh on PATH: no credential')" nopw
    check "$(t '4 wrapper not executable, gh on PATH: gh never run')" empty "$LOG_GH"

    # 5. Environment and keyring credentials are never a fallback on the Mac.
    new_home stub
    fill "$G" GH_TOKEN="$SYN_ENV" GITHUB_TOKEN="$SYN_ENV"
    check "$(t '5 human with GH_TOKEN set: no credential')" nopw
    check "$(t '5 human with GH_TOKEN set: gh (keyring/env) never run')" empty "$LOG_GH"
    check "$(t '5 human: tells the user to use SSH')" has "$ERR" 'use SSH'
    new_home none
    fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV"
    check "$(t '5 agent, no wrapper, GH_TOKEN set: no credential')" nopw
    for o in approve reject; do
        new_home stub
        op "$G" "$o" CLAUDECODE=1
        check "$(t "5 $o (store/erase): nothing persisted, gh and wrapper not run")" \
            bash -c '[[ ! -s "$1" && ! -s "$2" && ! -e "$3/.git-credentials" ]]' _ "$LOG_GH" "$LOG_WR" "$H"
    done

    # 6. A human never receives an agent credential.
    if [[ -f "$WRAPPER_SRC" ]]; then new_home real; else new_home stub; fi
    fill "$G"
    check "$(t '6 human: no credential')" nopw
    check "$(t '6 human: parzival never run')" empty "$LOG_PZ"
    check "$(t '6 human: wrapper never run')" empty "$LOG_WR"
    check "$(t '6 human: brokered PAT absent')" bash -c '! grep -q "$1" <<<"$2"' _ "$SYN_BROKERED" "$OUT"

    # 7. Other environments (FLDW, core, mac-container): gh from PATH, as on main.
    new_home none; rm "$H/.config/git/github-credential-helper"
    fill "$G" FAKE_UNAME=Linux
    check "$(t '7 Linux human: gh from PATH answers, as before')" pw "$SYN_KEYRING"
    check "$(t '7 Linux: gh called as gh auth git-credential get')" grep -q '^gh auth git-credential get|' "$LOG_GH"
    new_home none
    fill "$G" FAKE_UNAME=Linux GH_TOKEN="$SYN_ENV"
    check "$(t '7 Linux GH_TOKEN (mac-container github-app-token) still honoured')" pw "$SYN_ENV"
    new_home stub
    fill "$G" FAKE_UNAME=Linux CLAUDECODE=1
    check "$(t '7 Linux agent: gh from PATH, not the Mac helper')" pw "$SYN_KEYRING"
    check "$(t '7 Linux agent: Mac helper path not taken')" empty "$LOG_WR"
    check "$(t '7 Linux: no helper message')" bash -c '! grep -q KSA-279 <<<"$1"' _ "$ERR"
    new_home none
    op "$G" approve FAKE_UNAME=Linux
    check "$(t '7 Linux store: passed to gh, as before')" grep -q '^gh auth git-credential store|' "$LOG_GH"
    # gist.github.com: the same helper, exercised dynamically through git.
    FILL_HOST=gist.github.com
    if [[ -f "$WRAPPER_SRC" ]]; then
        new_home real
        fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV"
        check "$(t 'gist agent: brokered PAT returned through the wrapper')" pw "$SYN_BROKERED"
        check "$(t 'gist agent: parzival exec --as ai github-readonly')" grep -q -- 'exec --as ai github-readonly --' "$LOG_PZ"
    else
        skp "$(t "gist agent brokered chain: wrapper $WRAPPER_SRC not present")"
    fi
    new_home none
    fill "$G" CLAUDECODE=1 GH_TOKEN="$SYN_ENV"
    check "$(t 'gist agent, wrapper missing: no credential, gh never run')" bash -c '! grep -q "^password=" <<<"$1" && [[ ! -s "$2" ]]' _ "$OUT" "$LOG_GH"
    new_home stub
    fill "$G" GH_TOKEN="$SYN_ENV"
    check "$(t 'gist human: no credential, gh and wrapper never run')" bash -c '! grep -q "^password=" <<<"$1" && [[ ! -s "$2" && ! -s "$3" ]]' _ "$OUT" "$LOG_GH" "$LOG_WR"
    new_home none
    fill "$G" FAKE_UNAME=Linux
    check "$(t 'gist Linux: gh from PATH answers, as before')" pw "$SYN_KEYRING"
    unset FILL_HOST
done

printf '\n%d passed, %d failed, %d skipped (gits: %s)\n' "$pass" "$fail" "$skip" "${GITS[*]}"
(( fail == 0 ))
