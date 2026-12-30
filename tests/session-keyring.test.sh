#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016
# (the skip guard is a plain A && B || exit; single-quoted strings are shell or stub code that
# expands where it runs, not here.)
# session-keyring.test.sh -- tests for bash/.bash.d/13_session_keyring (Linux only), run in both
# zsh and bash. Each case starts real shells; nothing outside them is changed. Every key a case
# creates lives in a throwaway session keyring and holds a fake value.
#   bash tests/session-keyring.test.sh
# The suite runs in its own throwaway session keyring, so the caller's keyring is never touched.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="${HOOK:-$here/../bash/.bash.d/13_session_keyring}"
[[ $(uname -s) == Linux ]] || { echo "SKIP: Linux only"; exit 0; }
command -v zsh >/dev/null && command -v keyctl >/dev/null || { echo "SKIP: needs zsh and keyctl"; exit 0; }
keyctl id @s >/dev/null 2>&1 || { echo "SKIP: no kernel keyring support here"; exit 0; }
# Run in a throwaway session keyring of its own, with no inherited TERM_SESSION_KEYRING (KHC-244).
# Started from a terminal pane, the suite would otherwise run in that pane's private keyring, and a
# broken hook under test could add keys to it or invalidate the keys it holds. keyctl's "Joined
# session keyring" notice goes to /dev/null; the suite's own stderr is kept on fd 3.
if [[ -z ${SESSION_KEYRING_TEST_ISOLATED-} ]]; then
  exec 3>&2
  exec env -u TERM_SESSION_KEYRING SESSION_KEYRING_TEST_ISOLATED=1 \
    keyctl session - bash -c 'exec 2>&3 3>&-; exec bash "$0" "$@"' "${BASH_SOURCE[0]}" "$@" 2>/dev/null
fi
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0
check() { if [[ "$2" == "$3" ]]; then pass=$((pass + 1)); echo "ok   $1"; else fail=$((fail + 1)); echo "FAIL $1 (want '$2', got '$3')"; fi; }
parent=$(keyctl id @s)

for sh in zsh bash; do
  case $sh in
    zsh)  inter=(zsh -f -i -c);                 noninter=(zsh -f -c) ;;
    bash) inter=(bash --norc --noprofile -i -c); noninter=(bash --norc --noprofile -c) ;;
  esac
  ishell="${inter[*]}"
  si() { "${inter[@]}" "source '$HOOK'; $1" 2>"$tmp/stderr"; }   # an interactive shell with only the hook

  out=$(si 'echo "$TERM_SESSION_KEYRING $(keyctl id @s) $(keyctl rdescribe @s)"')
  read -r var ring desc <<<"$out"
  check "$sh interactive: TERM_SESSION_KEYRING is set" yes "$([[ $var =~ ^[0-9]+$ ]] && echo yes || echo no)"
  check "$sh interactive: it is the shell's own keyring" "$var" "$ring"
  check "$sh interactive: a new keyring, not the parent's" yes "$([[ $ring != "$parent" ]] && echo yes || echo no)"
  check "$sh interactive: keyring is possessor-only" "3f000000" "$(cut -d';' -f4 <<<"$desc")"
  check "$sh interactive: nothing from the hook on stderr" "" "$(grep 'session keyring' "$tmp/stderr")"

  a=$(si 'keyctl id @s'); b=$(si 'keyctl id @s')
  check "$sh: two shells (sibling terminals) get different keyrings" yes "$([[ $a != "$b" ]] && echo yes || echo no)"

  # Inheritance, both ways (KHC-244). The caller may be a terminal pane that already exports its own
  # valid TERM_SESSION_KEYRING, so each case sets the variable itself rather than inheriting it.
  out=$(TERM_SESSION_KEYRING=$parent si 'echo "$TERM_SESSION_KEYRING $(keyctl id @s)"')
  read -r var ring <<<"$out"
  check "$sh interactive: an inherited valid TERM_SESSION_KEYRING is replaced by its own" yes \
    "$([[ $var =~ ^[0-9]+$ && $var == "$ring" && $var != "$parent" ]] && echo yes || echo no)"

  check "$sh non-interactive: hook does nothing" "unset $parent" \
    "$(env -u TERM_SESSION_KEYRING "${noninter[@]}" "source '$HOOK'; echo \"\${TERM_SESSION_KEYRING-unset} \$(keyctl id @s)\"")"
  check "$sh non-interactive: an inherited TERM_SESSION_KEYRING is left as it is" "$parent $parent" \
    "$(TERM_SESSION_KEYRING=$parent "${noninter[@]}" "source '$HOOK'; echo \"\${TERM_SESSION_KEYRING-unset} \$(keyctl id @s)\"")"

  # A fresh shell in a real pty, as a new tmux pane or a refreshed one (`exec zsh`) starts.
  out=$(script -qec "$ishell \"source '$HOOK'; echo PTY \\\$TERM_SESSION_KEYRING \\\$(keyctl id @s)\"" /dev/null 2>/dev/null | tr -d '\r' | grep '^PTY')
  read -r _ pv pr <<<"$out"
  check "$sh in a pty: private keyring set up" yes "$([[ $pv =~ ^[0-9]+$ && $pv == "$pr" && $pv != "$parent" ]] && echo yes || echo no)"

  # A possessor-only key in shell A: A and its children read it. A sibling shell, started outside A
  # while A is still running, cannot read or describe it, even given its serial number.
  rm -f "$tmp/serial" "$tmp/self" "$tmp/child"
  si "k=\$(printf fake | keyctl padd user t:sib @s); keyctl setperm \$k 0x3f000000
      keyctl pipe \$k >'$tmp/self'; bash -c \"keyctl pipe \$k\" >'$tmp/child'
      echo \$k >'$tmp/serial'; sleep 4" &
  apid=$!
  for _ in $(seq 40); do [[ -s $tmp/serial ]] && break; sleep 0.1; done
  k=$(cat "$tmp/serial")
  si "keyctl pipe $k" >/dev/null; sib_rc=$?
  si "keyctl rdescribe $k" >/dev/null; sib_desc_rc=$?
  bash -c "keyctl pipe $k" >/dev/null 2>&1; uid_rc=$?
  wait "$apid"
  check "$sh: the shell reads its own key" fake "$(cat "$tmp/self")"
  check "$sh: a descendant inherits it and can read it" fake "$(cat "$tmp/child")"
  check "$sh: a sibling shell cannot read it by serial" 1 "$sib_rc"
  check "$sh: a sibling shell cannot even describe it" 1 "$sib_desc_rc"
  check "$sh: another process of the same UID cannot read it by serial" 1 "$uid_rc"

  # Exit: every key is invalidated, even for a background process still holding the keyring.
  for how in "exit 0" "kill -HUP \$\$; sleep 5"; do
    rm -f "$tmp/bg"
    if [[ $how == exit* ]]; then
      si "k=\$(printf fake | keyctl padd user t:x @s); keyctl setperm \$k 0x3f000000; (sleep 1; keyctl pipe \$k >'$tmp/bg' 2>/dev/null; echo rc=\$? >>'$tmp/bg') & disown; $how" >/dev/null
    else
      script -qec "$ishell \"source '$HOOK'; k=\\\$(printf fake | keyctl padd user t:x @s); keyctl setperm \\\$k 0x3f000000; (sleep 1; keyctl pipe \\\$k >'$tmp/bg' 2>/dev/null; echo rc=\\\$? >>'$tmp/bg') & disown; $how\"" /dev/null >/dev/null 2>&1
    fi
    sleep 2
    check "$sh: on '${how%%;*}' the surviving child can no longer read the key" "rc=1" "$(cat "$tmp/bg" 2>/dev/null)"
  done

  # Fail-safe: a keyctl whose new_session fails, or does not change the shell's keyring.
  mkdir -p "$tmp/stub1" "$tmp/stub2"; real=$(command -v keyctl)
  printf '#!/bin/sh\n[ "$1" = new_session ] && exit 1\nexec %s "$@"\n' "$real" >"$tmp/stub1/keyctl"
  printf '#!/bin/sh\n[ "$1" = new_session ] && exit 0\nexec %s "$@"\n' "$real" >"$tmp/stub2/keyctl"
  chmod +x "$tmp/stub1/keyctl" "$tmp/stub2/keyctl"
  for n in 1 2; do
    out=$(TERM_SESSION_KEYRING=999 PATH="$tmp/stub$n:$PATH" "${inter[@]}" "source '$HOOK'; echo \"\${TERM_SESSION_KEYRING-unset} \$(keyctl id @s)\"; echo still-running" 2>"$tmp/stderr")
    check "$sh stub $n: TERM_SESSION_KEYRING unset (stale value removed), keyring unchanged" "unset $parent still-running" "$(tr '\n' ' ' <<<"$out" | sed 's/ $//')"
    check "$sh stub $n: one line on stderr" 1 "$(grep -c 'session keyring:' "$tmp/stderr")"
  done
done

# The setup function, called from a non-interactive bash script (the human GitHub script preamble):
# it moves that script's own bash to a private keyring.
out=$(bash --norc -c "source '$HOOK'; _term_session_keyring_setup && echo \"\$TERM_SESSION_KEYRING \$(keyctl id @s) \$(keyctl rdescribe @s)\"")
read -r var ring desc <<<"$out"
check "script: setup function gives the script its own private keyring" yes \
  "$([[ $var =~ ^[0-9]+$ && $var == "$ring" && $ring != "$parent" && $desc == *";3f000000;"* ]] && echo yes || echo no)"
echo "$pass passed, $fail failed"; [[ $fail -eq 0 ]]
