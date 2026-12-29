-- NeoChud - Standard Neovim Plugin Entrypoint
-- Loaded automatically by lazy.nvim, packer, vim-plug, or runtimepath.

if vim.g.loaded_neochud or vim.g.loaded_ryoku_ide then
  return
end
vim.g.loaded_neochud = true
vim.g.loaded_ryoku_ide = true

local ide = require("ryoku_ide")

-- Always register :NeoChud / :RyokuIDE commands without overwriting user options
ide.register_commands()

-- Honor pre-load config table (`vim.g.neochud_config` preferred, `vim.g.ryoku_ide_config` legacy)
local user_cfg = vim.g.neochud_config or vim.g.ryoku_ide_config
if type(user_cfg) == "table" then
  ide.setup(user_cfg)
end
