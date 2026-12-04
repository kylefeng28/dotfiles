#!/usr/bin/env bash

set -euo pipefail

# Set up KDE's built-in RDP server (krdpserver)
# Safe to re-run: existing keys and unchanged settings are left alone
source "$(dirname "${BASH_SOURCE[0]}")/setup-prelude.sh"

KRDP_UNIT="app-org.kde.krdpserver.service"
KEY_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/krdpserver"
KEY_FILE="$KEY_DIR/krdp.key"
CERT_FILE="$KEY_DIR/krdp.crt"
OVERRIDE_DIR="${XDG_CONFIG_DIR:-$HOME/.config}/systemd/user/${KRDP_UNIT}.d"
OVERRIDE_FILE="$OVERRIDE_DIR/override.conf"

CHANGED=false

die() {
  echo "error: $*" >&2
  exit 1
}

# Set a KDE config key, skipping the write if it already has the wanted value
set_config() {
  local file="$1" group="$2" key="$3" value="$4" current=""

  if command -v kreadconfig6 >/dev/null 2>&1; then
    current="$(kreadconfig6 --file "$file" --group "$group" --key "$key" 2>/dev/null || true)"
    if [[ "$current" == "$value" ]]; then
      echo "  $file: $group/$key already set"
      return 0
    fi
  fi

  kwriteconfig6 --file "$file" --group "$group" --key "$key" "$value" \
    || die "could not set $group/$key in $file"
  echo "  $file: set $group/$key"
  CHANGED=true
}

# --- Preflight checks -------------------------------------------------------

for cmd in systemctl openssl kwriteconfig6 busctl; do
  command -v "$cmd" >/dev/null 2>&1 || die "$cmd not found"
done

systemctl --user cat "$KRDP_UNIT" >/dev/null 2>&1 \
  || die "$KRDP_UNIT not found (is the krdp package installed and a systemd user session running?)"

# --- TLS certificate --------------------------------------------------------

echo "Configuring TLS certificate..."
NEED_KEY=false
if [[ ! -s "$KEY_FILE" || ! -s "$CERT_FILE" ]]; then
  if [[ -e "$KEY_FILE" || -e "$CERT_FILE" ]]; then
    echo "  incomplete key pair found; regenerating"
  fi
  NEED_KEY=true
elif ! openssl x509 -checkend $((60 * 60 * 24 * 31)) -noout -in "$CERT_FILE" >/dev/null 2>&1; then
  echo "  certificate is missing, invalid or expires within 31 days; regenerating"
  NEED_KEY=true
fi

if $NEED_KEY; then
  CN="${HOSTNAME:-$(uname -n)}"
  [[ -n "$CN" ]] || die "could not determine hostname"

  mkdir -p "$KEY_DIR"
  chmod 700 "$KEY_DIR"
  rm -f "$KEY_FILE" "$CERT_FILE"

  # umask keeps the private key unreadable by others while openssl writes it
  (
    umask 077
    openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
      -keyout "$KEY_FILE" \
      -out "$CERT_FILE" \
      -subj "/CN=$CN"
  ) || die "failed to generate certificate in $KEY_DIR"

  [[ -s "$KEY_FILE" && -s "$CERT_FILE" ]] || die "openssl did not create the expected files"
  echo "  generated $CERT_FILE"
  CHANGED=true
else
  echo "  using existing certificate in $KEY_DIR (delete it to regenerate)"
fi

chmod 600 "$KEY_FILE"
chmod 644 "$CERT_FILE"

# --- krdpserver config ------------------------------------------------------

echo "Pointing krdpserver at the certificate..."
set_config krdpserverrc General Certificate "$CERT_FILE"
set_config krdpserverrc General CertificateKey "$KEY_FILE"

# --- systemd override -------------------------------------------------------

echo "Configuring systemd service override..."
expected_override=$'[Service]\nNoNewPrivileges=false'
if [[ -f "$OVERRIDE_FILE" && "$(<"$OVERRIDE_FILE")" == "$expected_override" ]]; then
  echo "  $OVERRIDE_FILE already configured"
else
  mkdir -p "$OVERRIDE_DIR"
  printf '%s\n' "$expected_override" > "$OVERRIDE_FILE" \
    || die "could not write $OVERRIDE_FILE"
  echo "  wrote $OVERRIDE_FILE"
  CHANGED=true
fi

if $CHANGED; then
  systemctl --user daemon-reload || die "systemd --user daemon-reload failed"
fi

# --- Enable/stop service ----------------------------------------------------

echo "Enabling $KRDP_UNIT..."
systemctl --user enable "$KRDP_UNIT" || die "could not enable $KRDP_UNIT (is a systemd user session running?)"

# Only restart (by stopping) if something actually changed, so re-running the
# script does not kill an active remote session
if $CHANGED && [[ "$(systemctl --user is-active "$KRDP_UNIT" 2>/dev/null || true)" == "active" ]]; then
  echo "Stopping $KRDP_UNIT so it picks up the new configuration..."
  systemctl --user stop "$KRDP_UNIT" || die "could not stop $KRDP_UNIT"
fi

# --- Portal permission ------------------------------------------------------

echo "Granting remote-desktop permission..."
busctl --user call \
  org.freedesktop.impl.portal.PermissionStore \
  /org/freedesktop/impl/portal/PermissionStore \
  org.freedesktop.impl.portal.PermissionStore \
  SetPermission sbssas \
  "kde-authorized" true "remote-desktop" "org.kde.krdpserver" 1 "yes" \
  || die "could not write to the permission store (is a Plasma session running?)"

perms="$(busctl --user call \
  org.freedesktop.impl.portal.PermissionStore \
  /org/freedesktop/impl/portal/PermissionStore \
  org.freedesktop.impl.portal.PermissionStore \
  Lookup ss "kde-authorized" "remote-desktop" 2>/dev/null || true)"
if [[ "$perms" == *'"yes"'* ]]; then
  echo "  permission granted"
else
  echo "  warning: unexpected permission store response: ${perms:-<empty>}" >&2
fi

# --- Instructions -----------------------------------------------------------

echo
echo "Run in the foreground with:"
echo "  WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-0} krdpserver --monitor 0"
echo
echo "Or with systemd:"
echo "  systemctl --user start $KRDP_UNIT"
echo "Done."
