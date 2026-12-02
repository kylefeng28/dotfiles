#!/usr/bin/env bash
# Arch Linux setup: installs packages, enables systemd units, writes system config.
# Idempotent: safe to re-run.
#
# Usage: ./setup_arch_linux.sh [-n] [group ...]
#   -n        dry run (print what would happen)
#   group     any of: base dev desktop    (default: $GROUPS_DEFAULT below)
#
# Per-host overrides: create hosts/<hostname>/setup.sh. It is sourced after the
# defaults below, so it can append to any array or change any variable, e.g.:
#   GROUPS_DEFAULT+=(wm)
#   PACKAGES+=(brightnessctl)
#   AUR_PACKAGES+=(spotify)
#   SERVICES+=(bluetooth.service)
#   AUTOLOGIN=false
#   host_setup() { echo "extra host-specific steps (runs last)"; }

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST="${HOSTNAME:-$(hostname)}"
DRY_RUN=false

# ----------------------------------------------------------------- defaults
GROUPS_DEFAULT=(base dev desktop)

PACKAGES=(           # group: base
  fish
  jq
  neovim
  the_silver_searcher # ag
  tmux
  wget
  atuin
  openssh
  tailscale
  kitty
)

DEV_PACKAGES=(       # group: dev
  git
  base-devel
  # cmake
  glab # gitlab cli
  github-cli
)

DESKTOP_PACKAGES=(        # group: desktop
  sddm
  krdp

  # hyprland # Wayland dynamic tiling compositor
  # xdg-desktop-portal-hyprland hyprpolkitagent
  # niri # Wayland scrollable-tiling compositor
  # mako # notifications (alternative: dunst)

  # quickshell # desktop widgets
  # fuzzel # app launcher and fuzzy finder (like rofi and dmenu)

  polkit-kde-agent
  awww # wallpaper (formerly swww)
  # flatpak
  kwallet-pam ksshaskpass # KDE wallet / keychain
  fcitx5-qt fcitx5-configtool # Input Method (IME) framework
  fcitx5-rime fcitx5-chinese-addons librime-data # Chinese IME
  fcitx5-mozc # Japanese IME
)

# Installed with yay/paru if one is available (applies to every group).
AUR_PACKAGES=(
  # herdr
  brave-bin
)

# Enabled with `systemctl enable --now` (applies to every group).
SERVICES=(
  sshd.service
  tailscaled.service
)

# Services only enabled when the desktop group is selected.
DESKTOP_SERVICES=(
  sddm.service
)

# SDDM autologin + KDE lock-on-start (desktop group).
AUTOLOGIN=true
AUTOLOGIN_USER="${SUDO_USER:-${USER:-$(logname)}}"
AUTOLOGIN_SESSION=plasma

# ---------------------------------------------------------------- host file
HOST_FILE="$DOTFILES/hosts/$HOST/setup.sh"
# shellcheck disable=SC1090
[[ -f "$HOST_FILE" ]] && source "$HOST_FILE"

# ------------------------------------------------------------------ helpers
log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
run() {
  if $DRY_RUN; then printf '[dry-run] %s\n' "$*"; else "$@"; fi
}

# write_root_file <path> <content>: only touches the file if content differs.
write_root_file() {
  local path="$1" content="$2"
  if [[ -f "$path" ]] && [[ "$(cat "$path" 2>/dev/null)" == "$content" ]]; then
    echo "up to date: $path"
    return
  fi
  log "writing $path"
  if $DRY_RUN; then
    printf '[dry-run] write %s:\n%s\n' "$path" "$content"
    return
  fi
  sudo mkdir -p "$(dirname "$path")"
  printf '%s\n' "$content" | sudo tee "$path" >/dev/null
}

aur_helper() {
  command -v paru || command -v yay || true
}

in_groups() {
  local g
  for g in "${SELECTED[@]}"; do [[ "$g" == "$1" ]] && return 0; done
  return 1
}

configure_sudo() {
  TARGET=/etc/sudoers.d/00-pwfeedback
  write_root_file "$TARGET" "# Show asterisks
Defaults pwfeedback"
  if ! $DRY_RUN; then
    sudo visudo -csf "$TARGET"
    sudo chmod 0440 "$TARGET"
    sudo visudo -c
  fi
}

# ------------------------------------------------------------------- steps
install_packages() {
  local pkgs=()
  in_groups base && pkgs+=("${PACKAGES[@]}")
  in_groups dev && pkgs+=("${DEV_PACKAGES[@]}")
  in_groups desktop && pkgs+=("${DESKTOP_PACKAGES[@]}")

  if ((${#pkgs[@]})); then
    log "pacman: ${pkgs[*]}"
    run sudo pacman -S --needed --noconfirm "${pkgs[@]}"
  fi

  if ((${#AUR_PACKAGES[@]})); then
    local helper
    helper="$(aur_helper)"
    if [[ -n "$helper" ]]; then
      log "aur ($(basename "$helper")): ${AUR_PACKAGES[*]}"
      run "$helper" -S --needed --noconfirm "${AUR_PACKAGES[@]}"
    else
      echo "skipping AUR packages (no paru/yay): ${AUR_PACKAGES[*]}"
    fi
  fi
}

configure_desktop() {
  in_groups desktop || return 0

  if $AUTOLOGIN; then
    # https://wiki.archlinux.org/title/SDDM#Autologin
    write_root_file /etc/sddm.conf.d/10-autologin.conf "[Autologin]
User=$AUTOLOGIN_USER
Session=$AUTOLOGIN_SESSION"

    # https://wiki.archlinux.org/title/KDE#Lock_screen
    write_root_file /etc/xdg/kscreenlockerrc "[Daemon]
LockOnStart=true"
  fi
}

enable_services() {
  local units=("${SERVICES[@]}")
  in_groups desktop && units+=("${DESKTOP_SERVICES[@]}")
  local unit
  for unit in "${units[@]}"; do
    log "enable $unit"
    # Note: enabling a display manager with --now would kill the current session.
    if [[ "$unit" == sddm.service ]]; then
      run sudo systemctl enable "$unit"
    else
      run sudo systemctl enable --now "$unit"
    fi
  done
}

# -------------------------------------------------------------------- main
while getopts ":nh" opt; do
  case "$opt" in
    n) DRY_RUN=true ;;
    h | *) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  esac
done
shift $((OPTIND - 1))

SELECTED=("$@")
((${#SELECTED[@]})) || SELECTED=("${GROUPS_DEFAULT[@]}")

log "host=$HOST groups=${SELECTED[*]} dry_run=$DRY_RUN"
[[ -f "$HOST_FILE" ]] && log "loaded $HOST_FILE"

configure_sudo
install_packages
configure_desktop
enable_services
if declare -F host_setup >/dev/null; then
  log "host_setup"
  host_setup
fi
log "done"
