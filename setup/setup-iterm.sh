#!/usr/bin/env bash

source "$(dirname "${BASH_SOURCE[0]}")/setup-prelude.sh"
set -uo pipefail

PREFS_DIR="$DOTFILES/mac/iterm"

# Specify the preferences directory
defaults write com.googlecode.iterm2.plist PrefsCustomFolder -string "$PREFS_DIR"

# Tell iTerm2 to use the custom preferences in the directory
defaults write com.googlecode.iterm2.plist LoadPrefsFromCustomFolder -bool true
