# Changelog

All notable changes to **Gino's Super Dev Env (`dev-env`)** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.0] - 2026-12-16

### Added
- **GitHub Actions CI (`.github/workflows/ci.yml`)**: Automated verification on `ubuntu-latest` and `macos-latest` running `shellcheck`, `bash -n`, `./install.sh --dry-run --defaults`, `tmux` config validation, and repository-wide PII/secret scrub checks.
- **Symlink Dotfile Architecture (`install.sh`)**: Static configs (`bashrc`, `alias`, `alias_kubectl`, `inputrc`, `starship.toml`, `tmux.conf`, `screenrc`, `init.lua`, `vimrc`, `bin/ade`, `bin/dev-copy`) are now symlinked directly to the repository so edits via `ednv`/`edtm`/`edsh`/`edal` stay tracked in Git; only `bash_profile.tmpl` and `settings.json.tmpl` are rendered as templates.
- **Isolated `Ctrl-a g` Popup Helper (`bin/ade --popup`)**: Uses a dedicated `-L agy-popup` `tmux` socket with `$TMUX` unset, `status off`, and `Ctrl-a g`/`Ctrl-a d` bound to `detach-client` so toggling the floating `agy` popup never conflicts with the outer `tmux` session.

### Fixed
- **`tmux.conf` Collisions & Terminal Features**:
  - Resolved `Ctrl-a K` collision by moving Kill Pane (with confirmation) to `Ctrl-a x` while preserving `Ctrl-a H/J/K/L` for repeatable pane resizing.
  - Bound both `Ctrl-a "` and `Ctrl-a '` to `choose-tree -Zw`.
  - Added `set -as terminal-features ",*:RGB"` for universal TrueColor and `set -g allow-passthrough on` for `bin/dev-copy` OSC 52 passthrough inside `tmux 3.3+`.
- **Neovim (`templates/nvim/init.lua`)**:
  - Added `opt.clipboard = "unnamedplus"`, `nvim-treesitter` (with graceful compiler fallback), Telescope `<C-j>`/`<C-k>` insert navigation, and Gitsigns `<Space>hb` line blame.
- **Bash & Aliases (`templates/bash/`)**:
  - Removed leading `.` from `PATH` (security fix) and added idempotent `PATH` deduplication.
  - Unified interactive setup in `templates/bash/bashrc` so Linux non-login terminals receive completions and `gcloud` SDK without double-sourcing on macOS login shells.
  - Wired `fzf` (`FZF_DEFAULT_COMMAND`, `FZF_CTRL_T_COMMAND`, `FZF_ALT_C_COMMAND`) to `fd` and guarded `fzf --bash` against older system `fzf` versions.
  - Removed broken `nc="netcat"` and legacy `macvim`/`geeknote` aliases; upgraded `gmm` to auto-detect `main` vs. `master`.
- **Installer & Antigravity Template (`install.sh`, `settings.json.tmpl`)**:
  - Authenticated GitHub API calls when `GH_TOKEN` is available, added `fzf --bash` version upgrade detection, fixed Linux font detection via `fc-list`, made optional Linux clipboard packages resilient, and removed stale `model`/`runningLightSpeed`/`useG1Credits` keys from `settings.json.tmpl`.

## [1.1.0] - 2026-10-20

### Added
- **Turnkey Cross-Platform Bootstrapper (`install.sh` for macOS & Linux)**:
  - Full OS (`Darwin` / `Linux`) and CPU architecture (`x86_64` / `arm64` / `aarch64`) detection.
  - **Hybrid Linux Privilege Model**: Uses `sudo` with `apt-get`, `dnf`, `yum`, `pacman`, or `apk` when available for core packages, and automatically falls back to rootless `~/.local/bin` & `~/.local` user-space installation when `sudo` is unavailable.
  - **Fresh Mac Bootstrap**: Offers to auto-install Homebrew if missing, installs modern `bash` 5.x & `tmux`, silences macOS's `zsh` deprecation warning (`BASH_SILENCE_DEPRECATION_WARNING=1`), and offers to switch the login shell to `bash` via `chsh`.
  - **Official Prebuilt Neovim 0.12+ Installer**: Automatically downloads and installs official prebuilt Neovim 0.12+ tarballs (`nvim-macos-*` / `nvim-linux-*`) to `~/.local/nvim` whenever `nvim` is missing or older than `0.10`.
  - **Linux Fontconfig Integration**: Installs `SauceCodePro Nerd Font` to `~/.local/share/fonts` on Linux and refreshes the font cache via `fc-cache -f`.
- **Universal Clipboard Engine (`bin/dev-copy`)**:
  - Added `bin/dev-copy` (and `clip` alias) supporting macOS (`pbcopy`), Linux Wayland (`wl-copy`), Linux X11 (`xclip` / `xsel`), and remote SSH / headless Linux via ANSI OSC 52 escape sequences (`\033]52;c;<base64>\a` with `tmux` DCS passthrough).
- **Smart Antigravity CLI (`agy`) Fallback**:
  - `bin/ade` and `tmux.conf` (`Ctrl-a g` / `Ctrl-a G`) now gracefully fall back to an interactive login shell if `agy` is not yet installed on `PATH` on a brand-new machine.

## [1.0.0] - 2026-10-20

### Added
- **Bash 5.3 + Starship + Readline + `fzf` Stack**:
  - Two-line developer prompt (`templates/starship/starship.toml`) with smart Git-root truncation, Git status counters, runtime/virtualenv detection, slow-command duration timer (`>2s`), and SSH-only `user@host`.
  - GNU Readline `vi`-mode configuration (`templates/bash/inputrc`) with live `[I]`/`[N]` prompt badges and DECSCUSR beam/block cursor switching.
  - 100,000-line deduplicated Bash history paired with `fzf` (`Ctrl-R` history search, `Ctrl-T` file finder).
  - Secret isolation via `chmod 600 ~/.secrets` (`templates/bash/secrets.example`).
- **`tmux` 3.7+ Configuration (`templates/tmux/tmux.conf`)**:
  - Full GNU `screen` muscle-memory parity (`Ctrl-a` prefix, `Ctrl-a Ctrl-a` last window, `K` kill pane, `Escape` `vi` copy-mode to `pbcopy`, bottom hardstatus-style status bar with cross-platform `loadavg`).
  - Zero-prefix `Ctrl-h/j/k/l` navigation between Neovim splits and `tmux` panes.
  - `Ctrl-a g` floating Antigravity CLI (`agy`) popup and `Ctrl-a G` right-hand `agy` sidebar split.
- **Neovim 0.12 Configuration (`templates/nvim/init.lua`)**:
  - Preserves classic `.vimrc` preferences (`shiftwidth=4`, `tabstop=4`, `mouse=""`, `writebackup`, last-cursor restore, `:DiffOrig`).
  - Bootstraps `lazy.nvim` with `telescope.nvim`, `gitsigns.nvim`, `oil.nvim`, and `nvim-web-devicons`.
  - Real-time buffer auto-reload (`FocusGained` / `CursorHold` / `checktime`) when `agy` edits files on disk.
  - `<Space>af` and `<Space>as` keymaps to inject `@file` and `@file#Lstart-Lend` context directly into the active `agy` pane.
- **Workspace Launcher & Interactive Installer**:
  - `bin/ade` (`tdev`) launcher script creating a 2-window `tmux` session (`code`: 62% `nvim` + 38% `agy`; `shell`: Bash 5.3).
  - `install.sh` interactive setup wizard with prebuilt binary downloads, timestamped backups (`~/.dev-env-backup`), `--dry-run`, `--defaults`, and `--uninstall`.
- **Documentation & Open-Source Governance**:
  - Added `README.md`, `WALKTHROUGH.md`, `ARCHITECTURE.md`, `LICENSE` (Apache 2.0), `NOTICE`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, and `CHANGELOG.md`.
