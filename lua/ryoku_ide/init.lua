-- NeoChud - Distributable Neovim IDE Plugin & Standalone Entry Point
--
-- Dual-mode architecture:
--   1. As a Neovim plugin (lazy.nvim / Ryoku LazyVim / vim-plug / rtp):
--        require("ryoku_ide").setup({ auto_launch = false, ... })
--      Run `:NeoChud` (or `:RyokuIDE`) to attach the Quickshell IDE skin.
--   2. As a standalone config loaded via `nvim -u lua/ryoku_ide/init.lua`
--      (used by `backend/launch.sh` when `--use-user-config` is off).

local M = {}

local uv = vim.uv or vim.loop

M._setup_done = false
M._gui_job = nil

function M.plugin_root()
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then
    src = src:sub(2)
  end
  return vim.fn.fnamemodify(src, ":p:h:h:h")
end

local function ensure_rtp()
  local root = M.plugin_root()
  if not vim.o.runtimepath:find(root, 1, true) then
    vim.opt.runtimepath:prepend(root)
  end
end

-- Ensure runtimepath is ready before requiring sibling modules (essential for `-u init.lua`)
ensure_rtp()
local config = require("ryoku_ide.config")

local function is_standalone_entry()
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then
    src = src:sub(2)
  end
  local resolved = vim.fn.fnamemodify(src, ":p")
  for i = 1, #vim.v.argv do
    if vim.v.argv[i] == "-u" and vim.v.argv[i + 1] then
      if vim.fn.fnamemodify(vim.v.argv[i + 1], ":p") == resolved then
        return true
      end
    end
  end
  return false
end

local function has_graphical_session()
  if vim.env.NEOCHUD_DISABLE == "1" or vim.env.RYOKU_IDE_DISABLE == "1" then
    return false
  end
  local wayland = vim.env.WAYLAND_DISPLAY
  local x11 = vim.env.DISPLAY
  return (wayland and wayland ~= "") or (x11 and x11 ~= "")
end

local function is_headless_or_script()
  for _, arg in ipairs(vim.v.argv) do
    if arg == "--headless" or arg == "--embed" or arg == "--clean" then
      return true
    end
  end
  return #vim.api.nvim_list_uis() == 0
end

local function apply_standalone_options()
  local ed = config.get().editor
  local opts = vim.opt
  opts.number = ed.number
  opts.relativenumber = ed.relativenumber
  -- Explicitly ensure number is enabled when relativenumber is set
  if ed.relativenumber then opts.number = true end
  opts.termguicolors = true
  opts.signcolumn = "yes"
  opts.cursorline = ed.cursorline
  opts.wrap = ed.wrap
  opts.scrolloff = ed.scrolloff
  opts.sidescrolloff = 6
  opts.laststatus = 3
  opts.showmode = false
  opts.showtabline = 0 -- Tab bar is rendered by the Quickshell IDE chrome
  opts.splitright = true
  opts.splitbelow = true
  opts.list = false
  opts.fillchars = { eob = " " }

  opts.expandtab = ed.expandtab
  opts.shiftwidth = ed.tab_width
  opts.tabstop = ed.tab_width
  opts.softtabstop = ed.tab_width
  opts.smartindent = true
  opts.ignorecase = true
  opts.smartcase = true
  opts.hlsearch = true
  opts.incsearch = true
  opts.updatetime = 200
  opts.timeoutlen = 400
  opts.undofile = true
  opts.swapfile = false
  opts.mouse = "a"
  opts.clipboard = "unnamedplus"
  opts.confirm = true

  vim.g.mapleader = " "
  vim.g.maplocalleader = "\\"
end

function M.ensure_server(custom_socket)
  if vim.v.servername and vim.v.servername ~= "" then
    return vim.v.servername
  end
  local sock = custom_socket
    or config.get().socket
    or string.format("/tmp/neochud-%d.sock", vim.fn.getpid())
  pcall(uv.fs_unlink, sock)
  return vim.fn.serverstart(sock)
end

function M.is_running()
  return M._gui_job ~= nil
end

function M.stop()
  if M._gui_job then
    pcall(vim.fn.jobstop, M._gui_job)
    M._gui_job = nil
    vim.notify("NeoChud detached", vim.log.levels.INFO)
  end
end

function M.open(target_path)
  if M._gui_job then
    vim.notify("NeoChud is already running", vim.log.levels.INFO)
    return
  end
  for _, bin in ipairs({ "quickshell", "python3" }) do
    if vim.fn.executable(bin) ~= 1 then
      vim.notify("NeoChud requires '" .. bin .. "' in PATH", vim.log.levels.ERROR)
      return
    end
  end

  local root = M.plugin_root()
  local cwd = vim.fn.getcwd()
  local file = ""
  if target_path and target_path ~= "" then
    local abs = vim.fn.fnamemodify(target_path, ":p")
    if vim.fn.isdirectory(abs) == 1 then
      cwd = abs
    elseif vim.fn.filereadable(abs) == 1 then
      file = abs
      cwd = vim.fn.fnamemodify(abs, ":h")
      vim.cmd.edit(vim.fn.fnameescape(abs))
    end
  end

  local sock = M.ensure_server()
  if not sock or sock == "" then
    vim.notify("NeoChud failed to start Neovim RPC socket server", vim.log.levels.ERROR)
    return
  end

  local qml_entry = root .. "/ui/main.qml"
  if vim.fn.filereadable(qml_entry) ~= 1 then
    vim.notify("NeoChud UI not found at " .. qml_entry, vim.log.levels.ERROR)
    return
  end

  local job = vim.fn.jobstart({ "quickshell", "-p", qml_entry }, {
    cwd = cwd,
    env = {
      RYOKU_IDE_ROOT = root,
      RYOKU_IDE_CWD = cwd,
      RYOKU_IDE_FILE = file,
      RYOKU_NEOVIM_SOCKET = sock,
      RYOKU_IDE_ATTACH_ONLY = "1",
      RYOKU_IDE_USE_USER_CONFIG = config.get().use_user_config and "1" or "0",
    },
    detach = false,
    on_exit = function()
      M._gui_job = nil
    end,
  })
  if job <= 0 then
    vim.notify("NeoChud failed to launch quickshell", vim.log.levels.ERROR)
    return
  end
  M._gui_job = job
end

function M.register_commands()
  ensure_rtp()
  require("ryoku_ide.commands").setup()

  local open_cmd = function(args)
    M.open(args.args)
  end
  local stop_cmd = function()
    M.stop()
  end

  local existing = vim.api.nvim_get_commands({})
  for _, name in ipairs({ "NeoChud", "RyokuIDE" }) do
    if existing[name] == nil then
      vim.api.nvim_create_user_command(name, open_cmd, {
        nargs = "?",
        complete = "file",
        desc = "Attach the NeoChud IDE skin to this Neovim session",
      })
    end
  end
  for _, name in ipairs({ "NeoChudStop", "RyokuIDEStop" }) do
    if existing[name] == nil then
      vim.api.nvim_create_user_command(name, stop_cmd, {
        desc = "Detach the running NeoChud IDE window",
      })
    end
  end
end

function M.setup(opts)
  ensure_rtp()
  local cfg = config.merge(opts)

  if cfg.apply_theme then
    require("ryoku_ide.theme").setup()
  end
  if cfg.statusline then
    require("ryoku_ide.statusline").setup()
  end
  M.register_commands()
  if cfg.keymaps then
    require("ryoku_ide.keymaps").setup()
  end
  if cfg.autocomplete and cfg.autocomplete.enabled then
    require("ryoku_ide.complete").setup()
  end
  if cfg.lsp and cfg.lsp.auto_enable then
    require("ryoku_ide.lsp").setup()
  end
  if cfg.dap and cfg.dap.enabled then
    require("ryoku_ide.dap").setup()
  end

  if not M._setup_done then
    M._setup_done = true
    if cfg.auto_launch and has_graphical_session() and not is_headless_or_script() then
      vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function()
          vim.schedule(function()
            M.open()
          end)
        end,
      })
    end
  end
end

-- Auto-initialize when launched directly with `nvim -u lua/ryoku_ide/init.lua`
if is_standalone_entry() then
  ensure_rtp()
  config.merge({})
  apply_standalone_options()
  require("ryoku_ide.theme").setup()
  require("ryoku_ide.statusline").setup()
  M.register_commands()
  require("ryoku_ide.keymaps").setup()
  require("ryoku_ide.complete").setup()
  require("ryoku_ide.lsp").setup()
  require("ryoku_ide.dap").setup()

  if vim.fn.argc() == 0 and vim.env.RYOKU_IDE_FILE and vim.env.RYOKU_IDE_FILE ~= "" then
    local target = vim.env.RYOKU_IDE_FILE
    if vim.fn.filereadable(target) == 1 then
      vim.schedule(function()
        vim.cmd.edit(vim.fn.fnameescape(target))
      end)
    end
  end
end

return M
