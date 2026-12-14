# Dotfiles

Personal Bash, Vim, cheat, and VS Code configuration for macOS, Fedora, and Raspberry Pi (Debian) hosts.

Dotfiles are managed with [GNU Stow](https://www.gnu.org/software/stow/). `install.sh` creates symlinks in `$HOME` rather than copying files, so edits to files in your home directory are immediately reflected in the repo.

## Quick Start

Install stow first (`apt install stow` / `brew install stow` / `dnf install stow`).

**First time on a host that previously used the old copy-based setup:**

```bash
bash migrate-to-stow.sh   # removes old copies so stow can create symlinks
bash install.sh
bash restore.sh           # optional, restores VS Code settings
```

**Fresh host:**

```bash
bash install.sh
bash restore.sh           # optional, restores VS Code settings
```

Use `copy.sh` only to capture VS Code `settings.json`, keybindings and snippets from a live machine back into this repo. All other config (shell, vim, cheat) is live via symlinks — just edit in place, including the Linux workspace file `~/Projects/home-projects.code-workspace` (see `vscode-personal/` below).

## Repository Layout

Stow packages map directly to `$HOME`. Each top-level directory is a package:

- `bash/` — `.bashrc`, `.bash_profile`, macOS zsh files, and numbered fragments in `bash/.bash.d/`
- `vim/` — `.vimrc` and `.vim/` runtime files
  - `.vim/colors/` — custom colorschemes: `kevin.vim` (general dark), `kevin_perl.vim` (Perl/shell/Go/Python), `kevin_markdown.vim` (Markdown), plus third-party `af.vim` and `ir_black.vim`
  - `.vim/myfiletypes.vim` — filetype autocmds; maps non-standard extensions and assigns per-filetype colorschemes
- `aspell/` — `.aspell.en.pws` personal dictionary
- `cspell/` — `.cspell.json` global cspell config (auto-discovered from `~/`) and `~/.config/cspell/custom-words.txt` personal word list
- `cheat/` — `cheat` CLI config (`~/.config/cheat/conf.yml`)
- `markdownlint/` — shared `markdownlint-cli2` config (`~/.config/markdownlint/.markdownlint-cli2.jsonc`); paired with the `mdlint`/`mdlint-fix` aliases in `bash/.bash.d/20_bashrc_aliases` (KTA-4)
- `home/` — everything that stows into `~/` but doesn't fit a dedicated package (e.g. `~/cheats/`)
- `tmux/` — `.tmux.conf` and `~/.config/tmux/status/` scripts (workingon, git, aws, k8s); shared across platforms
- `opensessions/` — `~/.config/opensessions/config.json` (opensessions tmux sidebar config: sidebar position, width, theme) and `~/.tmux/plugins/opensessions/bin/` (`opensessions-server`, `opensessions-sidebar`, `.opensessions-version`; `lazydiff` is not tracked — it lives in `~/.local/bin/`)
- `yazi/` — `~/.config/yazi/plugins/ls-deluxe-colors.yazi/` Yazi linemode plugin that colors mtime by age and file size (lsd-style)
- `git/` — `.gitconfig` (global git config) and `~/.config/git/` (global ignore, global hooks); shared across platforms
- `claude/` — Claude Code hook scripts, stowed per file into `~/.claude/hooks/`, which stays a real directory because Claude Code writes its own files beside it. `settings.json` is per host and never tracked, so a hook is linked here but registered on each host separately.
  - `bell-notify.sh` — rings the terminal bell on Stop/Notification.
  - `statusline.sh` — the Claude Code status line (AI-198), replacing the removed get-shit-done one: `model │ ~/dir (branch) │ ctx N%`, with the context figure green, yellow from 60% used, red from 80%. It reads Claude Code's JSON with `jq`, falling back to `python3`, and always exits 0. Register it on each host by setting `"statusLine": {"type": "command", "command": "bash \"$HOME/.claude/hooks/statusline.sh\""}` in `~/.claude/settings.json`.
  - `lastdl-inject.sh` — `UserPromptSubmit` hook (AI-131). When a prompt contains the token `@lastdl`, it gives the agent the absolute path of the newest completed download, checking `~/Downloads` and `/mac-home/Downloads`. "Newest" is the latest birth (creation) time, or ctime where the filesystem records none, among regular files, skipping dotfiles and `.part`/`.crdownload`/`.download` files: the same rule as the `lastdl` shell function and `lastmv` (AI-208, KTA-120). It uses the system `stat` (GNU or BSD), so macOS needs no Homebrew coreutils. Without the token it prints nothing, and it always exits 0. Tests: `bash ~/.dotfiles/claude-setup/lastdl-inject.test.sh`.
- `claude-setup/` — not stowed. `register-lastdl-hook.sh` installs the `@lastdl` hook on the host it runs on: it fast-forwards `~/.dotfiles`, restows `claude`, then adds the hook to `~/.claude/settings.json` after taking a timestamped backup. It is idempotent. Run it once per host with `bash ~/.dotfiles/claude-setup/register-lastdl-hook.sh`, adding `--no-pull` to skip the git update.
- `ghostty-fedora/` — Ghostty terminal config for Fedora (absolute tmux path)
- `ghostty-mac/` — Ghostty terminal config for macOS (Homebrew tmux path)
- `ghostty-debian/` — Ghostty terminal config for Raspberry Pi / Debian (built from source)
- `hammerspoon/` — Hammerspoon `init.lua` (macOS only); only stowed when `uname -s` == `Darwin`
- `vscode/` — host-specific VS Code settings snapshots (not stowed; restored via `restore.sh`). `settings.json` stays a snapshot on purpose: VS Code rewrites it in place whenever a setting is changed through the UI, and the personal (Linux) and professional (macOS) copies are different files.
- `vscode-personal/` — **stowed, Linux only.** Carries just `Projects/home-projects.code-workspace`, the FLDW's multi-root workspace file, symlinked to `~/Projects/home-projects.code-workspace`. It is stowed rather than snapshotted so that edits to the workspace roots are tracked in git the moment they are made, instead of drifting until someone remembers to run `copy.sh`. Do not add it to `copy.sh` or `restore.sh` — the live file *is* the repo file.
- [`Brewfile/`](Brewfile/RUNBOOK.md) — Homebrew manifest (taps, formulae, casks, VS Code extensions) for bootstrapping a Mac via `brew bundle install`; not stowed
- `desktop-setup/` — platform-specific setup guides and system screenshots
  - [`fedora-kde/`](desktop-setup/fedora-kde/) — Fedora KDE Plasma setup (including [Claude Desktop](desktop-setup/fedora-kde/claude-desktop/README.md))
  - `MacOS/` — macOS fastfetch config
- ~~`desktop-apps-configuration-and-runbooks/`~~ — **migrated** to [`~/Projects/private/app-configuration`](https://git.kevininscoe.com/kinscoe/app-configuration) (June 2026); per-app runbooks now live there with normalized lowercase directory names

## Stow folding — why some symlinks are on directories, not files

Stow always folds as high as it can. If the target directory doesn't exist in `$HOME` before stow runs, stow symlinks the whole directory in one go rather than creating a symlink per file inside it. For example, `~/.bash.d/` didn't exist before stow first ran, so stow made `~/.bash.d` a single directory symlink → `.dotfiles/bash/.bash.d/` instead of 24 individual file symlinks.

Consequence: `ls -la ~/.bash.d/somefile` follows the directory symlink and shows a regular file with no `l` prefix or `->` target — it's the underlying real file in the repo. Don't mistake this for "not stowed". Check `readlink ~/.bash.d` or `ls -la ~ | grep bash.d` to see the directory symlink itself.

If stow needs to merge new files into an existing real `$HOME` subdirectory, it "unfolds" — breaks the directory symlink and creates per-file symlinks inside. Both behaviors produce the same end result (edits in `~/.dotfiles/…` are live), but the on-disk layout differs.

## Workflow

- `bash install.sh` — stows all packages (creates symlinks in `$HOME`)
- `bash restore.sh` — restores VS Code settings after `install.sh`
- `bash copy.sh` — copies VS Code config from the live system back into this repo (not the workspace file — that one is stowed)

`restore.sh` contains hostname-specific logic. If you are adapting this repo for another system, update it before use.

## Private Local Dependencies

Some shell fragments expect files that are intentionally not tracked here:

- `~/bin/` for personal helper scripts such as prompt and completion helpers
- `~/Projects/public/gitme/` (clone of [davorg/gitme](https://github.com/davorg/gitme)) for quick git repo jumping; sourced at shell startup by `30_bash_autocomplete` / `30_zsh_autocomplete`
- `~/.environment/` for machine-specific environment variables, aliases, and secrets

This repository is public-safe only if secrets and private tooling remain outside version control.

## Notes for Public Use

This repo is primarily a personal setup, not a generic dotfiles framework. Use it as a reference or starting point, and expect to change paths, hostnames, and tool-specific assumptions for your own environment.

## Fedora desktop

![Fastfetch logo](desktop-setup/fedora-kde/fastfetch/logo.png)

## macOS desktop

![Fastfetch logo](desktop-setup/MacOS/fastfetch/logo.png)

## Raspberry Pi 5

![Fastfetch logo](desktop-setup/rpi5/fastfetch/logo.png)

## Raspberry Pi (Debian Trixie, aarch64)

Raspberry Pi 5 running Debian Trixie with a display attached. Ghostty is built from source (no official arm64 `.deb` exists). `install.sh` detects Debian via `/etc/os-release` and stows the `ghostty-debian` package automatically.

**Packages stowed:** `bash`, `vim`, `aspell`, `cheat`, `home`, `tmux`, `git`, `ghostty-debian`.

**tmux auto-attach on SSH login** is in `.bashrc` — no extra setup needed after `install.sh`.

**First-time setup on a fresh Pi:**

```bash
sudo apt install stow git tmux pkg-config gettext libxml2-utils \
  libgtk-4-dev libadwaita-1-dev libgtk4-layer-shell-dev

# zig 0.15.2 — required to build Ghostty 1.3.x
# Add griffo.io repo first (provides zig-0):
curl -sS https://debian.griffo.io/EA0F721D231FDD3A0A17B9AC7808B4DD62C41256.asc \
  | sudo gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/debian.griffo.io.gpg
echo "deb https://debian.griffo.io/apt $(lsb_release -sc) main" \
  | sudo tee /etc/apt/sources.list.d/debian.griffo.io.list
sudo apt update && sudo apt install -y zig-0

# Build Ghostty 1.3.0 from source (~5 min on Pi 5)
curl -L -o /tmp/ghostty-1.3.0.tar.gz \
  https://release.files.ghostty.org/1.3.0/ghostty-1.3.0.tar.gz
tar xzf /tmp/ghostty-1.3.0.tar.gz -C /tmp
cd /tmp/ghostty-1.3.0
/usr/lib/zig/0.15.2/zig build -Doptimize=ReleaseFast -p ~/.local
# Binary lands at ~/.local/bin/ghostty

# Clone and apply dotfiles
git clone git@github.com:kevinpinscoe/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
bash install.sh
# Install tpm for tmux plugins
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
```

**If migrating a Pi that was previously set up with the old copy-based deploy-debian.sh:**

```bash
# Remove the real (non-symlinked) files so stow can take over
rm -rf ~/.bash.d ~/.tmux.conf ~/.config/tmux/status/*.sh
cd ~/.dotfiles
bash install.sh
```

`install.sh` automatically repairs a stow-folded `~/.config/git` directory symlink (converts it to per-file symlinks so git can write runtime files alongside tracked config). No manual cleanup needed for the git package.
