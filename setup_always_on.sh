#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
source "$(dirname "${BASH_SOURCE[0]}")/setup_helpers.sh"

# Defaults
DISABLE_LID=false
DISABLE_GUI=false
OPTIONS_SET=false
NO_PROMPT=false

usage() {
  cat <<'EOF'
Usage: ./setup_always_on.sh [OPTIONS]

Always applies:
  - Masks sleep.target, suspend.target, hibernate.target, hybrid-sleep.target
  - Writes /etc/systemd/sleep.conf.d/99-no-sleep.conf

Optional flags:
  --lid             Ignore laptop lid switch in /etc/systemd/logind.conf.d/
  --gui             Disable idle/lid sleep in installed DEs (GNOME, KDE, Cinnamon, MATE, Xfce)
  --all             Enable both --lid and --gui
  --no-prompt       Do not show interactive prompts
  -n                Dry run (print what would happen)
  -h, --help        Show this help message
EOF
}

while getopts ":nh-:" opt; do
  case "$opt" in
    -)
      case "${OPTARG}" in
        lid) DISABLE_LID=true; OPTIONS_SET=true ;;
        gui) DISABLE_GUI=true; OPTIONS_SET=true ;;
        all) DISABLE_LID=true; DISABLE_GUI=true; OPTIONS_SET=true ;;
        no-prompt) NO_PROMPT=true; ;;
        help) usage; exit 0 ;;
        *) echo "unknown option: --${OPTARG}" >&2; usage; exit 1 ;;
      esac
      ;;
    n) DRY_RUN=true ;;
    h) usage; exit 0 ;;
    *) echo "unknown option: -${OPTARG}" >&2; usage; exit 1 ;;
  esac
done
shift $((OPTIND - 1))

# Prompt for optional settings if omitted and running interactively
if [[ "$OPTIONS_SET" == false && "$NO_PROMPT" == false && -t 0 ]]; then
  if prompt_yn "Disable lid-close sleep in logind (--lid)?" "N"; then
    DISABLE_LID=true
  fi
  if prompt_yn "Disable sleep in GUI desktop environments (--gui)?" "N"; then
    DISABLE_GUI=true
  fi
fi

log "Configuration:"
log "  - Systemd targets & sleep.conf: enabled"
log "  - Ignore lid switch (--lid):    $DISABLE_LID"
log "  - GUI power settings (--gui):   $DISABLE_GUI"

if [[ "$NO_PROMPT" == false && "$DRY_RUN" == false && -t 0 ]]; then
  if ! prompt_yn "Proceed?" "Y"; then
    echo "Aborted."
    exit 0
  fi
fi

# 1. Mask systemd sleep targets
TARGETS=(sleep.target suspend.target hibernate.target hybrid-sleep.target)
NEED_MASK=false
for t in "${TARGETS[@]}"; do
  if [[ "$(systemctl is-enabled "$t" 2>/dev/null || true)" != "masked" ]]; then
    NEED_MASK=true
    break
  fi
done

if [[ "$NEED_MASK" == true ]]; then
  run sudo systemctl mask "${TARGETS[@]}"
  log "[UPDATED] Masked systemd sleep targets"
else
  log "[OK] Systemd sleep targets already masked"
fi

# 2. Configure /etc/systemd/sleep.conf.d/
SLEEP_CONF=$'[Sleep]\nAllowSuspend=no\nAllowHibernation=no\nAllowSuspendThenHibernate=no\nAllowHybridSleep=no'
write_root_file "/etc/systemd/sleep.conf.d/99-no-sleep.conf" "$SLEEP_CONF"

# 3. Optional: logind lid switch override via drop-in (avoids mutating /etc/systemd/logind.conf)
if [[ "$DISABLE_LID" == true ]]; then
  LOGIND_CONF=$'[Login]\nHandleLidSwitch=ignore\nHandleLidSwitchExternalPower=ignore\nHandleLidSwitchDocked=ignore'
  if write_root_file "/etc/systemd/logind.conf.d/99-no-lid-sleep.conf" "$LOGIND_CONF" && [[ "$_changed" == true ]]; then
    # Reload rather than restart so active GUI/Wayland sessions aren't killed
    run sudo systemctl reload-or-restart systemd-logind
    log "[UPDATED] Reloaded systemd-logind"
  fi
fi

# 4. Optional: GUI desktop environment power settings
if [[ "$DISABLE_GUI" == true ]]; then
  # 4a. System-wide dconf overrides (GNOME, Cinnamon, MATE)
  if command -v dconf >/dev/null 2>&1; then
    run sudo mkdir -p /etc/dconf/profile /etc/dconf/db/local.d

    DCONF_PROFILE=$'user-db:user\nsystem-db:local'
    DCONF_CHANGED=false

    if ! [[ -f /etc/dconf/profile/user ]]; then
      if write_root_file "/etc/dconf/profile/user" "$DCONF_PROFILE" && [[ "$_changed" == true ]]; then
        DCONF_CHANGED=true
      fi
    fi

    DCONF_SETTINGS=$'[org/gnome/settings-daemon/plugins/power]\nsleep-inactive-ac-type=\'nothing\'\nsleep-inactive-battery-type=\'nothing\'\nsleep-inactive-ac-timeout=0\nsleep-inactive-battery-timeout=0\n\n[org/cinnamon/settings-daemon/plugins/power]\nsleep-inactive-ac-type=\'nothing\'\nsleep-inactive-battery-type=\'nothing\'\nsleep-inactive-ac-timeout=0\nsleep-inactive-battery-timeout=0\n\n[org/mate/power-manager]\nsleep-computer-ac=0\nsleep-computer-battery=0'

    if write_root_file "/etc/dconf/db/local.d/99-no-sleep" "$DCONF_SETTINGS" && [[ "$_changed" == true ]]; then
      DCONF_CHANGED=true
    fi

    if [[ "$DCONF_CHANGED" == true ]]; then
      run sudo dconf update
      log "[UPDATED] Updated system-wide dconf database (GNOME/Cinnamon/MATE)"
    fi
  fi

  # 4b. Display manager greeters (GDM / LightDM)
  run sudo -u gdm gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing' 2>/dev/null || true
  if id -u gdm >/dev/null 2>&1 && command -v gsettings >/dev/null 2>&1; then
    run sudo -u gdm gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing' 2>/dev/null || true
    run sudo -u gdm gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type 'nothing' 2>/dev/null || true
    log "[OK] Applied GDM greeter power settings"
  fi

  if id -u lightdm >/dev/null 2>&1 && command -v gsettings >/dev/null 2>&1; then
    run sudo -u lightdm gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-timeout 0 2>/dev/null || true
    run sudo -u lightdm gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-timeout 0 2>/dev/null || true
    log "[OK] Applied LightDM greeter power settings"
  fi

  # 4c. User-scoped GUI configs (KDE Plasma 5/6 & Xfce)
  if [[ -n "$USER" ]] && id -u "$USER" >/dev/null 2>&1; then

    # KDE Plasma 6 (powerdevilrc) & Plasma 5 (powermanagementprofilesrc)
    for kwrite in kwriteconfig6 kwriteconfig5; do
      if command -v "$kwrite" >/dev/null 2>&1; then
        # Plasma 6 keys
        for profile in AC Battery LowBattery; do
          run "$kwrite" --file "$HOME/.config/powerdevilrc" --group "$profile" --group SuspendAndShutdown --key AutoSuspendAction 0
          run "$kwrite" --file "$HOME/.config/powerdevilrc" --group "$profile" --group SuspendAndShutdown --key LidAction 0
          # Plasma 5 keys
          run "$kwrite" --file "$HOME/.config/powermanagementprofilesrc" --group "$profile" --group SuspendSession --key suspendType 0
          run "$kwrite" --file "$HOME/.config/powermanagementprofilesrc" --group "$profile" --group HandleButtonEvents --key lidAction 0
        done
        log "[OK] Applied KDE power settings for $USER via $kwrite"
      fi
    done

    # Reload KDE PowerDevil over DBus if session is running
    if command -v qdbus6 >/dev/null 2>&1 || command -v qdbus >/dev/null 2>&1; then
      QDBUS_BIN="$(command -v qdbus6 || command -v qdbus)"
      run "$QDBUS_BIN" org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement org.kde.Solid.PowerManagement.reparseConfiguration 2>/dev/null || true
    fi

    # Xfce (xfce4-power-manager)
    if command -v xfconf-query >/dev/null 2>&1; then
      run xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-ac -n -t int -s 0 2>/dev/null || true
      run xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/inactivity-on-battery -n -t int -s 0 2>/dev/null || true
      run xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/lid-action-on-ac -n -t int -s 0 2>/dev/null || true
      run xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/lid-action-on-battery -n -t int -s 0 2>/dev/null || true
      log "[OK] Applied Xfce power settings for $USER"
    fi
  elif [[ "$DISABLE_GUI" == true ]]; then
    log "[WARN] No --user specified (and \$SUDO_USER is empty); skipped user-level KDE/Xfce configs."
  fi
fi

