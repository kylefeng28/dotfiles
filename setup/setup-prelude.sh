#!/usr/bin/env bash
# Shared prelude for setup-*.sh. Source it from any directory with:
#   source "$(dirname "${BASH_SOURCE[0]}")/setup-prelude.sh"

# Exit immediately if any command exits w/ an nonzero exit code
set -e

# Repo root = parent of this file's directory, regardless of cwd or symlinks
DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
export DOTFILES
