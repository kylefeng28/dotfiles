#!/usr/bin/env bash
# Arch Linux setup: installs packages, enables systemd units, writes system config.
# Idempotent: safe to re-run.
#
# Usage: ./setup_arch_linux.sh [-n] [group ...]
#   -n        dry run (print what would happen)
#   group     any key of GROUP_PACKAGES below (default: $GROUPS_DEFAULT)
#
# Group registry: each group maps to a package list (GROUP_PACKAGES) and a service list (GROUP_SERVICES).
# Groups listed in AUR_GROUPS install from the AUR via paru/yay instead of pacman.
#
# Per-host overrides: create hosts/<hostname>/setup.sh. It is sourced after the
# defaults below, so it can append to any array or change any variable, e.g.:
#   GROUPS_DEFAULT+=(wm)
#   GROUP_PACKAGES[base]+=" brightnessctl"
#   GROUP_SERVICES[desktop]+=" foo.service"
#   GROUP_PACKAGES[aur]+=" spotify"
#   AUR_GROUPS+=(myaurgroup) # make another group AUR-installed
#   GROUP_PACKAGES[myaurgroup]+=" someaurpackage"
#   AUTOLOGIN=false
#   SERVICES_NO_NOW["gdm.service"]=1
#   host_setup() { echo "extra host-specific steps (runs last)"; }

set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST="${HOSTNAME:-$(hostname)}"
DRY_RUN=false

# ----------------------------------------------------------------- defaults
GROUPS_DEFAULT=(base dev desktop aur)
AUR_GROUPS=(aur)

# Packages: group -> space-separated package list (groups may overlap; pacman dedups via --needed)
declare -A GROUP_PACKAGES=()
GROUP_PACKAGES[base]="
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
"

GROUP_PACKAGES[dev]="
  git
  base-devel
  # cmake
  glab # gitlab cli
  github-cli
"

GROUP_PACKAGES[desktop]="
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
"

# AUR-only packages; installed with paru/yay (see AUR_GROUPS above)
GROUP_PACKAGES[aur]="
  brave-bin
"

# Services: group -> space-separated systemd units
# Enabled with `systemctl enable --now`
declare -A GROUP_SERVICES=(
  [base]="sshd.service tailscaled.service"
  [desktop]="sddm.service"
)

# Units that are enabled WITHOUT --now, because starting them immediately
# would kill the current session (display managers, compositors, ...)
declare -A SERVICES_NO_NOW=(
  ["sddm.service"]=1
)

# SDDM autologin + KDE lock-on-start (desktop group)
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

# write_root_file <path> <content>: only touches the file if content differs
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

# group_selected <group>: true if <group> is among the selected groups
group_selected() {
  local g
  for g in "${SELECTED[@]}"; do [[ "$g" == "$1" ]] && return 0; done
  return 1
}

# group_words <group> <assoc-array>: echo the group's list, one word per line
# (inline and whole-line comments stripped); pass the array by name
group_words() {
  local -n __map=$2
  local words="${__map[$1]:-}"
  # drop comments, then one word per line
  printf '%s\n' "$words" | sed -e 's/#.*//' | tr -s '[:space:]' '\n'
}

# is_aur_group <group>: true if the group's packages install via the AUR helper
is_aur_group() {
  local g
  for g in "${AUR_GROUPS[@]}"; do [[ "$g" == "$1" ]] && return 0; done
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
  local group pkg
  for group in "${SELECTED[@]}"; do
    local list=()
    while read -r pkg; do
      [[ -n "$pkg" ]] && list+=("$pkg")
    done < <(group_words "$group" GROUP_PACKAGES)
    ((${#list[@]})) || continue

    if is_aur_group "$group"; then
      local helper
      helper="$(aur_helper)"
      if [[ -n "$helper" ]]; then
        log "aur ($(basename "$helper")) [${group}]: ${list[*]}"
        run "$helper" -S --needed --noconfirm "${list[@]}"
      else
        echo "skipping AUR group '$group' (no paru/yay): ${list[*]}"
      fi
    else
      pkgs+=("${list[@]}")
    fi
  done

  if ((${#pkgs[@]})); then
    log "pacman: ${pkgs[*]}"
    run sudo pacman -S --needed --noconfirm "${pkgs[@]}"
  fi
}

configure_desktop() {
  group_selected desktop || return 0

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
  local group unit
  for group in "${SELECTED[@]}"; do
    while read -r unit; do
      [[ -z "$unit" ]] && continue
      if [[ -v SERVICES_NO_NOW["$unit"] ]]; then
        log "enable $unit (skipping --now)"
        run sudo systemctl enable "$unit"
      else
        log "enable $unit (--now)"
        run sudo systemctl enable --now "$unit"
      fi
    done < <(group_words "$group" GROUP_SERVICES)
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

# Validate selection against the registry
for g in "${SELECTED[@]}"; do
  if [[ -z "${GROUP_PACKAGES[$g]+x}" ]]; then
    echo "unknown group: $g" >&2
    echo "known groups: ${!GROUP_PACKAGES[*]}" >&2
    exit 1
  fi
done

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
