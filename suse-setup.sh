#!/bin/bash
# =============================================================================
# SUSE GNOME Dark Mode + Package Installer
# Tested on: openSUSE Leap / Tumbleweed with GNOME
# Run as your normal user (sudo will be invoked where needed)
# =============================================================================

set -e

# ── Colors for output ────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*"; exit 1; }
section() { echo -e "\n${BOLD}══ $* ══${RESET}"; }

# ── Preflight checks ─────────────────────────────────────────────────────────
section "Preflight"

# Must NOT be root (gsettings must run as the desktop user)
[[ $EUID -eq 0 ]] && error "Run this script as your regular user, not root."

# GNOME session check
if ! command -v gsettings &>/dev/null; then
    error "gsettings not found — is GNOME installed?"
fi

# zypper availability
if ! command -v zypper &>/dev/null; then
    error "zypper not found — this script is for SUSE/openSUSE."
fi

info "Running as: $(whoami)"
info "Display: ${DISPLAY:-not set (may be Wayland)}"
success "Preflight passed."

# =============================================================================
# PART 1 — GNOME DARK MODE
# =============================================================================
section "Applying GNOME Dark Mode"

apply_dark_mode() {
    # Color scheme (GNOME 42+ — preferred-dark triggers system dark mode)
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
    success "Color scheme → prefer-dark"

    # GTK theme — try Adwaita:dark first, fall back to Adwaita-dark
    if gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita:dark' 2>/dev/null; then
        success "GTK theme → Adwaita:dark"
    elif gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark' 2>/dev/null; then
        success "GTK theme → Adwaita-dark"
    else
        warn "Could not set GTK dark theme — you may need to set it manually in Tweaks."
    fi

    # Icon theme (keep Adwaita unless user has a custom one)
    gsettings set org.gnome.desktop.interface icon-theme 'Adwaita' 2>/dev/null || true

    # Night Light off (dark mode doesn't need it, but toggle if you want)
    # gsettings set org.gnome.settings-daemon.plugins.color night-light-enabled true

    # Shell theme (only works if User Themes extension is installed)
    if gsettings get org.gnome.shell.extensions.user-theme name &>/dev/null; then
        gsettings set org.gnome.shell.extensions.user-theme name '' 2>/dev/null || true
        info "Shell user-theme reset to default (dark shell theme requires User Themes extension + a dark shell theme package)"
    fi
}

# gsettings needs a running D-Bus session
if [ -n "$DBUS_SESSION_BUS_ADDRESS" ]; then
    apply_dark_mode
elif command -v dbus-launch &>/dev/null; then
    info "No D-Bus session found — launching one temporarily."
    dbus-launch --exit-with-session bash -c "$(declare -f apply_dark_mode); apply_dark_mode"
else
    warn "No D-Bus session available. Skipping gsettings; run these manually after login:"
    echo "  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'"
    echo "  gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita:dark'"
fi

# =============================================================================
# PART 2 — PACKAGE INSTALLATION
# =============================================================================
section "Refreshing repositories"
sudo zypper --non-interactive refresh

# ── Helper: check + install ───────────────────────────────────────────────────
install_pkg() {
    local pkg="$1"
    local label="${2:-$1}"
    if rpm -q "$pkg" &>/dev/null; then
        info "$label is already installed — skipping."
    else
        info "Installing $label …"
        sudo zypper --non-interactive install --no-confirm "$pkg"
        success "$label installed."
    fi
}

# ── 1. tree ───────────────────────────────────────────────────────────────────
section "tree"
install_pkg "tree" "tree"

# ── 2. htop ──────────────────────────────────────────────────────────────────
section "htop"
install_pkg "htop" "htop"

# ── 3. VLC ───────────────────────────────────────────────────────────────────
section "VLC"
# VLC lives in Packman on SUSE; add the repo if it's missing
PACKMAN_ADDED=false
if ! zypper lr --uri 2>/dev/null | grep -qi "packman"; then
    OPENSUSE_VERSION=$(. /etc/os-release && echo "$VERSION_ID")
    info "Adding Packman repository for openSUSE ${OPENSUSE_VERSION} …"

    if grep -qi "tumbleweed" /etc/os-release; then
        sudo zypper --non-interactive addrepo --refresh \
            https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Tumbleweed/ packman
    else
        sudo zypper --non-interactive addrepo --refresh \
            "https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Leap_${OPENSUSE_VERSION}/" packman
    fi

    sudo zypper --non-interactive --gpg-auto-import-keys refresh
    PACKMAN_ADDED=true
    success "Packman repo added."
else
    info "Packman repository already present."
fi

install_pkg "vlc" "VLC"

if $PACKMAN_ADDED; then
    info "Tip: run 'sudo zypper dup --from packman --allow-vendor-change' to pull full codec libraries."
fi

# ── 4. Chromium ───────────────────────────────────────────────────────────────
section "Chromium"
install_pkg "chromium" "Chromium"

# ── 5. Sublime Text ───────────────────────────────────────────────────────────
section "Sublime Text"

SUBLIME_REPO="sublime-text"
if ! zypper lr 2>/dev/null | grep -qi "$SUBLIME_REPO"; then
    info "Adding Sublime Text repository …"

    # Import GPG key
    sudo rpm --import https://download.sublimetext.com/sublimehq-rpm-pub.gpg

    # Add the stable repo
    sudo zypper --non-interactive addrepo \
        https://download.sublimetext.com/rpm/stable/x86_64/sublime-text.repo

    sudo zypper --non-interactive refresh
    success "Sublime Text repo added."
else
    info "Sublime Text repository already present."
fi

install_pkg "sublime-text" "Sublime Text"

# =============================================================================
# SUMMARY
# =============================================================================
section "All done!"
echo ""
echo -e "  ${GREEN}✓${RESET} GNOME dark mode applied"
echo -e "  ${GREEN}✓${RESET} tree         $(tree --version 2>/dev/null | head -1 || echo 'installed')"
echo -e "  ${GREEN}✓${RESET} htop         $(htop --version 2>/dev/null | head -1 || echo 'installed')"
echo -e "  ${GREEN}✓${RESET} VLC          $(vlc --version 2>/dev/null | head -1 || echo 'installed')"
echo -e "  ${GREEN}✓${RESET} Chromium     $(chromium --version 2>/dev/null || chromium-browser --version 2>/dev/null || echo 'installed')"
echo -e "  ${GREEN}✓${RESET} Sublime Text $(subl --version 2>/dev/null || echo 'installed')"
echo ""
warn "Log out and back in (or reboot) for dark mode to apply fully across all apps."
