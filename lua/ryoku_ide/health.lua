-- NeoChud - :checkhealth ryoku_ide

local M = {}
local health = vim.health

function M.check()
  health.start("NeoChud (Ryoku Neovim IDE)")

  if vim.fn.has("nvim-0.10") == 1 then
    health.ok("Neovim >= 0.10 detected (" .. tostring(vim.version()) .. ")")
  else
    health.error("Neovim 0.10+ is required", { "Upgrade Neovim to 0.10 or newer" })
  end

  for _, bin in ipairs({ "quickshell", "python3" }) do
    if vim.fn.executable(bin) == 1 then
      health.ok(bin .. " found: " .. vim.fn.exepath(bin))
    else
      health.error(bin .. " not found in PATH", { "Install " .. bin })
    end
  end

  for _, opt_bin in ipairs({
    { "ryofiles", "RyoFiles integration enabled" },
    { "kitty", "Integrated terminal & Claude Code launcher enabled" },
    { "wl-copy", "Wayland clipboard copy-path enabled" },
  }) do
    if vim.fn.executable(opt_bin[1]) == 1 then
      health.ok(opt_bin[1] .. " found (" .. opt_bin[2] .. ")")
    else
      health.warn(opt_bin[1] .. " not found (optional)")
    end
  end

  vim.fn.system({ "python3", "-c", "import msgpack" })
  if vim.v.shell_error == 0 then
    health.ok("Python 'msgpack' module installed")
  else
    health.error("Python 'msgpack' module missing", { "Install python-msgpack (pacman -S python-msgpack)" })
  end

  local root = require("ryoku_ide").plugin_root()
  for _, rel in ipairs({ "ui/main.qml", "ui/AutocompletePopup.qml", "backend/nvim_bridge.py", "backend/launch.sh", "bin/ryoku-nvim" }) do
    local p = root .. "/" .. rel
    if vim.fn.filereadable(p) == 1 then
      health.ok("Found " .. rel)
    else
      health.error("Missing " .. p)
    end
  end

  -- Ryoku system theme files
  local theme = require("ryoku_ide.theme")
  local pal = theme.palette()
  health.ok(string.format("System theme resolved (%s, source: %s)", pal.is_light and "light" or "dark", pal.source))

  -- Enabled LSP servers
  local lsp = require("ryoku_ide.lsp").enabled_servers()
  if #lsp > 0 then
    health.ok("LSP servers enabled: " .. table.concat(lsp, ", "))
  else
    health.info("No optional LSP servers detected in PATH (keyword, buffer, and path autocomplete still work)")
  end

  -- Optional DAP plugin
  local has_dap = pcall(require, "dap")
  if has_dap then
    health.ok("nvim-dap detected (debugger panel enabled)")
  else
    health.info("nvim-dap not installed (optional — add mfussenegger/nvim-dap to enable debugging)")
  end

  -- Shim status
  local shim = vim.fn.expand("~/.local/bin/nvim")
  if vim.fn.resolve(shim) == vim.fn.resolve(root .. "/bin/ryoku-nvim") then
    health.ok("Default `nvim` NeoChud shim installed at " .. shim)
  else
    health.info("`nvim` resolves to " .. vim.fn.exepath("nvim") .. " (run ./install.sh --with-nvim-shim to enable NeoChud on `nvim`)")
  end
end

return M
