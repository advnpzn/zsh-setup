#!/usr/bin/env bash
# =============================================================================
# setup-zsh.sh — Oh My Zsh (zinit + starship) automated setup
# Supports: Ubuntu, Debian, Fedora, Arch Linux
# Auto-detects Ghostty and applies its config if found
# =============================================================================
# Source: https://gist.github.com/n1snt/2cccc8aa5f7b645a7628d3512c70deb6
# =============================================================================

set -euo pipefail

# ── Colours ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }

# ── Distro detection ─────────────────────────────────────────────────────────
detect_distro() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        DISTRO_ID="${ID:-unknown}"
        DISTRO_ID_LIKE="${ID_LIKE:-}"
    else
        error "Cannot detect distro: /etc/os-release not found."
    fi

    case "$DISTRO_ID" in
        ubuntu|debian)        PKG_MANAGER="apt";    INSTALL_CMD="sudo apt-get install -y"; UPDATE_CMD="sudo apt-get update -qq" ;;
        fedora)               PKG_MANAGER="dnf";    INSTALL_CMD="sudo dnf install -y";     UPDATE_CMD="" ;;
        arch|manjaro|endeavouros) PKG_MANAGER="pacman"; INSTALL_CMD="sudo pacman -S --noconfirm"; UPDATE_CMD="sudo pacman -Sy" ;;
        *)
            # Fallback via ID_LIKE
            if [[ "$DISTRO_ID_LIKE" == *"debian"* || "$DISTRO_ID_LIKE" == *"ubuntu"* ]]; then
                PKG_MANAGER="apt"; INSTALL_CMD="sudo apt-get install -y"; UPDATE_CMD="sudo apt-get update -qq"
            elif [[ "$DISTRO_ID_LIKE" == *"arch"* ]]; then
                PKG_MANAGER="pacman"; INSTALL_CMD="sudo pacman -S --noconfirm"; UPDATE_CMD="sudo pacman -Sy"
            else
                error "Unsupported distro: $DISTRO_ID. Supported: Ubuntu, Debian, Fedora, Arch."
            fi
            ;;
    esac

    info "Detected distro: ${BOLD}${DISTRO_ID}${RESET} (package manager: ${PKG_MANAGER})"
}

# ── Ghostty detection ─────────────────────────────────────────────────────────
detect_ghostty() {
    USING_GHOSTTY=false

    # Check if we're running inside Ghostty right now
    if [[ "${TERM_PROGRAM:-}" == "ghostty" || "${GHOSTTY_RESOURCES_DIR:-}" != "" ]]; then
        USING_GHOSTTY=true
        return
    fi

    # Check if ghostty binary is installed
    if command -v ghostty &>/dev/null; then
        USING_GHOSTTY=true
        return
    fi

    # Check common Ghostty config paths
    local ghostty_paths=(
        "$HOME/.config/ghostty/config"
        "$HOME/Library/Application Support/com.mitchellh.ghostty/config"
    )
    for p in "${ghostty_paths[@]}"; do
        if [[ -f "$p" ]]; then
            USING_GHOSTTY=true
            return
        fi
    done
}

# ── Install zsh, curl, git ───────────────────────────────────────────
install_prerequisites() {
    info "Installing prerequisites (zsh, curl, git) …"

    [[ -n "$UPDATE_CMD" ]] && eval "$UPDATE_CMD"

    case "$PKG_MANAGER" in
        apt)    $INSTALL_CMD zsh curl git ;;
        dnf)    $INSTALL_CMD zsh curl git ;;
        pacman) $INSTALL_CMD zsh curl git ;;
    esac

    success "Prerequisites installed."
}

# ── Set zsh as default shell ─────────────────────────────────────────
set_default_shell() {
    local zsh_path
    zsh_path="$(which zsh)"

    if [[ "$SHELL" == "$zsh_path" ]]; then
        success "Zsh is already the default shell."
        return
    fi

    info "Setting zsh as default shell …"
    # Add to /etc/shells if missing
    if ! grep -qxF "$zsh_path" /etc/shells; then
        echo "$zsh_path" | sudo tee -a /etc/shells > /dev/null
    fi
    chsh -s "$zsh_path"
    success "Default shell set to zsh (takes effect on next login)."
}

# ── Install zinit ────────────────────────────────────────────────────
install_zinit() {
    local zinit_dir="$HOME/.local/share/zinit/zinit.git"

    if [[ -d "$zinit_dir" ]]; then
        success "Zinit already installed — skipping."
        return
    fi

    info "Installing Zinit …"
    # Run non-interactively (NO_INPUT suppresses the post-install zsh reload prompt)
    NO_INPUT=1 bash -c "$(curl -fsSL https://raw.githubusercontent.com/zdharma-continuum/zinit/HEAD/scripts/install.sh)"
    success "Zinit installed."
}

# ── Install Starship ─────────────────────────────────────────────────
install_starship() {
    if command -v starship &>/dev/null; then
        success "Starship already installed — skipping."
        return
    fi

    info "Installing Starship prompt …"
    curl -sS https://starship.rs/install.sh | sh -s -- --yes
    success "Starship installed."
}

# ── Write .zshrc ─────────────────────────────────────────────────────
write_zshrc() {
    local zshrc="$HOME/.zshrc"

    if [[ -f "$zshrc" ]]; then
        local backup="${zshrc}.bak.$(date +%Y%m%d%H%M%S)"
        warn "Existing .zshrc found — backing up to ${backup}"
        cp "$zshrc" "$backup"
    fi

    info "Writing ~/.zshrc …"
    cat > "$zshrc" << 'ZSHRC'
# Zinit
export ZINIT_HOME="$HOME/.local/share/zinit/zinit.git"
source $ZINIT_HOME/zinit.zsh

# Starship prompt
eval "$(starship init zsh)"
export STARSHIP_LOG=error

# Autocomplete settings
zstyle ':autocomplete:*' verbose no

# Must load first
zinit light marlonrichert/zsh-autocomplete

# Async plugins
zinit ice wait lucid
zinit light zsh-users/zsh-autosuggestions

zinit ice wait lucid
zinit light zsh-users/zsh-syntax-highlighting

# History
HISTSIZE=2000
SAVEHIST=2000
setopt HIST_IGNORE_ALL_DUPS
setopt SHARE_HISTORY

# Lazy NVM
export NVM_DIR="$HOME/.nvm"

load-nvm() {
  unset -f node npm npx nvm
  source "$NVM_DIR/nvm.sh"
}

for cmd in node npm npx nvm; do
  eval "$cmd() { load-nvm; $cmd \"\$@\" }"
done

# Completion cache
autoload -Uz compinit
compinit -C

# Compile zshrc
if [[ ! -f ~/.zshrc.zwc || ~/.zshrc -nt ~/.zshrc.zwc ]]; then
  zcompile ~/.zshrc
fi
ZSHRC

    success "~/.zshrc written."
}

# ──  Write starship.toml ───────────────────────────────────────────────
write_starship_config() {
    local config_dir="$HOME/.config"
    local toml="$config_dir/starship.toml"

    mkdir -p "$config_dir"

    if [[ -f "$toml" ]]; then
        local backup="${toml}.bak.$(date +%Y%m%d%H%M%S)"
        warn "Existing starship.toml found — backing up to ${backup}"
        cp "$toml" "$backup"
    fi

    info "Writing ~/.config/starship.toml …"
    cat > "$toml" << 'TOML'
# No blank line before prompt
add_newline = false

# Simple prompt layout
format = """
$directory\
$git_branch\
$git_status\
$character
"""

# Directory
[directory]
style = "cyan blue"
truncation_length = 3
truncate_to_repo = true

# Git status (very minimal)
[git_status]
style = "red"
format = '[$all_status$ahead_behind]($style) '

# Prompt symbol
[character]
success_symbol = "[❯](green)"
error_symbol = "[❯](red)"

# Disabled modules
[package]
disabled = true

[nodejs]
disabled = true

[aws]
disabled = true

[gcloud]
disabled = true

[battery]
disabled = true

[time]
disabled = true
TOML

    success "~/.config/starship.toml written."
}

# ── (optional): Ghostty config ─────────────────────────────────────────
write_ghostty_config() {
    # Determine config path (Linux vs macOS)
    local ghostty_config_dir
    if [[ "$(uname)" == "Darwin" ]]; then
        ghostty_config_dir="$HOME/Library/Application Support/com.mitchellh.ghostty"
    else
        ghostty_config_dir="$HOME/.config/ghostty"
    fi

    local ghostty_config="$ghostty_config_dir/config"
    mkdir -p "$ghostty_config_dir"

    if [[ -f "$ghostty_config" ]]; then
        local backup="${ghostty_config}.bak.$(date +%Y%m%d%H%M%S)"
        warn "Existing Ghostty config found — backing up to ${backup}"
        cp "$ghostty_config" "$backup"
    fi

    info "Writing Ghostty config to ${ghostty_config} …"
    cat > "$ghostty_config" << 'GHOSTTY'
window-padding-x = 1
window-padding-y = 1
copy-on-select = clipboard
window-theme = dark
clipboard-read = allow

theme = Brogrammer
background = #131313
foreground = #d6dbe5
selection-background = #1f1f1f
selection-foreground = #d6dbe5
cursor-color = #b9b9b9
cursor-text = #101010
palette = 0=#1f1f1f
palette = 1=#f81118
palette = 2=#2dc55e
palette = 3=#ecba0f
palette = 4=#2a84d2
palette = 5=#4e5ab7
palette = 6=#1081d6
palette = 7=#d6dbe5
palette = 8=#d6dbe5
palette = 9=#de352e
palette = 10=#1dd361
palette = 11=#f3bd09
palette = 12=#1081d6
palette = 13=#5350b9
palette = 14=#0f7ddb
palette = 15=#ffffff
GHOSTTY

    success "Ghostty config written."
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
    echo ""
    echo -e "${BOLD}╔══════════════════════════════════════════╗${RESET}"
    echo -e "${BOLD}║      Zsh + Zinit + Starship Setup        ║${RESET}"
    echo -e "${BOLD}╚══════════════════════════════════════════╝${RESET}"
    echo ""

    detect_distro
    detect_ghostty

    if [[ "$USING_GHOSTTY" == true ]]; then
        info "Ghostty detected — will apply Ghostty config after main setup."
    fi

    echo ""
    install_prerequisites
    set_default_shell
    install_zinit
    install_starship
    write_zshrc
    write_starship_config

    if [[ "$USING_GHOSTTY" == true ]]; then
        write_ghostty_config
    fi

    echo ""
    echo -e "${GREEN}${BOLD}✔ Setup complete!${RESET}"
    echo ""
    echo -e "  ${CYAN}Next steps:${RESET}"
    echo -e "  1. Start a new terminal session (or run ${BOLD}exec zsh${RESET}) to activate zsh."
    echo -e "  2. Zinit will auto-install plugins on first launch."
    if [[ "$USING_GHOSTTY" == true ]]; then
        echo -e "  3. Restart Ghostty to pick up the new theme."
    fi
    echo ""
}

main "$@"
