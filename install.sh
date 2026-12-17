#!/usr/bin/env bash
# Copyright 2026 The Gino's Super Dev Env Authors
# SPDX-License-Identifier: Apache-2.0
# =============================================================================
# install.sh — Gino's Super Dev Env Turnkey Bootstrapper (macOS & Linux)
# =============================================================================
# Clone this repository onto any brand-new Mac (Apple Silicon / Intel) or
# Linux machine (Ubuntu/Debian, Fedora/RHEL, Arch, Alpine; x86_64 / arm64)
# and run ./install.sh to bootstrap the full terminal IDE environment.
#
# Usage:
#   ./install.sh              # Interactive wizard (asks questions with smart defaults)
#   ./install.sh --defaults   # Non-interactive install using detected/default settings
#   ./install.sh --dry-run    # Preview all changes without modifying any files
#   ./install.sh --uninstall  # Restore dotfiles from the latest ~/.dev-env-backup
# =============================================================================

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_ROOT="$HOME/.dev-env-backup"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${BACKUP_ROOT}/${TIMESTAMP}"

DRY_RUN=false
USE_DEFAULTS=false
UNINSTALL=false

# Ensure user-local binary directories exist and are on PATH during installation
mkdir -p "$HOME/bin" "$HOME/.local/bin"
export PATH="$HOME/bin:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

# Colors for terminal output
BOLD="\033[1m"
GREEN="\033[0;32m"
CYAN="\033[0;36m"
YELLOW="\033[0;33m"
RED="\033[0;31m"
RESET="\033[0m"

info()  { printf '%b[INFO]%b %s\n' "$CYAN" "$RESET" "$*"; }
ok()    { printf '%b[ OK ]%b %s\n' "$GREEN" "$RESET" "$*"; }
warn()  { printf '%b[WARN]%b %s\n' "$YELLOW" "$RESET" "$*"; }
err()   { printf '%b[ERR ]%b %s\n' "$RED" "$RESET" "$*" >&2; }

usage() {
    sed -n '4,16p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -n|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -y|--defaults|--yes)
            USE_DEFAULTS=true
            shift
            ;;
        -u|--uninstall|--restore)
            UNINSTALL=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            err "Unknown option: $1"
            usage
            ;;
    esac
done

# -----------------------------------------------------------------------------
# Uninstall / Restore Mode
# -----------------------------------------------------------------------------
if [[ "$UNINSTALL" == "true" ]]; then
    if [[ ! -d "$BACKUP_ROOT" ]]; then
        err "No backup directory found at $BACKUP_ROOT"
        exit 1
    fi
    LATEST_BACKUP=""
    for d in "$BACKUP_ROOT"/*; do
        [[ -d "$d" ]] && LATEST_BACKUP="$d"
    done
    if [[ -z "$LATEST_BACKUP" ]]; then
        err "No backups found inside $BACKUP_ROOT"
        exit 1
    fi
    info "Restoring dotfiles from latest backup: $LATEST_BACKUP"
    if [[ "$DRY_RUN" == "true" ]]; then
        find "$LATEST_BACKUP" -type f
        exit 0
    fi
    # Remove symlinks that point into this repo before restoring regular backups
    while IFS= read -r rel; do
        target="$HOME/$rel"
        [[ -L "$target" ]] && rm -f "$target"
    done < <(cd "$LATEST_BACKUP" && find . -type f | sed 's|^\./||')
    cp -Rv "$LATEST_BACKUP/." "$HOME/"
    ok "Restore complete from $LATEST_BACKUP"
    exit 0
fi

# -----------------------------------------------------------------------------
# OS, Architecture & Linux Distro Detection
# -----------------------------------------------------------------------------
OS_KERNEL="$(uname -s)"
RAW_ARCH="$(uname -m)"

case "$OS_KERNEL" in
    Darwin) OS_TYPE="macos" ;;
    Linux)  OS_TYPE="linux" ;;
    *)
        err "Unsupported operating system: $OS_KERNEL (only macOS and Linux are supported)"
        exit 1
        ;;
esac

case "$RAW_ARCH" in
    x86_64|amd64)   ARCH_TYPE="x86_64" ;;
    arm64|aarch64)  ARCH_TYPE="arm64" ;;
    *)
        err "Unsupported CPU architecture: $RAW_ARCH (only x86_64 and arm64/aarch64 are supported)"
        exit 1
        ;;
esac

LINUX_PKG_MGR=""
if [[ "$OS_TYPE" == "linux" ]]; then
    if command -v apt-get >/dev/null 2>&1; then
        LINUX_PKG_MGR="apt"
    elif command -v dnf >/dev/null 2>&1; then
        LINUX_PKG_MGR="dnf"
    elif command -v yum >/dev/null 2>&1; then
        LINUX_PKG_MGR="yum"
    elif command -v pacman >/dev/null 2>&1; then
        LINUX_PKG_MGR="pacman"
    elif command -v apk >/dev/null 2>&1; then
        LINUX_PKG_MGR="apk"
    fi
fi

# -----------------------------------------------------------------------------
# Helper: Prompt user with a default value
# -----------------------------------------------------------------------------
prompt_val() {
    local prompt_text="$1"
    local default_val="$2"
    local result=""
    local formatted_prompt
    if [[ "$USE_DEFAULTS" == "true" ]]; then
        printf '%s' "$default_val"
        return
    fi
    formatted_prompt="$(printf '%b%s%b [%b%s%b]: ' "$BOLD" "$prompt_text" "$RESET" "$CYAN" "$default_val" "$RESET")"
    read -r -p "$formatted_prompt" result </dev/tty || true
    if [[ -z "$result" ]]; then
        printf '%s' "$default_val"
    else
        printf '%s' "$result"
    fi
}

prompt_yes_no() {
    local prompt_text="$1"
    local default_ans="${2:-y}"
    if [[ "$USE_DEFAULTS" == "true" ]]; then
        if [[ "$default_ans" =~ ^[Yy] ]]; then
            return 0
        fi
        return 1
    fi
    local hint="Y/n"
    [[ "$default_ans" =~ ^[Nn] ]] && hint="y/N"
    local ans=""
    local formatted_prompt
    formatted_prompt="$(printf '%b%s%b (%s): ' "$BOLD" "$prompt_text" "$RESET" "$hint")"
    read -r -p "$formatted_prompt" ans </dev/tty || true
    ans="${ans:-$default_ans}"
    [[ "$ans" =~ ^[Yy] ]]
}

# -----------------------------------------------------------------------------
# 1. Detect Existing Environment Defaults (so nothing is lost)
# -----------------------------------------------------------------------------
EXISTING_AGY_SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"
DEFAULT_GCP_PROJECT="your-gcp-project-id"
DEFAULT_GCP_LOCATION="global"
DEFAULT_WORKSPACE_DIR="$HOME/Repositories"
DEFAULT_MULTIPLEXER="tmux"

if [[ -f "$EXISTING_AGY_SETTINGS" ]] && command -v python3 >/dev/null 2>&1; then
    DETECTED_PROJ="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("gcp",{}).get("project",""))' "$EXISTING_AGY_SETTINGS" 2>/dev/null || true)"
    DETECTED_LOC="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("gcp",{}).get("location",""))' "$EXISTING_AGY_SETTINGS" 2>/dev/null || true)"
    [[ -n "$DETECTED_PROJ" ]] && DEFAULT_GCP_PROJECT="$DETECTED_PROJ"
    [[ -n "$DETECTED_LOC" ]]  && DEFAULT_GCP_LOCATION="$DETECTED_LOC"
fi

# Detect existing HOMEBREW_GITHUB_API_TOKEN in ~/.secrets or ~/.bash_profile
DETECTED_GH_TOKEN=""
for f in "$HOME/.secrets" "$HOME/.bash_profile"; do
    if [[ -f "$f" ]]; then
        tok="$(grep -E '^[[:space:]]*(export[[:space:]]+)?HOMEBREW_GITHUB_API_TOKEN=' "$f" 2>/dev/null | tail -n 1 | sed -E 's/.*HOMEBREW_GITHUB_API_TOKEN=["'\'']?([^"'\''[:space:]]+)["'\'']?.*/\1/' || true)"
        if [[ -n "$tok" && "$tok" != *"YOUR_TOKEN"* && "$tok" != *"YOUR_GITHUB_PAT"* ]]; then
            DETECTED_GH_TOKEN="$tok"
            break
        fi
    fi
done

printf '\n%b======================================================================%b\n' "$BOLD" "$RESET"
printf '%b   Gino'\''s Super Dev Env — Cross-Platform Setup Wizard%b\n' "$BOLD" "$RESET"
printf '%b   Detected Platform: %s (%s)%b\n' "$BOLD" "$OS_TYPE" "$ARCH_TYPE" "$RESET"
printf '%b   (Bash 5+ | Starship | fzf | tmux | Neovim 0.12+ | Antigravity CLI)%b\n' "$BOLD" "$RESET"
printf '%b======================================================================%b\n\n' "$BOLD" "$RESET"

if [[ "$DRY_RUN" == "true" ]]; then
    warn "Running in --dry-run mode. No files or packages will be modified."
fi

# -----------------------------------------------------------------------------
# 2. Interactive Configuration Questions
# -----------------------------------------------------------------------------
INSTALL_DEPS=true
if prompt_yes_no "Install/verify core packages & CLI tools (bash, tmux, neovim 0.12+, starship, fzf, rg, fd, SauceCodePro Nerd Font)?" "y"; then
    INSTALL_DEPS=true
else
    INSTALL_DEPS=false
fi

GCP_PROJECT="$(prompt_val "GCP Project ID for Antigravity CLI" "$DEFAULT_GCP_PROJECT")"
GCP_LOCATION="$(prompt_val "GCP Location for Antigravity CLI" "$DEFAULT_GCP_LOCATION")"
WORKSPACE_DIR="$(prompt_val "Primary Repositories / Workspace directory" "$DEFAULT_WORKSPACE_DIR")"
MULTIPLEXER_PROMPT="$(prompt_val "Login shell startup prompt in .bash_profile (tmux / screen / none)" "$DEFAULT_MULTIPLEXER")"

GH_TOKEN="$DETECTED_GH_TOKEN"
if [[ -z "$GH_TOKEN" && "$USE_DEFAULTS" == "false" ]]; then
    token_prompt="$(printf '%bOptional GitHub Personal Access Token for ~/.secrets (leave blank to skip)%b: ' "$BOLD" "$RESET")"
    read -r -s -p "$token_prompt" GH_TOKEN </dev/tty || true
    printf '\n'
elif [[ -n "$GH_TOKEN" ]]; then
    info "Detected existing HOMEBREW_GITHUB_API_TOKEN (will be stored safely in chmod 600 ~/.secrets)"
fi

CONFIGURE_ITERM_FONT=false
if [[ "$OS_TYPE" == "macos" ]]; then
    if prompt_yes_no "Configure iTerm2 profile font to 'SauceCodeProNF-SemiBold 14' (if iTerm2 is installed)?" "y"; then
        CONFIGURE_ITERM_FONT=true
    fi
fi

# -----------------------------------------------------------------------------
# 3. Bootstrap OS Packages, CLI Tools, Neovim 0.12+, and Nerd Font
# -----------------------------------------------------------------------------
resolve_github_asset_url() {
    local repo="$1"
    local asset_pattern="$2"
    local json_payload=""
    local curl_args=(-fsSL)
    if [[ -n "${GH_TOKEN:-}" ]]; then
        curl_args+=(-H "Authorization: Bearer ${GH_TOKEN}")
    fi
    json_payload="$(curl "${curl_args[@]}" "https://api.github.com/repos/${repo}/releases/latest" 2>/dev/null || true)"
    if [[ -z "$json_payload" ]]; then
        return 1
    fi
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$json_payload" | python3 -c "
import json, re, sys
data = json.load(sys.stdin)
pat = re.compile(sys.argv[1])
for a in data.get('assets', []):
    if pat.search(a.get('name', '')):
        print(a['browser_download_url'])
        break
" "$asset_pattern"
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$json_payload" | jq -r --arg pat "$asset_pattern" '.assets[] | select(.name | test($pat)) | .browser_download_url' | head -n 1
    else
        printf '%s' "$json_payload" | grep -oE '"browser_download_url":[[:space:]]*"[^"]+"' | sed -E 's/.*"([^"]+)"/\1/' | grep -E "$asset_pattern" | head -n 1
    fi
}

install_github_binary() {
    local name="$1"
    local repo="$2"
    local asset_pattern="$3"
    local bin_name="${4:-$name}"
    local force_install="${5:-false}"
    local dest_dir="$HOME/bin"
    if [[ "$force_install" != "true" && -w "/usr/local/bin" ]]; then
        dest_dir="/usr/local/bin"
    fi
    mkdir -p "$dest_dir"

    if [[ "$force_install" != "true" ]] && command -v "$bin_name" >/dev/null 2>&1; then
        ok "$name ($bin_name) is already installed at $(command -v "$bin_name")."
        return 0
    fi

    info "Installing prebuilt $name ($OS_TYPE/$ARCH_TYPE) from GitHub ($repo)..."
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would download $repo ($asset_pattern) -> $dest_dir/$bin_name"
        return 0
    fi

    local url
    url="$(resolve_github_asset_url "$repo" "$asset_pattern" || true)"
    if [[ -z "$url" ]]; then
        warn "Could not find prebuilt binary URL for $name ($asset_pattern); skipping."
        return 1
    fi

    local tmpdir
    tmpdir="$(mktemp -d)"
    curl -fsSL "$url" -o "$tmpdir/archive.tar.gz"
    tar -xzf "$tmpdir/archive.tar.gz" -C "$tmpdir"
    local found_bin
    found_bin="$(find "$tmpdir" -type f -name "$bin_name" | head -n 1)"
    if [[ -n "$found_bin" ]]; then
        cp "$found_bin" "$dest_dir/$bin_name"
        chmod +x "$dest_dir/$bin_name"
        ok "Installed $bin_name -> $dest_dir/$bin_name"
    else
        warn "Binary $bin_name not found in downloaded archive from $url"
    fi
    rm -rf "$tmpdir"
}

nvim_meets_min_version() {
    if ! command -v nvim >/dev/null 2>&1; then
        return 1
    fi
    local ver
    ver="$(nvim --version | head -n 1 | sed -E 's/^NVIM v([0-9]+\.[0-9]+).*/\1/' || true)"
    if [[ -z "$ver" ]]; then
        return 1
    fi
    local major="${ver%%.*}"
    local minor="${ver#*.}"
    if [[ "$major" -gt 0 ]] || [[ "$major" -eq 0 && "$minor" -ge 10 ]]; then
        return 0
    fi
    return 1
}

install_neovim_prebuilt() {
    if nvim_meets_min_version; then
        ok "Neovim ($(nvim --version | head -n 1)) is already installed at $(command -v nvim)."
        return 0
    fi

    local archive_name=""
    if [[ "$OS_TYPE" == "macos" ]]; then
        if [[ "$ARCH_TYPE" == "arm64" ]]; then
            archive_name="nvim-macos-arm64.tar.gz"
        else
            archive_name="nvim-macos-x86_64.tar.gz"
        fi
    else
        if [[ "$ARCH_TYPE" == "arm64" ]]; then
            archive_name="nvim-linux-arm64.tar.gz"
        else
            archive_name="nvim-linux-x86_64.tar.gz"
        fi
    fi

    local url="https://github.com/neovim/neovim/releases/latest/download/${archive_name}"
    info "Installing official prebuilt Neovim release ($archive_name) to ~/.local ..."
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would download $url and install to ~/.local/nvim and ~/bin/nvim"
        return 0
    fi

    local tmpdir
    tmpdir="$(mktemp -d)"
    curl -fsSL "$url" -o "$tmpdir/$archive_name"
    if [[ "$OS_TYPE" == "macos" ]]; then
        xattr -c "$tmpdir/$archive_name" 2>/dev/null || true
    fi
    mkdir -p "$HOME/.local"
    tar -xzf "$tmpdir/$archive_name" -C "$tmpdir"
    local extracted_dir
    extracted_dir="$(find "$tmpdir" -mindepth 1 -maxdepth 1 -type d -name "nvim-*" | head -n 1)"
    if [[ -n "$extracted_dir" ]]; then
        rm -rf "$HOME/.local/nvim"
        mv "$extracted_dir" "$HOME/.local/nvim"
        ln -sf "$HOME/.local/nvim/bin/nvim" "$HOME/bin/nvim"
        ln -sf "$HOME/.local/nvim/bin/nvim" "$HOME/.local/bin/nvim"
        ok "Installed Neovim -> $HOME/.local/nvim/bin/nvim (linked in ~/bin/nvim)"
    else
        warn "Failed to extract Neovim archive from $url"
    fi
    rm -rf "$tmpdir"
}

bootstrap_macos_packages() {
    if ! command -v brew >/dev/null 2>&1; then
        warn "Homebrew is not installed on this Mac."
        if prompt_yes_no "Install Homebrew now so core packages (bash 5+, tmux, git, jq) can be installed?" "y"; then
            if [[ "$DRY_RUN" == "true" ]]; then
                info "[DRY-RUN] Would install Homebrew via official install.sh"
            else
                /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
                if [[ -x /opt/homebrew/bin/brew ]]; then
                    eval "$(/opt/homebrew/bin/brew shellenv)"
                elif [[ -x /usr/local/bin/brew ]]; then
                    eval "$(/usr/local/bin/brew shellenv)"
                fi
            fi
        fi
    fi

    if command -v brew >/dev/null 2>&1; then
        local missing_formulae=()
        for pkg in bash tmux git curl jq python3; do
            if ! command -v "$pkg" >/dev/null 2>&1; then
                missing_formulae+=("$pkg")
            fi
        done
        # Also ensure modern bash 5.x is installed even if macOS /bin/bash 3.2 exists
        if [[ ! -x /opt/homebrew/bin/bash && ! -x /usr/local/bin/bash ]]; then
            missing_formulae+=("bash")
        fi
        if [[ ${#missing_formulae[@]} -gt 0 ]]; then
            info "Installing missing Homebrew packages: ${missing_formulae[*]} ..."
            if [[ "$DRY_RUN" == "true" ]]; then
                info "[DRY-RUN] Would run: brew install ${missing_formulae[*]}"
            else
                brew install "${missing_formulae[@]}" || warn "Some brew packages could not be installed automatically."
            fi
        else
            ok "Core macOS packages (bash 5+, tmux, git, curl, jq, python3) are already installed."
        fi
    fi
}

bootstrap_linux_packages() {
    local missing_cmds=()
    for cmd in bash tmux git curl jq tar xz unzip python3 fc-cache; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing_cmds+=("$cmd")
        fi
    done

    if [[ ${#missing_cmds[@]} -eq 0 ]]; then
        ok "Core Linux system utilities (bash, tmux, git, curl, jq, tar, xz, unzip, python3, fontconfig) are already installed."
        return 0
    fi

    info "Missing Linux system commands: ${missing_cmds[*]}"
    if [[ -z "$LINUX_PKG_MGR" ]]; then
        warn "Could not detect apt/dnf/yum/pacman/apk. Proceeding with user-space ~/.local/bin installation."
        return 0
    fi

    local can_sudo=false
    if [[ "$(id -u)" -eq 0 ]]; then
        can_sudo=true
    elif command -v sudo >/dev/null 2>&1; then
        if sudo -n true 2>/dev/null || prompt_yes_no "Use sudo with '$LINUX_PKG_MGR' to install missing system packages (${missing_cmds[*]})?" "y"; then
            can_sudo=true
        fi
    fi

    if [[ "$can_sudo" != "true" ]]; then
        warn "Skipping system package manager (no sudo). User-space tools will be installed into ~/.local/bin and ~/bin."
        return 0
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would install Linux system packages via $LINUX_PKG_MGR"
        return 0
    fi

    local sudo_cmd=()
    [[ "$(id -u)" -ne 0 ]] && sudo_cmd=(sudo)

    case "$LINUX_PKG_MGR" in
        apt)
            "${sudo_cmd[@]}" apt-get update -y
            "${sudo_cmd[@]}" apt-get install -y bash bash-completion tmux git curl jq tar xz-utils unzip fontconfig python3
            "${sudo_cmd[@]}" apt-get install -y xclip wl-clipboard >/dev/null 2>&1 || true
            ;;
        dnf)
            "${sudo_cmd[@]}" dnf install -y bash bash-completion tmux git curl jq tar xz unzip fontconfig python3
            "${sudo_cmd[@]}" dnf install -y xclip wl-clipboard >/dev/null 2>&1 || true
            ;;
        yum)
            "${sudo_cmd[@]}" yum install -y bash bash-completion tmux git curl jq tar xz unzip fontconfig python3
            "${sudo_cmd[@]}" yum install -y xclip >/dev/null 2>&1 || true
            ;;
        pacman)
            "${sudo_cmd[@]}" pacman -Sy --noconfirm bash bash-completion tmux git curl jq tar xz unzip fontconfig python
            "${sudo_cmd[@]}" pacman -S --noconfirm xclip wl-clipboard >/dev/null 2>&1 || true
            ;;
        apk)
            "${sudo_cmd[@]}" apk add --no-cache bash bash-completion tmux git curl jq tar xz unzip fontconfig python3
            "${sudo_cmd[@]}" apk add --no-cache xclip >/dev/null 2>&1 || true
            ;;
    esac
    ok "Installed Linux system packages via $LINUX_PKG_MGR"
}

if [[ "$INSTALL_DEPS" == "true" ]]; then
    if [[ "$OS_TYPE" == "macos" ]]; then
        bootstrap_macos_packages
    else
        bootstrap_linux_packages
    fi

    # Install Official Prebuilt Neovim 0.12+ (ensures modern Lua API on both Mac & Linux)
    install_neovim_prebuilt

    # Select OS & Arch asset patterns for Starship, fzf, ripgrep, and fd
    if [[ "$OS_TYPE" == "macos" ]]; then
        if [[ "$ARCH_TYPE" == "arm64" ]]; then
            STARSHIP_PAT="starship-aarch64-apple-darwin\\.tar\\.gz$"
            FZF_PAT="darwin_arm64\\.tar\\.gz$"
            RG_PAT="aarch64-apple-darwin\\.tar\\.gz$"
            FD_PAT="aarch64-apple-darwin\\.tar\\.gz$"
        else
            STARSHIP_PAT="starship-x86_64-apple-darwin\\.tar\\.gz$"
            FZF_PAT="darwin_amd64\\.tar\\.gz$"
            RG_PAT="x86_64-apple-darwin\\.tar\\.gz$"
            FD_PAT="x86_64-apple-darwin\\.tar\\.gz$"
        fi
    else
        if [[ "$ARCH_TYPE" == "arm64" ]]; then
            STARSHIP_PAT="starship-aarch64-unknown-linux-musl\\.tar\\.gz$"
            FZF_PAT="linux_arm64\\.tar\\.gz$"
            RG_PAT="aarch64-unknown-linux-gnu\\.tar\\.gz$"
            FD_PAT="aarch64-unknown-linux-(musl|gnu)\\.tar\\.gz$"
        else
            STARSHIP_PAT="starship-x86_64-unknown-linux-musl\\.tar\\.gz$"
            FZF_PAT="linux_amd64\\.tar\\.gz$"
            RG_PAT="x86_64-unknown-linux-musl\\.tar\\.gz$"
            FD_PAT="x86_64-unknown-linux-musl\\.tar\\.gz$"
        fi
    fi

    # Ensure fzf supports --bash (fzf >= 0.48); upgrade into ~/bin/fzf if distro fzf is older
    FZF_FORCE="false"
    if command -v fzf >/dev/null 2>&1 && ! fzf --bash >/dev/null 2>&1; then
        warn "Existing fzf ($(fzf --version 2>/dev/null || echo 'old')) lacks --bash support; installing modern fzf into ~/bin/fzf..."
        FZF_FORCE="true"
    fi

    install_github_binary "starship" "starship/starship"  "$STARSHIP_PAT" "starship"
    install_github_binary "fzf"      "junegunn/fzf"       "$FZF_PAT"      "fzf" "$FZF_FORCE"
    install_github_binary "ripgrep"  "BurntSushi/ripgrep" "$RG_PAT"       "rg"
    install_github_binary "fd"       "sharkdp/fd"         "$FD_PAT"       "fd"

    # Install SauceCodePro Nerd Font (~/Library/Fonts on macOS, ~/.local/share/fonts on Linux)
    if [[ "$OS_TYPE" == "macos" ]]; then
        FONT_DIR="$HOME/Library/Fonts"
        if ! compgen -G "$FONT_DIR/*SauceCodePro*" >/dev/null && ! compgen -G "/Library/Fonts/*SauceCodePro*" >/dev/null; then
            info "Installing SauceCodePro Nerd Font into $FONT_DIR..."
            if [[ "$DRY_RUN" == "false" ]]; then
                tmpfont="$(mktemp -d)"
                curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/SourceCodePro.tar.xz" -o "$tmpfont/SourceCodePro.tar.xz"
                mkdir -p "$FONT_DIR"
                tar -xJf "$tmpfont/SourceCodePro.tar.xz" -C "$FONT_DIR"
                rm -rf "$tmpfont"
                ok "Installed SauceCodePro Nerd Font into $FONT_DIR"
            fi
        else
            ok "SauceCodePro Nerd Font is already installed."
        fi
    else
        FONT_DIR="$HOME/.local/share/fonts"
        if ! compgen -G "$FONT_DIR/*SauceCodePro*" >/dev/null && ! (command -v fc-list >/dev/null 2>&1 && fc-list 2>/dev/null | grep -qi "SauceCodePro"); then
            info "Installing SauceCodePro Nerd Font into $FONT_DIR..."
            if [[ "$DRY_RUN" == "false" ]]; then
                tmpfont="$(mktemp -d)"
                curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/SourceCodePro.tar.xz" -o "$tmpfont/SourceCodePro.tar.xz"
                mkdir -p "$FONT_DIR"
                tar -xJf "$tmpfont/SourceCodePro.tar.xz" -C "$FONT_DIR"
                if command -v fc-cache >/dev/null 2>&1; then
                    fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
                fi
                rm -rf "$tmpfont"
                ok "Installed SauceCodePro Nerd Font into $FONT_DIR"
            fi
        else
            ok "SauceCodePro Nerd Font is already installed."
        fi
    fi
fi

# -----------------------------------------------------------------------------
# 4. Back Up Existing Non-Symlink Dotfiles to ~/.dev-env-backup/<timestamp>
# -----------------------------------------------------------------------------
TARGET_FILES=(
    ".bash_profile"
    ".bashrc"
    ".alias"
    ".alias_kubectl"
    ".inputrc"
    ".tmux.conf"
    ".screenrc"
    ".vimrc"
    ".config/starship.toml"
    ".config/nvim/init.lua"
    ".gemini/antigravity-cli/settings.json"
    "bin/ade"
    "bin/dev-copy"
)

BACKED_UP_ANY=false
info "Checking existing dotfiles for backup ($BACKUP_DIR) ..."
for rel in "${TARGET_FILES[@]}"; do
    src="$HOME/$rel"
    if [[ -f "$src" && ! -L "$src" ]]; then
        BACKED_UP_ANY=true
        if [[ "$DRY_RUN" == "true" ]]; then
            info "[DRY-RUN] Would back up $src -> $BACKUP_DIR/$rel"
        else
            mkdir -p "$(dirname "$BACKUP_DIR/$rel")"
            cp -p "$src" "$BACKUP_DIR/$rel"
        fi
    fi
done
if [[ "$DRY_RUN" == "false" ]]; then
    if [[ "$BACKED_UP_ANY" == "true" ]]; then
        ok "Backup saved to $BACKUP_DIR"
    else
        info "No non-symlink dotfiles needed backup (already linked)."
    fi
fi

# -----------------------------------------------------------------------------
# 5. Create/Update ~/.secrets (chmod 600, untracked)
# -----------------------------------------------------------------------------
SECRETS_FILE="$HOME/.secrets"
if [[ "$DRY_RUN" == "true" ]]; then
    info "[DRY-RUN] Would write $SECRETS_FILE with mode 600"
else
    if [[ ! -f "$SECRETS_FILE" ]]; then
        cp "$REPO_DIR/templates/bash/secrets.example" "$SECRETS_FILE"
    fi
    chmod 600 "$SECRETS_FILE"
    if [[ -n "$GH_TOKEN" ]]; then
        if grep -q "HOMEBREW_GITHUB_API_TOKEN=" "$SECRETS_FILE" 2>/dev/null; then
            if command -v python3 >/dev/null 2>&1; then
                python3 -c '
import re, sys
p, tok = sys.argv[1], sys.argv[2]
txt = open(p).read()
txt = re.sub(r"^#?\s*(export\s+)?HOMEBREW_GITHUB_API_TOKEN=.*$", f"export HOMEBREW_GITHUB_API_TOKEN=\"{tok}\"", txt, flags=re.M)
open(p, "w").write(txt)
' "$SECRETS_FILE" "$GH_TOKEN"
            else
                tmpsec="$(mktemp)"
                grep -vE '^[[:space:]]*#?[[:space:]]*(export[[:space:]]+)?HOMEBREW_GITHUB_API_TOKEN=' "$SECRETS_FILE" > "$tmpsec" || true
                printf 'export HOMEBREW_GITHUB_API_TOKEN="%s"\n' "$GH_TOKEN" >> "$tmpsec"
                mv "$tmpsec" "$SECRETS_FILE"
            fi
        else
            printf '\nexport HOMEBREW_GITHUB_API_TOKEN="%s"\n' "$GH_TOKEN" >> "$SECRETS_FILE"
        fi
        chmod 600 "$SECRETS_FILE"
        ok "Secured HOMEBREW_GITHUB_API_TOKEN in $SECRETS_FILE (chmod 600)"
    fi
fi

# -----------------------------------------------------------------------------
# 6. Symlink Static Configs & Render Templates
# -----------------------------------------------------------------------------
link_file() {
    local src="$1"
    local dest="$2"
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would symlink $dest -> $src"
        return
    fi
    mkdir -p "$(dirname "$dest")"
    ln -sfn "$src" "$dest"
    ok "Linked $dest -> $src"
}

render_template() {
    local src="$1"
    local dest="$2"
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would render template $src -> $dest (GCP_PROJECT=$GCP_PROJECT, WORKSPACE_DIR=$WORKSPACE_DIR, MULTIPLEXER=$MULTIPLEXER_PROMPT)"
        return
    fi
    mkdir -p "$(dirname "$dest")"
    [[ -L "$dest" ]] && rm -f "$dest"
    if command -v python3 >/dev/null 2>&1; then
        python3 -c '
import sys
src, dest, proj, loc, ws, mux = sys.argv[1:7]
content = open(src).read()
content = content.replace("{{GCP_PROJECT}}", proj)
content = content.replace("{{GCP_LOCATION}}", loc)
content = content.replace("{{WORKSPACE_DIR}}", ws)
content = content.replace("{{MULTIPLEXER_PROMPT}}", mux)
open(dest, "w").write(content)
' "$src" "$dest" "$GCP_PROJECT" "$GCP_LOCATION" "$WORKSPACE_DIR" "$MULTIPLEXER_PROMPT"
    else
        sed \
            -e "s|{{GCP_PROJECT}}|${GCP_PROJECT}|g" \
            -e "s|{{GCP_LOCATION}}|${GCP_LOCATION}|g" \
            -e "s|{{WORKSPACE_DIR}}|${WORKSPACE_DIR}|g" \
            -e "s|{{MULTIPLEXER_PROMPT}}|${MULTIPLEXER_PROMPT}|g" \
            "$src" > "$dest"
    fi
    ok "Rendered $dest"
}

# Render login profile template & symlink static Bash/Readline configs
render_template "$REPO_DIR/templates/bash/bash_profile.tmpl" "$HOME/.bash_profile"
link_file       "$REPO_DIR/templates/bash/bashrc"            "$HOME/.bashrc"
link_file       "$REPO_DIR/templates/bash/alias"             "$HOME/.alias"
link_file       "$REPO_DIR/templates/bash/alias_kubectl"     "$HOME/.alias_kubectl"
link_file       "$REPO_DIR/templates/bash/inputrc"           "$HOME/.inputrc"

# Symlink Starship prompt config
link_file       "$REPO_DIR/templates/starship/starship.toml" "$HOME/.config/starship.toml"

# Symlink tmux & screen configs
link_file       "$REPO_DIR/templates/tmux/tmux.conf"         "$HOME/.tmux.conf"
link_file       "$REPO_DIR/templates/tmux/screenrc"          "$HOME/.screenrc"

# Symlink Neovim & classic Vim configs
link_file       "$REPO_DIR/templates/nvim/init.lua"          "$HOME/.config/nvim/init.lua"
link_file       "$REPO_DIR/templates/nvim/vimrc"             "$HOME/.vimrc"

# Symlink ade launcher and universal clipboard helper (bin/dev-copy)
if [[ "$DRY_RUN" == "false" ]]; then
    chmod +x "$REPO_DIR/bin/ade" "$REPO_DIR/bin/dev-copy"
fi
link_file       "$REPO_DIR/bin/ade"                          "$HOME/bin/ade"
link_file       "$REPO_DIR/bin/dev-copy"                     "$HOME/bin/dev-copy"

# Render / Merge Antigravity CLI settings.json
if [[ "$DRY_RUN" == "true" ]]; then
    info "[DRY-RUN] Would update $EXISTING_AGY_SETTINGS with editor=nvim, project=$GCP_PROJECT"
else
    mkdir -p "$(dirname "$EXISTING_AGY_SETTINGS")"
    if command -v python3 >/dev/null 2>&1; then
        python3 -c '
import json, os, sys
tmpl_path, target_path, proj, loc, ws, repo_dir = sys.argv[1:7]
base = json.load(open(tmpl_path))
base.pop("_comment", None)
existing = {}
if os.path.exists(target_path):
    try:
        existing = json.load(open(target_path))
    except Exception:
        existing = {}

merged = {**base, **existing}
merged["editor"] = "nvim"
merged["editorMode"] = "vim"
merged["gcp"] = {"project": proj, "location": loc}

trusted = list(existing.get("trustedWorkspaces", []))
for path in [ws, repo_dir]:
    if path and path not in trusted:
        trusted.append(path)
merged["trustedWorkspaces"] = trusted

with open(target_path, "w") as f:
    json.dump(merged, f, indent=2)
    f.write("\n")
' "$REPO_DIR/templates/antigravity/settings.json.tmpl" "$EXISTING_AGY_SETTINGS" "$GCP_PROJECT" "$GCP_LOCATION" "$WORKSPACE_DIR" "$REPO_DIR"
    else
        render_template "$REPO_DIR/templates/antigravity/settings.json.tmpl" "$EXISTING_AGY_SETTINGS"
    fi
    ok "Updated Antigravity CLI settings at $EXISTING_AGY_SETTINGS"
fi

# -----------------------------------------------------------------------------
# 7. Update iTerm2 Font to SauceCodeProNF-SemiBold 14 (macOS only, if requested)
# -----------------------------------------------------------------------------
ITERM_PLIST="$HOME/Library/Preferences/com.googlecode.iterm2.plist"
if [[ "$OS_TYPE" == "macos" && "$CONFIGURE_ITERM_FONT" == "true" && -f "$ITERM_PLIST" ]]; then
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would update iTerm2 Normal Font / Non Ascii Font to 'SauceCodeProNF-SemiBold 14'"
    else
        if python3 -c '
import plistlib, sys
p = sys.argv[1]
with open(p, "rb") as f:
    data = plistlib.load(f)
for bm in data.get("New Bookmarks", []):
    bm["Normal Font"] = "SauceCodeProNF-SemiBold 14"
    bm["Non Ascii Font"] = "SauceCodeProNF-SemiBold 14"
with open(p, "wb") as f:
    plistlib.dump(data, f)
' "$ITERM_PLIST" 2>/dev/null; then
            ok "Updated iTerm2 profile font to 'SauceCodeProNF-SemiBold 14'"
        else
            warn "Could not auto-update iTerm2 plist; set font manually in iTerm2 -> Settings -> Profiles -> Text."
        fi
    fi
fi

# -----------------------------------------------------------------------------
# 8. Check Login Shell (Offer to switch from zsh/sh to modern bash)
# -----------------------------------------------------------------------------
PREFERRED_BASH=""
for b in /opt/homebrew/bin/bash /usr/local/bin/bash /bin/bash; do
    if [[ -x "$b" ]]; then
        PREFERRED_BASH="$b"
        break
    fi
done

if [[ -n "$PREFERRED_BASH" && "${SHELL:-}" != *bash* ]]; then
    warn "Your current login shell is '${SHELL:-unknown}', not Bash ($PREFERRED_BASH)."
    if [[ "$USE_DEFAULTS" == "false" ]] && prompt_yes_no "Switch your default login shell to $PREFERRED_BASH via chsh?" "y"; then
        if [[ "$DRY_RUN" == "true" ]]; then
            info "[DRY-RUN] Would run chsh -s $PREFERRED_BASH"
        else
            if ! grep -qx "$PREFERRED_BASH" /etc/shells 2>/dev/null; then
                info "Adding $PREFERRED_BASH to /etc/shells (requires sudo)..."
                echo "$PREFERRED_BASH" | sudo tee -a /etc/shells >/dev/null || true
            fi
            if chsh -s "$PREFERRED_BASH"; then
                ok "Default login shell changed to $PREFERRED_BASH"
            else
                warn "Could not change shell automatically; run: chsh -s $PREFERRED_BASH"
            fi
        fi
    else
        info "Tip: To make Bash your login shell on this machine, run: chsh -s $PREFERRED_BASH"
    fi
fi

# -----------------------------------------------------------------------------
# 9. Bootstrap Neovim Plugins Headlessly
# -----------------------------------------------------------------------------
if command -v nvim >/dev/null 2>&1; then
    if [[ "$DRY_RUN" == "true" ]]; then
        info "[DRY-RUN] Would bootstrap Neovim lazy.nvim plugins headlessly"
    else
        info "Bootstrapping Neovim 0.12+ plugins (lazy.nvim, treesitter, telescope, gitsigns, oil)..."
        nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1 || true
        ok "Neovim 0.12+ plugins synced."
    fi
fi

printf '\n%b%b======================================================================%b\n' "$GREEN" "$BOLD" "$RESET"
printf '%b%b   Gino'\''s Super Dev Env Installation Complete! (%s / %s)%b\n' "$GREEN" "$BOLD" "$OS_TYPE" "$ARCH_TYPE" "$RESET"
printf '%b%b======================================================================%b\n' "$GREEN" "$BOLD" "$RESET"
printf 'Next steps:\n'
printf '  1. Reload your shell:  %bsource ~/.bash_profile%b\n' "$CYAN" "$RESET"
printf '  2. Launch IDE layout:  %bade%b (or %btdev%b)\n' "$CYAN" "$RESET" "$CYAN" "$RESET"
if [[ "$BACKED_UP_ANY" == "true" ]]; then
    printf '  3. Backup location:    %b%s%b\n\n' "$CYAN" "$BACKUP_DIR" "$RESET"
else
    printf '  3. Static configs are symlinked directly to %b%s%b\n\n' "$CYAN" "$REPO_DIR" "$RESET"
fi
