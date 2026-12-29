-- NeoChud - Optional Built-in LSP Setup
--
-- Uses Neovim 0.11+'s native `vim.lsp.config` / `vim.lsp.enable` API to wire up
-- installed language servers automatically WITHOUT requiring Mason or external plugins.
-- Missing servers are silently skipped so startup stays clean and fast.
--
-- To add a new language server, add an entry under `lsp.servers` in `config.lua`.

local M = {}

function M.setup()
  local cfg = require("ryoku_ide.config").get().lsp
  if not cfg or not cfg.auto_enable then
    return
  end
  if not vim.lsp or not vim.lsp.config or not vim.lsp.enable then
    return
  end

  local enabled = {}
  for name, spec in pairs(cfg.servers or {}) do
    local bin = spec.cmd and spec.cmd[1]
    if bin and vim.fn.executable(bin) == 1 then
      pcall(vim.lsp.config, name, {
        cmd = spec.cmd,
        filetypes = spec.filetypes,
      })
      local ok = pcall(vim.lsp.enable, name)
      if ok then
        table.insert(enabled, name)
      end
    end
  end

  M._enabled = enabled
end

function M.enabled_servers()
  return M._enabled or {}
end

return M
