# Source profile for all shells
bass source "$HOME/.profile"

set -x EDITOR nvim

function fish_title
	echo -n $_ (pwd)
end

if status is-interactive
	# Commands to run in interactive sessions can go here

	# As of fish 4.3, fish_key_bindings is global, not universal
	set -g fish_key_bindings fish_default_key_bindings

	# Revert alt-backspace deleting entire arg in fish 4.1
	# https://github.com/fish-shell/fish-shell/issues/12122#issuecomment-3602424666
 	bind alt-backspace backward-kill-word
	bind ctrl-backspace backward-kill-token

	# iTerm2 Shell Integration
	if test -e "$HOME/.profile.d/iterm2_shell_integration.fish"
		source "$HOME/.profile.d/iterm2_shell_integration.fish"
	end
	
	if test -e "$HOME/.config/fish/config.fish.local"
		source "$HOME/.config/fish/config.fish.local"
	end

	# python virtualenv
	alias activate="source venv/bin/activate.fish"

	# Atuin
	# atuin init fish | source

	# mise
	mise activate fish | source
end
