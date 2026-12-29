-- Ryoku Neovim IDE - Dynamic Statusline & Mode Helpers
-- Fixes the original static evaluation bug by invoking _G.RyokuIDEStatusline via %{%v:lua...%}.

local M = {}

local MODE_NAMES = {
  n = "NORMAL",
  no = "OP-PENDING",
  nov = "OP-PENDING",
  noV = "OP-PENDING",
  ["no\22"] = "OP-PENDING",
  niI = "NORMAL",
  niR = "NORMAL",
  niV = "NORMAL",
  nt = "NORMAL",
  v = "VISUAL",
  vs = "VISUAL",
  V = "V-LINE",
  Vs = "V-LINE",
  ["\22"] = "V-BLOCK",
  ["\22s"] = "V-BLOCK",
  s = "SELECT",
  S = "S-LINE",
  ["\19"] = "S-BLOCK",
  i = "INSERT",
  ic = "INSERT",
  ix = "INSERT",
  R = "REPLACE",
  Rc = "REPLACE",
  Rx = "REPLACE",
  Rv = "V-REPLACE",
  c = "COMMAND",
  cv = "EX",
  ce = "EX",
  r = "PROMPT",
  rm = "MORE",
  ["r?"] = "CONFIRM",
  ["!"] = "SHELL",
  t = "TERMINAL",
}

local git_cache = { cwd = nil, branch = "", ts = 0 }

function M.mode_name()
  local m = vim.api.nvim_get_mode().mode
  return MODE_NAMES[m] or m:upper()
end

function M.git_branch()
  local cwd = vim.fn.getcwd()
  local now = vim.loop.now()
  if git_cache.cwd == cwd and (now - git_cache.ts) < 3000 then
    return git_cache.branch
  end
  git_cache.cwd = cwd
  git_cache.ts = now

  local head_file = nil
  local dir = cwd
  for _ = 1, 10 do
    local candidate = dir .. "/.git/HEAD"
    local f = io.open(candidate, "r")
    if f then
      head_file = f
      break
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then
      break
    end
    dir = parent
  end

  if not head_file then
    git_cache.branch = ""
    return ""
  end

  local line = head_file:read("*l") or ""
  head_file:close()
  local branch = line:match("^ref: refs/heads/(.+)$")
  if branch then
    git_cache.branch = branch
  elseif #line >= 7 then
    git_cache.branch = line:sub(1, 7)
  else
    git_cache.branch = ""
  end
  return git_cache.branch
end

function M.diagnostic_counts(bufnr)
  local counts = vim.diagnostic.count(bufnr or 0)
  local sev = vim.diagnostic.severity
  return {
    errors = counts[sev.ERROR] or 0,
    warnings = counts[sev.WARN] or 0,
    info = counts[sev.INFO] or 0,
    hints = counts[sev.HINT] or 0,
  }
end

function M.render()
  local mode = M.mode_name()
  local name = vim.fn.expand("%:t")
  if name == "" then
    name = "[No Name]"
  end
  local dirty = vim.bo.modified and " [+]" or ""
  local readonly = vim.bo.readonly and " [RO]" or ""
  local branch = M.git_branch()
  local branch_seg = branch ~= "" and ("  " .. branch .. " ") or ""

  local d = M.diagnostic_counts(0)
  local diag_parts = {}
  if d.errors > 0 then
    table.insert(diag_parts, "E:" .. d.errors)
  end
  if d.warnings > 0 then
    table.insert(diag_parts, "W:" .. d.warnings)
  end
  if d.info > 0 then
    table.insert(diag_parts, "I:" .. d.info)
  end
  if d.hints > 0 then
    table.insert(diag_parts, "H:" .. d.hints)
  end
  local diag_seg = #diag_parts > 0 and ("  " .. table.concat(diag_parts, " ") .. " ") or ""

  local ft = vim.bo.filetype ~= "" and vim.bo.filetype or "text"
  return table.concat({
    "%#StatusLine# ",
    mode,
    " %#StatusLineNC# ",
    name,
    dirty,
    readonly,
    branch_seg,
    "%=",
    diag_seg,
    " ",
    ft,
    "  %l:%c  %p%% ",
  })
end

function M.setup()
  _G.RyokuIDEStatusline = M.render
  vim.opt.statusline = "%{%v:lua.RyokuIDEStatusline()%}"
end

return M
