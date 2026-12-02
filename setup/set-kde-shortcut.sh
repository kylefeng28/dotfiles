#!/bin/bash

set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
  echo "Usage: $0 <desktop_file> <action_name> <shortcut>" >&2
  echo "Example: $0 kitty.desktop _launch Meta+Return" >&2
  exit 1
fi

DESKTOP_FILE="$1"
ACTION="$2"
SHORTCUT="$3"

# Convert kitty.desktop -> /component/kitty_desktop
COMP_OBJ="/component/${DESKTOP_FILE//./_}"

# Find the .desktop file to extract its friendly Name= for KGlobalAccel
DESKTOP_PATH=""
for dir in "${XDG_DATA_HOME:-$HOME/.local/share}/applications" /usr/local/share/applications /usr/share/applications; do
  if [[ -f "$dir/$DESKTOP_FILE" ]]; then
    DESKTOP_PATH="$dir/$DESKTOP_FILE"
    break
  fi
done

COMP_FRIENDLY="${DESKTOP_FILE%.desktop}"
if [[ -n "$DESKTOP_PATH" ]]; then
  parsed_name=$(grep -m1 '^Name=' "$DESKTOP_PATH" | cut -d'=' -f2- || true)
  [[ -n "$parsed_name" ]] && COMP_FRIENDLY="$parsed_name"
fi

# Lookup table for standard action friendly names, with .desktop section fallback
resolve_action_friendly() {
  local action="$1" desktop_path="$2"
  case "$action" in
    _launch)        echo "Launch" ;;
    *)
      # Try reading Name= from [Desktop Action <action>] in the .desktop file
      if [[ -n "$desktop_path" ]]; then
        local section_name
        section_name=$(awk -v sect="[Desktop Action $action]" '
          $0 == sect { in_sect=1; next }
          /^\[/ { in_sect=0 }
          in_sect && /^Name=/ { sub(/^Name=/, ""); print; exit }
        ' "$desktop_path")
        if [[ -n "$section_name" ]]; then
          echo "$section_name"
          return
        fi
      fi
      echo "$action"
      ;;
  esac
}

ACTION_FRIENDLY=$(resolve_action_friendly "$ACTION" "$DESKTOP_PATH")

qt_key() {
  local code=0 part
  IFS='+' read -ra parts <<< "$1"
  for part in "${parts[@]}"; do
    case "${part,,}" in
      shift)          (( code |= 0x02000000 )) ;;
      ctrl|control)   (( code |= 0x04000000 )) ;;
      alt)            (( code |= 0x08000000 )) ;;
      meta|super|win) (( code |= 0x10000000 )) ;;
      return|enter)   (( code |= 0x01000004 )) ;;
      esc|escape)     (( code |= 0x01000000 )) ;;
      tab)            (( code |= 0x01000001 )) ;;
      backspace)      (( code |= 0x01000003 )) ;;
      delete|del)     (( code |= 0x01000007 )) ;;
      home)           (( code |= 0x01000010 )) ;;
      end)            (( code |= 0x01000011 )) ;;
      left)           (( code |= 0x01000012 )) ;;
      up)             (( code |= 0x01000013 )) ;;
      right)          (( code |= 0x01000014 )) ;;
      down)           (( code |= 0x01000015 )) ;;
      space)          (( code |= 0x20 )) ;;
      [a-z])          (( code |= $(printf '%d' "'${part^^}") )) ;;
      [0-9])          (( code |= $(printf '%d' "'$part") )) ;;
      f[1-9]|f1[0-2]) (( code |= 0x01000030 + ${part:1} - 1 )) ;;
      *)
        echo "Unsupported key token: $part" >&2
        return 1
        ;;
    esac
  done
  echo "$code"
}

KEYCODE=$(qt_key "$SHORTCUT")
ACTION_ID="['$DESKTOP_FILE', '$ACTION', '$COMP_FRIENDLY', '$ACTION_FRIENDLY']"

# Ensure component/action is registered if not yet present in allComponents
if ! gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
     --method org.kde.KGlobalAccel.allComponents | grep -q "'$COMP_OBJ'"; then
  gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
    --method org.kde.KGlobalAccel.doRegister "$ACTION_ID" >/dev/null
fi

RESULT=$(gdbus call --session \
  --dest org.kde.kglobalaccel \
  --object-path /kglobalaccel \
  --method org.kde.KGlobalAccel.setShortcutKeys \
  "$ACTION_ID" \
  "[([$KEYCODE, 0, 0, 0],)]" \
  4)

EXPECTED="([([$KEYCODE, 0, 0, 0],)],)"
if [[ "$RESULT" != "$EXPECTED" ]]; then
  echo "Unexpected result: $RESULT" >&2
  exit 1
fi

printf "Bound [$DESKTOP_FILE] $ACTION -> $SHORTCUT <0x%04X> ($COMP_FRIENDLY: $ACTION_FRIENDLY)\n" "$KEYCODE"
