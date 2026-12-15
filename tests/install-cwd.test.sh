#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016
# (ok/bad always return 0, so A && ok || bad is a safe if/else; the stub
# bodies are single-quoted on purpose so they expand when the stub runs.)
# KTA-122: install.sh must work from any working directory.
#
# Runs install.sh with a scratch HOME and stub `git`, `stow` and `sudo` first on
# PATH, so no real host state is touched: nothing is stowed, pulled or cloned.
# The git stub behaves like real git about the working directory: a repository
# command without `-C` fails with "not a git repository" unless the caller's
# directory is inside a git work tree.
#
#   bash tests/install-cwd.test.sh                 # tests this checkout's install.sh
#   INSTALL_SH=/path/to/install.sh bash tests/install-cwd.test.sh
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_SH="${INSTALL_SH:-$here/../install.sh}"
INSTALL_SH="$(cd "$(dirname "$INSTALL_SH")" && pwd)/$(basename "$INSTALL_SH")"
REPO="$(dirname "$INSTALL_SH")"

W="$(mktemp -d "${TMPDIR:-/tmp}/kta122.XXXXXX")"
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin" "$W/elsewhere"

cat > "$W/bin/git" <<'EOF'
#!/usr/bin/env bash
echo "git $*" >> "$STUB_LOG"
if [[ $1 == clone ]]; then mkdir -p "${*: -1}/.git"; exit 0; fi
if [[ $1 != -C ]]; then
  d="$PWD"
  while [[ $d != / && ! -e $d/.git ]]; do d="$(dirname "$d")"; done
  [[ -e $d/.git ]] || { echo "fatal: not a git repository (or any of the parent directories): .git" >&2; exit 128; }
fi
case " $* " in
  *" status "*)
    [[ ${FAKE_STATUS_FAIL:-} == 1 ]] && { echo "fatal: simulated status failure" >&2; exit 128; }
    [[ ${FAKE_DIRTY:-} == 1 ]] && echo "?? stray-file"
    exit 0 ;;
  *" pull"*) echo "Already up to date."; exit 0 ;;
esac
exit 0
EOF
printf '#!/bin/sh\necho "stow $*" >> "$STUB_LOG"\n' > "$W/bin/stow"
printf '#!/bin/sh\necho "sudo $*" >> "$STUB_LOG"\nexit 1\n' > "$W/bin/sudo"
chmod +x "$W/bin/git" "$W/bin/stow" "$W/bin/sudo"

pass=0 fail=0
ok()  { echo "ok   $1"; pass=$((pass + 1)); }
bad() { echo "FAIL $1"; fail=$((fail + 1)); }

# run NAME CWD [VAR=VALUE...]: runs install.sh from CWD with a fresh HOME and log.
run() {
  local name="$1" cwd="$2"; shift 2
  rm -rf "${W:?}/home" "${W:?}/log"; mkdir -p "$W/home"; : > "$W/log"
  (cd "$cwd" && env -i PATH="$W/bin:/usr/bin:/bin:/usr/sbin:/sbin" HOME="$W/home" STUB_LOG="$W/log" "$@" \
      bash "$INSTALL_SH" > "$W/out" 2>&1)
  rc=$?
  log="$(cat "$W/log")"
  out="$(cat "$W/out")"
  : "$name"
}

for cwd in / "$W/elsewhere"; do
  label="from ${cwd/#$W/<scratch>}"
  run clean "$cwd"
  [[ $rc == 0 ]] && ok "$label: exits 0" || bad "$label: exit $rc: $(tail -2 <<<"$out")"
  grep -qF "git -C $REPO status --porcelain" <<<"$log" && ok "$label: status checks the dotfiles repo" \
                                                      || bad "$label: status did not use -C $REPO"
  grep -qF "git -C $REPO pull" <<<"$log" && ok "$label: pulls the dotfiles repo" \
                                         || bad "$label: pull did not use -C $REPO"
  grep -qF "stow -d $REPO -t $W/home --restow git" <<<"$log" && ok "$label: stows the git package from the repo" \
                                                             || bad "$label: git package not stowed from $REPO"
  grep -q 'not a git repository' <<<"$out" && bad "$label: 'not a git repository' printed" \
                                           || ok "$label: no 'not a git repository'"
done

run dirty / FAKE_DIRTY=1
[[ $rc != 0 ]] && grep -q 'Working tree is dirty' <<<"$out" && ok "dirty repo: stops with the dirty message" \
                                                           || bad "dirty repo: rc=$rc, did not stop as dirty"
grep -q ' pull' <<<"$log" && bad "dirty repo: pulled anyway" || ok "dirty repo: no pull"
grep -q '^stow' <<<"$log" && bad "dirty repo: stowed anyway" || ok "dirty repo: nothing stowed"

run status-fails / FAKE_STATUS_FAIL=1
[[ $rc != 0 ]] && ok "failing git status: stops (rc=$rc)" || bad "failing git status: treated as clean (rc=0)"
grep -q ' pull' <<<"$log" && bad "failing git status: pulled anyway" || ok "failing git status: no pull"
grep -q '^stow' <<<"$log" && bad "failing git status: stowed anyway" || ok "failing git status: nothing stowed"

# Static: every repository git command names the repo with -C (clone excepted).
if grep -nE '^[^#]*\bgit +(status|pull|fetch|checkout|diff|log|rev-parse)( |$)' "$INSTALL_SH" \
     | grep -v -e 'git -C' -e 'echo ' >/dev/null; then
  bad "static: a repository git command runs without -C"
else
  ok "static: every repository git command uses -C"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
(( fail == 0 ))
