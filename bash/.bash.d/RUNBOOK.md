---
title: ~/.bash.d Runbook
tags: [runbook, operations]
vault_link: runbooks/home-kinscoe-.dotfiles-bash-.bash.d.md
source_path: /home/kinscoe/.dotfiles/bash/.bash.d/RUNBOOK.md
---

> 📓 Indexed in the PKM knowledge vault at `runbooks/home-kinscoe-.dotfiles-bash-.bash.d.md` (symlink → this file).

# ~/.bash.d Runbook

## AI sync workflow (dotfiles)

When any file in `~/.bash.d/` is created, edited, or deleted, it must be synced into `~/.dotfiles/bash/.bash.d/` so the change is tracked in git.

After making changes in `~/.bash.d/`:

1. Run `~/.dotfiles/copy.sh` (it will prompt for `yes` confirmation, or pass `-y`) to sync the live files into the repo.
2. `cd ~/.dotfiles && git status && git diff` to review what changed.
3. Ask the user to confirm before committing. Only after explicit confirmation:
   - `git commit` with a message describing the change.
   - `git push origin` to publish.

Do not commit or push without an explicit user confirmation.

See `~/.dotfiles/CLAUDE.md` for the full dotfiles repo layout.

## Directory-jump aliases (`20_bashrc_aliases`)

Loaded on every host, in bash and zsh alike.

| Alias | Command | Purpose |
| ------- | --------- | --------- |
| `proj` | `cd ~/Projects` | Jump to the Projects tree |
| `private` | `cd ~/Projects/private` | Jump to private projects |
| `public` | `cd ~/Projects/public` | Jump to public projects |
| `j` | `cd ~/Journal` | Jump to the Journal directory |
| `ai` | `cd $HOME/ai` | Jump to the AI directives tree |
| `dl` | `cd ~/Downloads` | Jump to Downloads |
| `dotfiles` | `cd ~/.dotfiles` | Jump to this repo |

`j` changes directory into `~/Journal`. It is unrelated to the Fedora-only `journal` alias
below, which launches Obsidian.

### `pcm` — jump to the PCM vault and label the tab

`pcm` is a **shell function**, not a plain alias, because it does two things: `cd ~/PCM`, then
`set-ghostty-tab-name PCM` (`~/tools/set-ghostty-tab-name`, must be on `PATH`) to label the
Ghostty/tmux tab. A standalone executable — even one placed in `~/private-tools` or `~/tools` —
cannot do the `cd` half: a spawned process can never change its parent shell's working
directory, only a function running in the shell itself can. That is also why this lives here
alongside `lastdl` and `reload` rather than as a script elsewhere.

---

## Aliases for `lane-sync` (`20_bashrc_aliases`)

`ai-lane`, `ai-lanes`, `ai-lane-sync`, `ai-lanes-sync`, `ai-sync` and `lanes-sync` are all plain
aliases for `lane-sync`, the AI Lanes dispatcher at `~/private-tools/lane-sync` (documented in
`~/private-tools/RUNBOOK.md`). They exist because the command's real name is easy to misremember —
the "s" lands on the wrong half of "ai-lanes", and "sync" drops out altogether — so every
plausible spelling reaches the same script rather than a `command not found`.

Add another the same way if a spelling turns up that is not covered. Nothing depends on the list
being short, and a missing name costs a failed command at exactly the moment the tool was wanted.

They are defined in `20_bashrc_aliases` rather than a platform-specific fragment, so they load on
every host in both bash and zsh. Nothing new goes on `PATH`: `~/private-tools` is already added by
`02_core_path_env`.

---

## Fedora-only aliases (`22_bashrc_fedora_aliases`)

| Alias | Command | Purpose |
| ------- | --------- | --------- |
| `journal` | `~/AppImages/Obsidian.AppImage …` | Open Obsidian Personal Journal vault |
| `dlogin` | `docker login git.kevininscoe.com …` | Log in to self-hosted Gitea container registry |
| `km` | `cd $HOME/KnowledgeVault`, or `cd $HOME/WorkKnowledgeVault` when that first path is absent | Jump to the knowledge vault — the FLDW has `KnowledgeVault`, the mac-container / realm-test container has `WorkKnowledgeVault` |
| `pkm` | `cd $HOME/KnowledgeVault/PKM && set-ghostty-tab-name PKM` | Jump to the Obsidian PKM vault and label the tab |
| `work` | `ssh acst@127.0.0.1` | SSH into the acst account on this machine |
| `pi` | `setsid soffice --calc …/prescription-inventory.fods` | Open the prescription pickup log in LibreOffice Calc — **FLDW only** |

`km` carries a gate of its own. `21_bashrc_mac_aliases` points it at `~/WorkKnowledgeVault`, but
that file is macOS-gated, so inside the mac-container / realm-test container (Fedora, with `~`
symlinked into the Mac's home) `km` fell through to this file and failed with
`cd: no such file or directory: /home/kevini/KnowledgeVault`. It now picks whichever vault
directory exists, gated on the directory rather than the hostname — the same approach
`01_bashrc_fedora_env` uses for `/home/containers`. `pkm` is left pointing at
`~/KnowledgeVault/PKM`: that vault has no counterpart in the container.

`pi` carries a second gate the others do not. The file is Fedora-gated, but `john` runs Fedora
too and has no clone of `~/sheets/spreadsheet-files`, so `pi` is additionally wrapped in
`[[ "$(hostname)" == "kevin" ]]` and is defined on the FLDW alone. `setsid` detaches Calc from
the terminal, and the surrounding subshell keeps job-control output off the prompt.

`pkm` is a **shell function**, not a plain alias, for the same reason as `pcm` (see above): a
spawned process can never change its parent shell's working directory, only a function running
in the shell itself can. It mirrors `pcm` exactly — `cd`, then `set-ghostty-tab-name PKM`.

---

## Reloading shell config (`reload`)

The `reload` function is defined in `~/.bash.d/20_bashrc_aliases`. Run it after editing any file in `~/.bash.d/` to load those changes into your current shell without opening a new terminal.

```bash
reload
```

### How it works

`reload` sources `~/.bash_profile`, which in turn sources `~/.bashrc`. The sourcing loop in `~/.bashrc` then re-reads every file in `~/.bash.d/`:

```text
~/.bash_profile  →  ~/.bashrc  →  for file in ~/.bash.d/*
```

### File filtering rules (in `~/.bashrc`)

| Pattern | Behaviour |
| --------- | ----------- |
| `*_zsh_*` | Always skipped (zsh-only files) |
| `*.md` | Always skipped (documentation files) |
| `*mac*` | Only sourced when `$IS_MACOS == true` |
| everything else | Always sourced |

## Standard OS directories forced to the end of PATH (`02_core_path_env`)

`~/.bash.d/02_core_path_env` runs on every platform (no `mac`/`fedora`/`debian` marker in its
filename, so the filter table above always sources it) and does two things:

1. Prepends `$HOME/private-tools` — a tooling directory, same as the ones `00_bashrc_env` adds.
2. Forces `/usr/local/sbin`, `/usr/local/bin`, `/usr/sbin`, `/usr/bin`, `/sbin`, `/bin` to the
   **true end** of `$PATH`, regardless of where the inherited login environment placed them.

### Why "add if missing" wasn't enough

The obvious approach — `_pathadd` with an append (`PATH="$PATH:$dir"`), skipped when `$dir` is
already present — is what this file used before KHC-46, and it was a near-total no-op on every
host: the login environment (a display manager, `/etc/profile`, `/etc/environment`) already puts
the standard OS bin/sbin directories on `$PATH` before any dotfile ever runs, so `_pathadd`'s
"already present" guard triggered immediately and left those directories sitting wherever the
inherited environment happened to put them — sometimes ahead of a custom tooling directory added
later in this same file (`private-tools`) or a directory this repo installs a shim into (`~/tools`,
for the `rg`/`ugrep` shims). Forcing tool directories ahead of the standard OS ones only
worked by accident, whichever way the inherited `$PATH` happened to be ordered.

### The fix — strip and re-append

`_pathtoend` strips its argument from `$PATH` wherever it currently sits (`${wrapped//:$dir:/:}`,
a global substitution supported by both bash and zsh — no word-splitting or shell-specific
tricks needed) and re-appends it once, at whatever is currently the end of `$PATH`. Called last,
after every tooling directory this file and the ones before it have already added, this
guarantees the six standard directories land after all of them — deterministically, not by
however the login environment happened to order things.

This is why a shim placed in `~/tools` (e.g. the `ugrep`/`rg` -> `human-only-search-guard`
pair) always wins over the real `/usr/bin/rg`: by
the time `02_core_path_env` finishes, `/usr/bin` is guaranteed to come after `~/tools` on `$PATH`,
on Fedora, the Raspberry Pi (Debian/core), and macOS alike.

`02_fedora_path_env`'s own append of `/var/lib/snapd/bin` runs after this file (alphabetically
`core` < `debian` < `fedora`), so it lands after the forced-to-end standard directories too — a
vendor package directory, not custom tooling, so trailing even the standard OS dirs is the right
place for it.

## mise activation (`03_mise`)

The file `~/.bash.d/03_mise` activates [mise](https://mise.jdx.dev/) in the current shell session. It runs after the `02_*` PATH fragments so that `mise` is already on `$PATH`, and `mise activate` prepends its shims directory to `$PATH` so mise-managed tool versions take precedence.

### What it does

Calls `mise activate bash` or `mise activate zsh` depending on the current shell. This makes mise shims the first thing searched on `$PATH`, ensuring repos with a `mise.toml` or `.tool-versions` file get the right tool versions automatically when you `cd` into them.

### Platform coverage

Sourced on all three platforms (Fedora, macOS, Raspberry Pi) in both bash and zsh — the filename has no platform marker. On macOS, `brew install mise` places the binary at `/opt/homebrew/bin/mise`; on Linux, it lands at `~/.local/bin/mise` via the curl installer. The fragment guards with `command -v mise` so hosts without mise installed silently no-op.

### Installation reminder

After cloning dotfiles on a new host, install mise separately — it is not bundled here:

```bash
# Linux (Fedora, Raspberry Pi)
curl https://mise.run | sh

# macOS
brew install mise
```

### mise is the only version manager — do not add another

`~/ai/directives/when-building-or-scaffolding-code-in-a-git-repo.md` names mise the single
tool version manager and forbids `pyenv`, `rbenv`, `nvm`, `fnm`, `tfenv`, `tofuenv`, and
`goenv`. Any fragment that activates one of those will load *after* `03_mise` — the numeric
prefixes are the load order — and its own `PATH` prepend then wins, silently overriding every
mise-managed version.

**Removed 2026-08-02: `23_bashrc_fedora_fnm`.** It ran `fnm env --use-on-cd`, putting
`/run/user/$UID/fnm_multishells/…/bin` ahead of the mise shims. `mise doctor` had been
reporting it as *"mise tool paths are not first in PATH"*. Node is now pinned globally in
`~/.config/mise/config.toml` (`node = "24.15.0"`, the same version fnm had as its default), so
`node` and `npm` resolve identically — from `~/.local/share/mise/installs/node/…` instead.

fnm is now gone entirely — the binary (`~/.local/bin/fnm`), its Node versions
(`~/.local/share/fnm`, 538 MB across v18.18.2 / v20.20.2 / v24.15.0), and the tmpfs
multishell directories under `/run/user/$UID/fnm_multishells/` were all removed the same day.
mise already had all three versions, so nothing was lost. `cheat fnm` now redirects to the
mise equivalents rather than explaining how to install fnm.

If you need a Node version mise does not have, `mise use -g node@<version>` — never reinstate
a shell fragment for a second version manager.

## cd override (`10_cd`)

The file `~/.bash.d/10_cd` defines a `cd()` shell function that wraps `builtin cd`.

### What the `cd` override does

Every time you `cd` into a directory that is inside a git repo, it prints a single-line summary showing the current branch and your sync status relative to the remote:

```text
git: main  |  PULL NEEDED — 1 commit(s) behind
```

Possible sync states:

- `up to date` — local matches remote tracking refs
- `PULL NEEDED — N commit(s) behind` — remote has commits you don't have locally
- `PUSH NEEDED — N commit(s) ahead` — you have commits not yet pushed
- `DIVERGED — N ahead, N behind (needs rebase or merge)` — both sides have diverged
- `(no upstream tracked)` — branch has no remote upstream configured

It also prints `.readme.txt` if one exists in the directory.

### How sync detection works

Ahead/behind counts are read from git's locally cached remote-tracking refs (e.g. `origin/main` in `.git/refs/remotes/`). This requires no network call and is instant.

To keep those refs fresh, a background `git fetch --all --no-write-fetch-head` is triggered automatically whenever the refs are older than 2 minutes. The fetch is fire-and-forget (`disown`ed) and does not block the prompt.

**Why `--no-write-fetch-head`, and why staleness is measured from a sentinel.** `git pull` is internally `git fetch` followed by `git merge FETCH_HEAD`. A backgrounded fetch that writes `FETCH_HEAD` at the same moment corrupts it mid-pull — the merge then aborts with `fatal: Cannot fast-forward to multiple branches` or `fatal: not something we can merge in .git/FETCH_HEAD`. This is not hypothetical: `cd <repo> && git pull --ff-only` failed **60/60** times in testing whenever the repo's refs were stale enough to trigger the auto-fetch. Dropping `--all` does **not** help — a plain backgrounded `git fetch` fails at the same rate. Only suppressing the `FETCH_HEAD` write fixes it (0/60 failures after).

Because nothing writes `FETCH_HEAD` in the background any more, its mtime is no longer a usable clock. Staleness is measured instead from a sentinel file, `<git-dir>/.cd-last-fetch`, touched **only after a successful fetch** — so an offline or failed refresh keeps reporting stale refs and the next `cd` retries rather than pretending they are fresh. On first use in a repo that predates the sentinel, the function falls back to `FETCH_HEAD`'s mtime so the repo is not misreported as "never fetched".

The git directory is resolved with `git rev-parse --git-common-dir`, not by assuming `<repo-root>/.git`: `.git` is a *file* in submodules and linked worktrees, and can live elsewhere entirely with a separate git directory. Using the *common* dir means every linked worktree shares one sentinel, matching the remote-tracking refs they already share.

On git older than 2.29 (no `--no-write-fetch-head`), the background fetch is **skipped entirely** rather than run unsafely. The banner still reports ahead/behind from cached refs; run `check-remote` to refresh on demand.

## Returning an idle shell to rest (`zero`, `12_zsh_zero`)

`zero` is a zsh function for the moment an AI session in a Ghostty/tmux tab has exited and the
tab is back at a zsh prompt. One command puts that shell back to its resting state:

```zsh
zero
```

In order, it:

1. `cd`s with `builtin cd`, stopping there if that fails: to `~/WorkKnowledgeVault` on the Mac
   (`$OSTYPE` is `darwin*`) and in mac-container (`$HOST` is `mac-container`), and to `$HOME`
   on every other host. mac-container reads this same file through its `~/.bash.d` symlink
   into the Mac's dotfiles, which is why it is matched by hostname.
2. Runs `set-ghostty-tab-name --reset` (from `~/tools`), which hands the tab label back to tmux,
   so an idle tab reads `zsh` again. Skipped when the helper is not on `$PATH`; a failure is
   ignored, so a missing or broken helper never stops the clearing.
3. Clears the screen with `clear`.
4. Inside tmux only, clears **this pane's** scrollback: `tmux clear-history -t "$TMUX_PANE"`.

It keeps the shell itself running. Shell command history, other panes, other tmux sessions,
and background jobs are left alone. Outside tmux it does steps 1–3; there is no tmux history
to clear.

### Why it is a function, and why zsh-only

A script runs in a child process, and a child cannot change its parent shell's working
directory, so the `cd` would be lost. The function is defined in `12_zsh_zero`; the `_zsh_` in
the filename is what makes `~/.bashrc` skip it (see the filter table above). It uses
`emulate -L zsh`, so the caller's shell options do not change how it runs.

### Why the screen is cleared before the scrollback

tmux's `scroll-on-clear` option (on by default since tmux 3.3) moves the screen's contents into
the pane's history when the screen is cleared. Clearing the history first would leave the old
screen sitting in the scrollback afterwards.

### It replaced the `reset` shim

Until KTA-51, `~/tools/reset` was a `$PATH` shim that reset the tab label and then `exec`ed the
real `reset`. That is gone. `reset` is the system terminal-repair command (`/usr/bin/reset`)
again, and `zero` is the command for returning to idle.

### Troubleshooting

| Symptom | Check |
| --- | --- |
| `zero: command not found` | The shell started before `12_zsh_zero` existed. Open a new shell, or `source ~/.bash.d/12_zsh_zero`. `whence -v zero` should say `zero is a shell function`. |
| Tab label did not change | `command -v set-ghostty-tab-name` — it lives in `~/tools`. Outside tmux it sets the terminal title instead. A tab Kevin renamed by hand keeps following tmux once `--reset` hands it back. |
| Old output still in the scrollback | `echo $TMUX_PANE` must be set, and `tmux show -gv scroll-on-clear` shows the option that pushes the cleared screen into history. |
| `reset` still relabels the tab | `whence -va reset` — a stale `~/tools/reset` means `~/tools` has not been pulled since KTA-51. |

## Private session keyring per shell (`13_session_keyring`)

On Linux, every interactive zsh or bash moves itself to a new, anonymous kernel session keyring with
possessor-only permissions (`3f000000`). Without it, every process of a desktop login and every
pane of a tmux server share one session keyring, so a key a tool caches "for this terminal" is
visible to all of them. With it, a key in `@s` can be used by this shell and the processes it
starts, and by nothing else running as the same user: another tab, another tmux pane or another
background program cannot read it, or even describe it, by its serial number.

On success the hook exports `TERM_SESSION_KEYRING`, the keyring's serial. A tool that caches
anything in `@s` should first check that `keyctl id @s` equals it, and not cache otherwise.

### Check

```text
keyctl show @s                  # a "_ses" keyring of its own in each shell
keyctl rdescribe @s             # ...;3f000000;_ses
echo $TERM_SESSION_KEYRING      # the same serial as keyctl id @s
bash ~/.dotfiles/tests/session-keyring.test.sh
```

### Shells, and shells that predate the hook

The file is `13_session_keyring`, with neither `_zsh_` nor `_bash_` in its name, so `~/.zshrc` and
`~/.bashrc` both source it (KTA-125; until 2026-12-18 it was `13_zsh_session_keyring`, zsh only).
zsh invalidates the keys from a `zshexit` hook and bash from an `EXIT` trap.

It acts only when an interactive shell **starts**. A shell that was already running when the hook
was installed or changed has no private keyring, and tools that cache per terminal (such as
`run-as-kevin.sh`, which then asks 1Password on every call) say so. Fix such a shell once:

```text
exec zsh          # in that pane; or open a new tmux window
```

Ghostty runs `tmux new-session -A -s main`, which reattaches to the existing session, so opening a
Ghostty tab or window does **not** start a new shell; the old panes stay as they were. Refresh only
panes used for your own work. Panes running an AI agent are left alone: an agent should not hold a
human keyring, and `exec` would end its session.

`_term_session_keyring_setup`, the function the hook calls, is also used by
`~/private-tools/lib/human-github-preamble.sh` to give a script its own keyring when the shell it
was started from has none. `keyctl new_session` changes the session keyring of the process that
**runs** it (its parent), once that process returns to user space, and prints the new serial on
stdout; it must therefore run as a direct child of the shell or script being moved.

### Failure is safe

If `keyctl new_session` fails, or the shell's keyring does not change, or the permissions cannot
be set, the hook prints one `session keyring: ...` line and leaves `TERM_SESSION_KEYRING` unset (a
stale inherited value is removed first). Where keyrings are not available at all, for example in
a container whose seccomp profile blocks `keyctl`, it does nothing and prints nothing. On macOS,
or without `keyctl` (package `keyutils`), it does nothing.

### What it does not do

- **Processes started from the shell inherit the keyring.** Anything launched in that shell,
  including long-running or background programs, can use keys cached there.
- **Exit clean-up is best effort.** On a normal exit or a hang-up (closing the terminal), a
  `zshexit` hook (zsh) or an `EXIT` trap (bash) invalidates every key in the keyring, also for background processes still holding
  it. A shell killed with `SIGKILL` skips that, and its surviving children keep the keys. Tools
  should still set their own key timeouts.
- **It does not stop root**, nor a program that edits this file to change what the next shell does.

## gitme — quick git repo navigation

[`gitme`](https://github.com/davorg/gitme) is a shell function that lets you jump to any local git repo by name or remote URL.

### Installation (one-time per host)

```bash
git clone git@github.com:kevinpinscoe/gitme.git ~/Projects/public/gitme
```

- **bash hosts** (`30_bash_autocomplete`) source the upstream `~/Projects/public/gitme/gitme` directly. If `~/Projects/public/gitme/` doesn't exist the block silently no-ops.
- **zsh hosts** (`30_zsh_autocomplete`, Mac) define a zsh-native reimplementation of `gitme` and `_gitme_build_cache` inline. The upstream script uses `read -ra` and `shopt`, which are bash-only and fail at call time in zsh. Tab completion still sources `~/Projects/public/gitme/gitme-completion.bash` under `bashcompinit`.

### Configuration

`GITME_DIRS` is set per-platform:

- **Mac** — `01_bashrc_mac_env`: `export GITME_DIRS="$HOME"`
- **Fedora** — `01_bashrc_fedora_env` (gated on `/etc/fedora-release`), chosen by which extra root exists:
  - FLDW (`/home/containers` exists): `export GITME_DIRS="$HOME:/home/containers"`
  - mac-container (`/mac-home` and `/work` exist): `export GITME_DIRS="$HOME:/work"`
  - any other Fedora host: `export GITME_DIRS="$HOME"`

`$HOME` covers repos scattered across many top-level directories (`tools`, `KnowledgeVault`, `.environment`, `ai`, `.dotfiles`, `.claude/skills`, `admin`, `Journal/Personal Journal`, `bookmarks/browser_bookmarks`, etc.). On the FLDW, `/home/containers` is added for the containers repo outside `$HOME`; on mac-container, `/work` is added for the writable clones there. gitme's `find` recurses from each base, so all roots are searched. The cache keeps searches fast; run `gitme --rebuild-cache` after cloning new repos.

### Usage

```bash
gitme my-project       # cd to the matching repo
gitme github.com/foo   # match by remote URL
gitme utils            # interactive picker if multiple matches
```

Matching is tiered by specificity: an exact repo-name match wins, then a
repo-name substring match, and only if neither matches does gitme fall back to
remote-URL substring matches. This keeps a term that appears in every repo's
remote (e.g. the `kevininscoe.com` Gitea host) from returning every repo —
`gitme kevininscoe.com` jumps straight to the repo named `kevininscoe.com`.

Tab completion lists repo names and remote URLs from the cache.

### Rebuilding the cache

The cache lives at `~/.gitme/cache` and is built automatically on first use. Rebuild it any time you clone new repos or move existing ones:

```bash
gitme --rebuild-cache
```

When to run it:

- After cloning a new repo anywhere under `$HOME`
- After moving or deleting a repo
- If tab completion stops showing a repo you expect

**Permission errors during rebuild** (`find: '...': Permission denied`) from `/opt/containers` are expected — gitme recurses into Gitea and OpenBAO data directories it can't read. These are benign; the cache still builds correctly and all accessible repos are indexed.

---

### Why `which cd` and `command -v cd` give different results

- `which cd` → `/usr/bin/cd` — `which` only searches `$PATH` executables, not shell functions
- `command -v cd` → `cd` — confirms the name resolves but doesn't distinguish function from builtin
- `type cd` → `cd is a function` — the correct way to see that a shell function is shadowing the builtin
