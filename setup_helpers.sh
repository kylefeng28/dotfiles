HOST="${HOSTNAME:-$(hostname)}"

if [[ $EUID -eq 0 ]]; then
  echo "error: don't run this script as root" >&2
  exit 1
fi

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
run() {
  if $DRY_RUN; then printf '[dry-run] %s\n' "$*"; else "$@"; fi
}

# write_root_file <path> <content>: only touches the file if content differs
write_root_file() {
  local path="$1" content="$2"
  if [[ -f "$path" ]] && diff -q <(printf '%s\n' "$content") "$path" >/dev/null 2>&1; then
    echo "up to date: $path"
    _changed=false
    return
  fi

  log "writing $path"
  if $DRY_RUN; then
    log "[dry-run] write $path" && printf '%s\n' "$path" "$content"
    _changed=true
    return
  else
    sudo mkdir -p "$(dirname "$path")"
    printf '%s\n' "$content" | sudo tee "$path" >/dev/null
    log "[OK] wrote $path"
    _changed=true
  fi
}
