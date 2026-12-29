-- Ryoku Neovim IDE - Ergonomic Keymaps

local M = {}

function M.setup()
  local map = vim.keymap.set
  local opts = { silent = true, noremap = true }

  -- Save quickly from Normal or Insert mode
  map("n", "<C-s>", "<Cmd>write<CR>", vim.tbl_extend("force", opts, { desc = "Save file" }))
  map("i", "<C-s>", "<Esc><Cmd>write<CR>a", vim.tbl_extend("force", opts, { desc = "Save file" }))

  -- Clear search highlight
  map("n", "<Esc>", "<Cmd>nohlsearch<CR>", vim.tbl_extend("force", opts, { desc = "Clear search highlight" }))

  -- Window navigation
  map("n", "<C-h>", "<C-w>h", opts)
  map("n", "<C-j>", "<C-w>j", opts)
  map("n", "<C-k>", "<C-w>k", opts)
  map("n", "<C-l>", "<C-w>l", opts)

  -- Buffer navigation
  map("n", "<leader>bn", "<Cmd>bnext<CR>", vim.tbl_extend("force", opts, { desc = "Next buffer" }))
  map("n", "<leader>bp", "<Cmd>bprevious<CR>", vim.tbl_extend("force", opts, { desc = "Previous buffer" }))
  map("n", "<leader>bd", "<Cmd>bdelete<CR>", vim.tbl_extend("force", opts, { desc = "Delete buffer" }))

  -- Diagnostics navigation
  map("n", "[d", function() vim.diagnostic.jump({ count = -1, float = true }) end, opts)
  map("n", "]d", function() vim.diagnostic.jump({ count = 1, float = true }) end, opts)
  map("n", "<leader>d", vim.diagnostic.open_float, vim.tbl_extend("force", opts, { desc = "Line diagnostics" }))

  -- Theme reload
  map("n", "<leader>tr", "<Cmd>RyokuReloadTheme<CR>", vim.tbl_extend("force", opts, { desc = "Reload Ryoku theme" }))
end

return M
