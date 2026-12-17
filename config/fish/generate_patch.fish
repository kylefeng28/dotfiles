#!/usr/bin/env fish
#
argparse -N 1 -- $argv
or return

set -l cmd $argv[1]

set -l DEFAULT_FUNCTION $__fish_data_dir/functions/$cmd.fish
set -l USER_FUNCTION ./functions/$cmd.fish

set -l fish_trace 1

diff $DEFAULT_FUNCTION $USER_FUNCTION
