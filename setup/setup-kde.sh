#!/usr/bin/env bash
#
source "$(dirname "${BASH_SOURCE[0]}")/setup-prelude.sh"

RELOAD=true
[[ "${1:-}" == "--no-reload" ]] && RELOAD=false

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
APPS=/usr/share/applications

command -v kwriteconfig6 >/dev/null || { echo "kwriteconfig6 not found (is KDE Plasma 6 installed?)"; exit 1; }

# Write a KDE config key only if the required .desktop file is installed.
# Usage: config_if_desktop <desktop-file> <package> -- <kwriteconfig6 args...>
config_if_desktop() {
  local desktop="$1" package="$2"
  shift 2
  [[ "$1" == "--" ]] && shift
  if [[ -f "$APPS/$desktop" ]]; then
    kwriteconfig6 "$@"
  else
    echo "  warning: $APPS/$desktop not found (install $package); skipping"
  fi
}

set_kde_shortcut() {
  "$(dirname "${BASH_SOURCE[0]}")/set-kde-shortcut.sh" "$@"
}

echo "Setting keyboard shortcuts..."
# kglobalshortcutsrc: [services][kitty.desktop] _launch=<shortcut>
# config_if_desktop kitty.desktop kitty -- \
#   --file kglobalshortcutsrc --group services --group kitty.desktop --key _launch "Meta+Return"
set_kde_shortcut kitty.desktop _launch "Meta+Return"

# Set fcitx5 as KDE virtual keyboard
echo "Setting fcitx5 as the virtual keyboard..."
FCITX_LAUNCHER="$APPS/fcitx5-wayland-launcher.desktop"
# Same as System Settings > Keyboard > Virtual Keyboard > Fcitx 5 Wayland Launcher.
# Don't also set GTK_IM_MODULE/QT_IM_MODULE on Wayland.
config_if_desktop fcitx5-wayland-launcher.desktop fcitx5 -- \
  --file kwinrc --group Wayland --key InputMethod "$FCITX_LAUNCHER"

# Set fcitx5 input methods
echo "Configuring fcitx5 input methods..."
PROFILE="$CONFIG_DIR/fcitx5/profile"
mkdir -p "$(dirname "$PROFILE")"

if [[ ! -f "$PROFILE" ]]; then
  cat > "$PROFILE" <<'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=keyboard-us

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=rime
Layout=

[Groups/0/Items/2]
Name=mozc
Layout=

[GroupOrder]
0=Default
EOF
  echo "  created $PROFILE"
else
  echo "  $PROFILE already exists, skipping"
fi

# Swap caps lock and escape
kwriteconfig6 --file kxkbrc --group Layout --key Options caps:escape_shifted_capslock,compose:ralt --notify
kwriteconfig6 --file kxkbrc --group Layout --key ResetOldOptions true --notify
kwriteconfig6 --file kxkbrc --group Layout --key Use true --notify

# Reload
if $RELOAD; then
  echo "Reloading..."
  # Pick up the new virtual keyboard
  qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null \
    || echo "  could not reconfigure KWin; log out and back in for fcitx5"
  # Reload fcitx5 if it is already running
  if command -v fcitx5-remote >/dev/null && fcitx5-remote >/dev/null 2>&1; then
    fcitx5-remote -r
  fi
fi

echo "Done."
