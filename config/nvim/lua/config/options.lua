-- ~/.config/nvim/lua/config/options.lua
-- Override for lazy.nvim settings
-- See https://www.lazyvim.org/configuration/general

vim.g.autoformat = false -- disable format on save. default: true
vim.g.snacks_animate = false -- disable animations. default: true

-- Disable the fancier IDE features; behave like normal vim
local opt = vim.opt
opt.autowrite = false -- default: false
opt.clipboard = "" -- don't yank to system clipboard
opt.list = false -- don't display whitespace characters by default; we can toggle with backslash (\)
opt.confirm = false -- don't prompt Y/N to save changes on exit (use default vim prompt)
