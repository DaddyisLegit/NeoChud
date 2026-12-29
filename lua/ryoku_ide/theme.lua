-- NeoChud - Live Ryoku Linux System Theme Synchronizer
--
-- Mirrors Ryoku's canonical Scheme.qml resolution chain so NeoChud copies the
-- exact active system theme (named theme, live wallpaper palette, or preview):
--   1. $XDG_RUNTIME_DIR/ryoku-wall-preview.json  (live preview while picking)
--   2. shell.json -> themePalette                (fixed named system theme)
--   3. $XDG_CACHE_HOME/ryoku/colors.json         (wallpaper colors if followWallpaper ~= false)
--   4. Built-in warm Lithic fallback palette
--
-- Automatically detects dark vs. light mode from the resolved surface luminance
-- and updates `vim.o.background` so syntax & UI contrast remain crisp.

local M = {}

local uv = vim.uv or vim.loop
local last_signature = nil

local function xdg_dir(env_name, fallback_suffix)
  local val = vim.env[env_name]
  if val and val ~= "" then
    return val
  end
  return vim.fn.expand("~/" .. fallback_suffix)
end

function M.paths()
  return {
    preview = (vim.env.XDG_RUNTIME_DIR or "/dev/null") .. "/ryoku-wall-preview.json",
    shell = xdg_dir("XDG_CONFIG_HOME", ".config") .. "/ryoku/shell.json",
    theme = xdg_dir("XDG_CONFIG_HOME", ".config") .. "/ryoku/theme.json",
    colors = xdg_dir("XDG_CACHE_HOME", ".cache") .. "/ryoku/colors.json",
  }
end

local DEFAULT_DARK = {
  ground = "#0e0b0a",
  surface = "#14100f",
  panel = "#1a1514",
  container = "#221b1a",
  high = "#2c2422",
  highest = "#382e2c",
  line = "#4c3d3c",
  outline = "#9c8886",
  fg = "#f0dddb",
  fg_dim = "#c8b2af",
  primary = "#fdb1ab",
  on_primary = "#4b1a17",
  primary_container = "#6a2f2b",
  secondary = "#e5bbb7",
  tertiary = "#debf8a",
  error = "#fcb2a9",
  error_container = "#810008",
  green = "#a9cf9b",
  blue = "#9abce8",
  cyan = "#94ccc6",
}

local DEFAULT_LIGHT = {
  ground = "#ece7e5",
  surface = "#f8f4f2",
  panel = "#ffffff",
  container = "#efeae8",
  high = "#e5dfdd",
  highest = "#dcd5d2",
  line = "#cbc2be",
  outline = "#7b706d",
  fg = "#211a19",
  fg_dim = "#524341",
  primary = "#8f4a45",
  on_primary = "#ffffff",
  primary_container = "#ffdad6",
  secondary = "#775653",
  tertiary = "#715b2e",
  error = "#ba1a1a",
  error_container = "#ffdad6",
  green = "#3f6936",
  blue = "#375d8c",
  cyan = "#2f6b66",
}

local function read_json(path)
  if not path or path == "/dev/null" then
    return nil
  end
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local raw = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, raw)
  if not ok or type(data) ~= "table" then
    return nil
  end
  return data
end

local function hex(val, fallback)
  if type(val) == "string" and val:match("^#%x%x%x%x%x%x$") then
    return val
  end
  return fallback
end

local function is_light_hex(color)
  if type(color) ~= "string" then
    return false
  end
  local r, g, b = color:match("^#(%x%x)(%x%x)(%x%x)$")
  if not r then
    return false
  end
  local rn, gn, bn = tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
  local lum = 0.2126 * rn + 0.7152 * gn + 0.0722 * bn
  return lum > 0.55
end

-- Resolve raw palette roles using Ryoku's exact Scheme.qml precedence.
local function resolve_system_roles()
  local p = M.paths()
  local preview = read_json(p.preview) or {}
  local shell = read_json(p.shell)
  local named = (shell and type(shell.themePalette) == "table") and shell.themePalette or nil
  local theme_cfg = read_json(p.theme)
  local follow_wall = true
  if theme_cfg and type(theme_cfg.followWallpaper) == "boolean" then
    follow_wall = theme_cfg.followWallpaper
  end
  local wall = follow_wall and (read_json(p.colors) or {}) or {}

  local function pick(key)
    for _, src in ipairs({ preview, named, wall }) do
      if type(src) == "table" and type(src[key]) == "string" and src[key]:match("^#%x%x%x%x%x%x$") then
        return src[key]
      end
    end
    return nil
  end

  local source_name = "fallback"
  if next(preview) ~= nil then
    source_name = "preview"
  elseif named then
    source_name = "shell.json:themePalette"
  elseif next(wall) ~= nil then
    source_name = "colors.json"
  end

  return pick, source_name
end

function M.palette()
  local pick, source_name = resolve_system_roles()
  local surface_guess = pick("surfaceContainerLow") or pick("surface") or pick("background")
  local light = surface_guess ~= nil and is_light_hex(surface_guess)
  local fb = light and DEFAULT_LIGHT or DEFAULT_DARK

  local p = {
    source = source_name,
    is_light = light,
    ground = hex(pick("surfaceContainerLowest"), fb.ground),
    surface = hex(pick("surfaceContainerLow") or pick("surface") or pick("background"), fb.surface),
    panel = hex(pick("surfaceContainer"), fb.panel),
    container = hex(pick("surfaceContainerHigh"), fb.container),
    high = hex(pick("surfaceContainerHighest"), fb.high),
    highest = hex(pick("surfaceVariant"), fb.highest),
    line = hex(pick("outlineVariant"), fb.line),
    outline = hex(pick("outline"), fb.outline),
    fg = hex(pick("onSurface") or pick("foreground") or pick("color7"), fb.fg),
    fg_dim = hex(pick("onSurfaceVariant") or pick("color8"), fb.fg_dim),
    primary = hex(pick("primary") or pick("color1"), fb.primary),
    on_primary = hex(pick("onPrimary"), fb.on_primary),
    primary_container = hex(pick("primaryContainer"), fb.primary_container),
    secondary = hex(pick("secondary") or pick("color4"), fb.secondary),
    tertiary = hex(pick("tertiary") or pick("color3"), fb.tertiary),
    error = hex(pick("error") or pick("color1"), fb.error),
    error_container = hex(pick("errorContainer"), fb.error_container),
    green = hex(pick("color2"), fb.green),
    blue = hex(pick("color12") or pick("color4"), fb.blue),
    cyan = hex(pick("color14") or pick("color6"), fb.cyan),
  }
  return p
end

local function files_signature()
  local p = M.paths()
  local parts = {}
  for _, key in ipairs({ "preview", "shell", "theme", "colors" }) do
    local st = uv.fs_stat(p[key])
    if st and st.mtime then
      table.insert(parts, key .. ":" .. st.mtime.sec .. ":" .. st.mtime.nsec)
    else
      table.insert(parts, key .. ":none")
    end
  end
  return table.concat(parts, "|")
end

function M.apply()
  local p = M.palette()
  local hi = function(group, spec)
    vim.api.nvim_set_hl(0, group, spec)
  end

  vim.cmd("highlight clear")
  if vim.fn.exists("syntax_on") == 1 then
    vim.cmd("syntax reset")
  end
  vim.o.background = p.is_light and "light" or "dark"
  vim.g.colors_name = "neochud"

  -- Core UI
  hi("Normal", { fg = p.fg, bg = p.surface })
  hi("NormalNC", { fg = p.fg_dim, bg = p.surface })
  hi("NormalFloat", { fg = p.fg, bg = p.panel })
  hi("FloatBorder", { fg = p.line, bg = p.panel })
  hi("FloatTitle", { fg = p.primary, bg = p.panel, bold = true })
  hi("SignColumn", { fg = p.fg_dim, bg = p.surface })
  hi("LineNr", { fg = p.outline, bg = p.surface })
  hi("CursorLineNr", { fg = p.primary, bg = p.panel, bold = true })
  hi("CursorLine", { bg = p.panel })
  hi("CursorColumn", { bg = p.panel })
  hi("ColorColumn", { bg = p.panel })
  hi("Cursor", { fg = p.on_primary, bg = p.primary })
  hi("Visual", { fg = p.fg, bg = p.primary_container })
  hi("VisualNOS", { bg = p.primary_container })
  hi("Search", { fg = p.on_primary, bg = p.tertiary })
  hi("IncSearch", { fg = p.on_primary, bg = p.primary, bold = true })
  hi("CurSearch", { fg = p.on_primary, bg = p.primary, bold = true })
  hi("MatchParen", { fg = p.tertiary, bg = p.high, bold = true })
  hi("WinSeparator", { fg = p.line, bg = p.surface })
  hi("VertSplit", { fg = p.line, bg = p.surface })
  hi("StatusLine", { fg = p.fg, bg = p.panel, bold = true })
  hi("StatusLineNC", { fg = p.fg_dim, bg = p.ground })
  hi("TabLine", { fg = p.fg_dim, bg = p.ground })
  hi("TabLineFill", { bg = p.ground })
  hi("TabLineSel", { fg = p.fg, bg = p.panel, bold = true })
  hi("Pmenu", { fg = p.fg, bg = p.panel })
  hi("PmenuSel", { fg = p.fg, bg = p.primary_container, bold = true })
  hi("PmenuSbar", { bg = p.container })
  hi("PmenuThumb", { bg = p.line })
  hi("NonText", { fg = p.line })
  hi("EndOfBuffer", { fg = p.surface })
  hi("Folded", { fg = p.fg_dim, bg = p.panel })
  hi("FoldColumn", { fg = p.outline, bg = p.surface })
  hi("MsgArea", { fg = p.fg, bg = p.ground })
  hi("ModeMsg", { fg = p.primary, bold = true })
  hi("MoreMsg", { fg = p.tertiary })
  hi("WarningMsg", { fg = p.tertiary, bold = true })
  hi("ErrorMsg", { fg = p.error, bold = true })
  hi("Directory", { fg = p.primary, bold = true })
  hi("Title", { fg = p.primary, bold = true })

  -- Diff
  hi("DiffAdd", { fg = p.green, bg = p.panel })
  hi("DiffChange", { fg = p.tertiary, bg = p.panel })
  hi("DiffDelete", { fg = p.error, bg = p.error_container })
  hi("DiffText", { fg = p.fg, bg = p.primary_container, bold = true })

  -- Syntax
  hi("Comment", { fg = p.outline, italic = true })
  hi("Constant", { fg = p.tertiary })
  hi("String", { fg = p.green })
  hi("Character", { fg = p.green })
  hi("Number", { fg = p.tertiary })
  hi("Boolean", { fg = p.primary, bold = true })
  hi("Float", { fg = p.tertiary })
  hi("Identifier", { fg = p.fg })
  hi("Function", { fg = p.primary })
  hi("Statement", { fg = p.secondary, bold = true })
  hi("Conditional", { fg = p.secondary, bold = true })
  hi("Repeat", { fg = p.secondary, bold = true })
  hi("Keyword", { fg = p.primary, italic = true })
  hi("Operator", { fg = p.fg_dim })
  hi("PreProc", { fg = p.tertiary })
  hi("Type", { fg = p.secondary })
  hi("Special", { fg = p.tertiary })
  hi("Delimiter", { fg = p.fg_dim })
  hi("Underlined", { fg = p.cyan, underline = true })
  hi("Todo", { fg = p.on_primary, bg = p.tertiary, bold = true })
  hi("Error", { fg = p.error, bg = p.error_container, bold = true })

  -- Diagnostics
  hi("DiagnosticError", { fg = p.error })
  hi("DiagnosticWarn", { fg = p.tertiary })
  hi("DiagnosticInfo", { fg = p.blue })
  hi("DiagnosticHint", { fg = p.cyan })
  hi("DiagnosticUnderlineError", { sp = p.error, undercurl = true })
  hi("DiagnosticUnderlineWarn", { sp = p.tertiary, undercurl = true })
  hi("DiagnosticUnderlineInfo", { sp = p.blue, undercurl = true })
  hi("DiagnosticUnderlineHint", { sp = p.cyan, undercurl = true })

  last_signature = files_signature()
  return p
end

function M.reload_if_changed()
  local sig = files_signature()
  if last_signature and sig == last_signature then
    return false
  end
  M.apply()
  return true
end

function M.setup()
  M.apply()
  local group = vim.api.nvim_create_augroup("NeoChudTheme", { clear = true })
  vim.api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      M.reload_if_changed()
    end,
  })
end

return M
