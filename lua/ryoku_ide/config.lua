-- NeoChud - Central Configuration & Defaults
--
-- This module is the single source of truth for NeoChud's configurable options.
-- Users can override any key by passing a table to `require("ryoku_ide").setup({...})`
-- or by setting `vim.g.neochud_config = {...}` / `vim.g.ryoku_ide_config = {...}`
-- before the plugin loads.
--
-- Developers adding a new feature should declare its default option here first.

local M = {}

M.defaults = {
  -- Branding & launch behavior
  app_name = "NeoChud",
  auto_launch = false, -- Set true to open the Quickshell GUI automatically on VimEnter
  use_user_config = true, -- Keep your native ~/.config/nvim when launched via the GUI/shim
  socket = nil, -- Custom Unix socket path (auto-generated when nil)

  -- Theme synchronization (follows Ryoku's Scheme.qml resolution order)
  apply_theme = true,
  theme = {
    sync_ryoku = true, -- Watch shell.json (themePalette), theme.json, preview, and colors.json
    auto_background = true, -- Automatically switch vim.o.background between dark and light
    reload_on_focus = true, -- Re-check palette files on FocusGained
  },

  -- Editor behavior (applied in standalone mode; skipped inside user LazyVim unless enabled)
  editor = {
    number = true,
    relativenumber = false,
    wrap = false,
    tab_width = 4,
    expandtab = true,
    cursorline = true,
    scrolloff = 4,
    format_on_save = false,
  },

  -- UI toggles
  statusline = true,
  keymaps = true,
  focus_mode = false,
  session_restore = true,
  beginner_hints = true,

  -- Optional debugger integration (uses nvim-dap if installed)
  dap = {
    enabled = true,
  },

  -- VS Code-style autocomplete
  autocomplete = {
    enabled = true,
    max_items = 20, -- Maximum suggestions returned per popup
    min_chars = 1, -- Trigger automatically after this many identifier chars
    include_keywords = true, -- Include built-in language keywords
    include_buffers = true, -- Include words from open buffers
    include_paths = true, -- Include filesystem paths inside strings
    include_lsp = true, -- Query attached Neovim LSP servers when available
  },

  -- Lightweight built-in LSP auto-setup (only enables servers already installed in PATH)
  lsp = {
    auto_enable = true,
    servers = {
      lua_ls = { cmd = { "lua-language-server" }, filetypes = { "lua" } },
      pyright = { cmd = { "pyright-langserver", "--stdio" }, filetypes = { "python" } },
      ruff = { cmd = { "ruff", "server" }, filetypes = { "python" } },
      gopls = { cmd = { "gopls" }, filetypes = { "go", "gomod" } },
      rust_analyzer = { cmd = { "rust-analyzer" }, filetypes = { "rust" } },
      ts_ls = { cmd = { "typescript-language-server", "--stdio" }, filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" } },
      bashls = { cmd = { "bash-language-server", "start" }, filetypes = { "sh", "bash" } },
      clangd = { cmd = { "clangd" }, filetypes = { "c", "cpp", "objc", "objcpp" } },
      qmlls = { cmd = { "qmlls" }, filetypes = { "qml" } },
      jsonls = { cmd = { "vscode-json-language-server", "--stdio" }, filetypes = { "json", "jsonc" } },
    },
  },

  -- Ryoku desktop integration
  ryoku = {
    emit_status = true, -- Write live state to ~/.cache/ryoku/ide_status.json
    file_manager = "ryofiles", -- Falls back to xdg-open if unavailable
  },
}

M.values = vim.deepcopy(M.defaults)

function M.merge(user_opts)
  M.values = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), user_opts or {})
  -- Apply optional environment variable overrides (used by UI settings & launchers)
  local env = vim.env
  if env.RYOKU_IDE_NUMBER == "0" then
    M.values.editor.number = false
  end
  if env.RYOKU_IDE_RELATIVENUMBER == "0" then
    M.values.editor.relativenumber = false
  end
  if env.RYOKU_IDE_WRAP == "1" then
    M.values.editor.wrap = true
  end
  local tab = tonumber(env.RYOKU_IDE_TABWIDTH)
  if tab and tab >= 1 and tab <= 16 then
    M.values.editor.tab_width = tab
  end
  return M.values
end

function M.get()
  return M.values
end

return M
