#!/usr/bin/env bash

# Usage: setup_user_packages.sh [-nf] [package ...]
#   -n         dry run (print what would happen)
#   package    any of the keys below (default: all)

set -euo pipefail

DRY_RUN=false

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
  local name
  for name in $(printf '%s\n' "${!USER_PACKAGES[@]}" | sort); do
    if have "$name"; then
      echo "already installed: $name"
    else
      log "user install: $name"
      run bash -c "${USER_PACKAGES[$name]}"
    fi
  done

  for name in $(printf '%s\n' "${selected[@]}" | sort); do
    if have "$name"; then
      echo "already installed: $name"
    else
      log "user install: $name"
      run bash -c "${USER_PACKAGES[$name]}"
    fi
  done
}

# -------------------------------------------------------------------- main
while getopts ":n" opt; do
  case "$opt" in
    n) DRY_RUN=true ;;
  esac
done
shift $((OPTIND - 1))

install_user_packages
