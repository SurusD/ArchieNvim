local map = vim.keymap.set
local default_opts = { silent = true, noremap = true }
vim.g.mapleader = ' '

-- exit insert/terminal mode
map({ "i", "t" }, "jk", "<cmd>stopinsert<CR>", default_opts)
-- delete a char without copying it
map("n", "x", '"_x', default_opts)
