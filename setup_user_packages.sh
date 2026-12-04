#!/usr/bin/env bash

# Usage: setup_user_packages.sh [-nf] [package ...]
#   -n         dry run (print what would happen)
#   -f         force reinstall even if already installed
#   package    any of the keys below (default: all)

set -euo pipefail

DRY_RUN=false
FORCE=false

# group: user. Installed into $HOME by upstream install scripts
# name -> install command. Skipped when `name` is already on PATH
# (or in the usual user bin dirs). Hosts can add: USER_PACKAGES[foo]='curl ... | sh'
declare -A USER_PACKAGES=(
  [aws]="curl -fsSL https://awscli.amazonaws.com/v2/install.sh | bash"
  [rustup]="curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y"
  [mise]="curl -fsSL https://mise.run | sh"
  [herdr-app]="curl -fsSL https://releases.herdr.dev/app/install.sh | sh"
  [claude]="curl -fsSL https://claude.ai/install.sh | bash"
  [opencode]="curl -fsSL https://opencode.ai/v2/install | bash"
  [kiro-cli]="curl -fsSL https://cli.kiro.dev/install | bash"
  [hermes]="curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash"
)

# Command used to detect an existing install; defaults to the package name.
declare -A CHECK_CMDS=(
)

# ------------------------------------------------------------------ helpers
log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
run() {
  if $DRY_RUN; then printf '[dry-run] %s\n' "$*"; else "$@"; fi
}

# have <cmd>: on PATH or in a common user-level bin dir.
have() {
  local PATH="$PATH:$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.opencode/bin"
  command -v "$1" >/dev/null 2>&1
}

install_user_packages() {
  local selected=("$@")
  ((${#selected[@]})) || selected=("${!USER_PACKAGES[@]}")

  local name
  for name in "${selected[@]}"; do
    if [[ -z "${USER_PACKAGES[$name]+x}" ]]; then
      echo "unknown package: $name" >&2
      echo "known: ${!USER_PACKAGES[*]}" >&2
      return 1
    fi
  done

  for name in $(printf '%s\n' "${selected[@]}" | sort); do
    local cmd="${CHECK_CMDS[$name]:-$name}"
    if have "$cmd" && ! $FORCE; then
      echo "already installed: $name"
    else
      log "user install: $name"
      run bash -c "${USER_PACKAGES[$name]}"
    fi
  done
}

# -------------------------------------------------------------------- main
while getopts ":nf" opt; do
  case "$opt" in
    n) DRY_RUN=true ;;
    f) FORCE=true ;;
  esac
done
shift $((OPTIND - 1))

install_user_packages "$@"
