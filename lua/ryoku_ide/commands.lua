-- NeoChud - User Commands & RPC State Helpers
-- Provides both NeoChud commands (:NeoChud, :NeoChudFocus, :NeoChudReveal, etc.)
-- and backward-compatible :Ryoku* aliases.

local statusline = require("ryoku_ide.statusline")
local theme = require("ryoku_ide.theme")

local M = {}

function M.get_state()
  local bufnr = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  local pos = vim.api.nvim_win_get_cursor(0)
  local total_lines = vim.api.nvim_buf_line_count(bufnr)
  local line_num = math.max(1, pos[1])
  local pct = total_lines > 0 and math.floor((line_num / total_lines) * 100) or 0
  local diag = statusline.diagnostic_counts(bufnr)

  local buffers = {}
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted then
      local bpath = vim.api.nvim_buf_get_name(b)
      local bname = bpath ~= "" and vim.fn.fnamemodify(bpath, ":t") or "[No Name]"
      table.insert(buffers, {
        id = b,
        name = bname,
        path = bpath,
        modified = vim.bo[b].modified,
        active = (b == bufnr),
        filetype = vim.bo[b].filetype,
      })
    end
  end

  local enc = vim.bo[bufnr].fileencoding
  if enc == "" then
    enc = vim.o.encoding
  end

  local lsp_names = {}
  if vim.lsp and vim.lsp.get_clients then
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
      table.insert(lsp_names, client.name)
    end
  end

  return {
    app = "NeoChud",
    mode = statusline.mode_name(),
    raw_mode = vim.api.nvim_get_mode().mode,
    cwd = vim.fn.getcwd(),
    file = {
      bufnr = bufnr,
      path = name,
      name = name ~= "" and vim.fn.fnamemodify(name, ":t") or "[No Name]",
      modified = vim.bo[bufnr].modified,
      readonly = vim.bo[bufnr].readonly,
      filetype = vim.bo[bufnr].filetype ~= "" and vim.bo[bufnr].filetype or "text",
      encoding = enc,
      line_ending = vim.bo[bufnr].fileformat,
    },
    cursor = {
      line = line_num,
      col = pos[2] + 1,
      total = total_lines,
      percent = pct,
    },
    git = {
      branch = statusline.git_branch(),
    },
    lsp = lsp_names,
    diagnostics = diag,
    buffers = buffers,
  }
end

local function define_once(name, fn, opts)
  if vim.api.nvim_get_commands({})[name] == nil then
    vim.api.nvim_create_user_command(name, fn, opts)
  end
end

function M.reveal_in_ryofiles(path)
  local target = path and path ~= "" and path or vim.fn.expand("%:p:h")
  if target == "" then
    target = vim.fn.getcwd()
  end
  local fm = vim.fn.executable("ryofiles") == 1 and "ryofiles" or (vim.fn.executable("xdg-open") == 1 and "xdg-open" or nil)
  if not fm then
    vim.notify("NeoChud: neither ryofiles nor xdg-open found in PATH", vim.log.levels.WARN)
    return
  end
  vim.fn.jobstart({ fm, target }, { detach = true })
end

function M.setup()
  _G.RyokuIDEState = M.get_state
  _G.NeoChudState = M.get_state

  local status_fn = function()
    local s = M.get_state()
    print(string.format("%s | %s | %s:%d:%d", s.mode, s.file.name, s.file.filetype, s.cursor.line, s.cursor.col))
  end

  local state_fn = function()
    print(vim.json.encode(M.get_state()))
  end

  local reload_fn = function()
    local p = theme.apply()
    print("NeoChud theme reloaded (" .. (p.is_light and "light" or "dark") .. " via " .. p.source .. ")")
  end

  local open_fn = function(args)
    vim.cmd.edit(vim.fn.fnameescape(args.args))
  end

  -- Primary NeoChud commands
  define_once("NeoChudStatus", status_fn, { desc = "Show current NeoChud mode and buffer status" })
  define_once("NeoChudState", state_fn, { desc = "Print JSON NeoChud state snapshot" })
  define_once("NeoChudReloadTheme", reload_fn, { desc = "Reload Ryoku system theme palette" })
  define_once("NeoChudOpen", open_fn, { nargs = 1, complete = "file", desc = "Open a file in the current window" })
  define_once("NeoChudReveal", function(args)
    M.reveal_in_ryofiles(args.args)
  end, { nargs = "?", complete = "file", desc = "Reveal current folder in RyoFiles" })

  -- Backward-compatible aliases
  define_once("RyokuModeStatus", status_fn, { desc = "Alias for :NeoChudStatus" })
  define_once("RyokuState", state_fn, { desc = "Alias for :NeoChudState" })
  define_once("RyokuReloadTheme", reload_fn, { desc = "Alias for :NeoChudReloadTheme" })
  define_once("RyokuOpen", open_fn, { nargs = 1, complete = "file", desc = "Alias for :NeoChudOpen" })
end

return M
