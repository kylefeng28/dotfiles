-- ~/.config/nvim/lua/config/keymaps.lua
-- Override for lazy.nvim keymaps
-- See https://www.lazyvim.org/configuration/general

local map = vim.keymap.set
local unmap = vim.keymap.del
-- Restore gt/gT
map("n", "gt", "<cmd>BufferLineCycleNext<cr>", { desc = "Next Buffer" }) -- :bnext
map("n", "gT", "<cmd>BufferLineCyclePrev<cr>", { desc = "Prev Buffer" }) -- :bprev

map("n", "<C-/>", "<Plug>NERDCommenterToggle")
map("i", "<C-/>", "<C-o><Plug>NERDCommenterToggle")

-- Reset H/L
unmap("n", "H")
unmap("n", "L")
