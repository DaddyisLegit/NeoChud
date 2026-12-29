-- NeoChud - VS Code-style Autocomplete Engine
--
-- Provides fast, ranked completion candidates to both:
--   1. The Quickshell floating AutocompletePopup (via `M.complete_sync()` called
--      over Msgpack-RPC by `backend/nvim_bridge.py`).
--   2. Standard terminal/TUI Neovim via `completeopt` and `<C-Space>`.
--
-- Sources combined and deduplicated:
--   - Filesystem paths inside string literals containing `/` (e.g. `./ui/`)
--   - Language keywords for the active filetype
--   - Identifiers from the current buffer (and other listed buffers)
--   - Attached Neovim LSP server hints (cached synchronously when available)
--
-- Extending language support: add keywords to `LANGUAGE_KEYWORDS[<ft>]` below.

local M = {}

local LANGUAGE_KEYWORDS = {
  lua = {
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
    "true", "until", "while", "require", "pairs", "ipairs", "pcall", "xpcall",
    "tonumber", "tostring", "type", "table", "string", "math", "vim", "vim.api",
    "vim.fn", "vim.opt", "vim.g", "vim.keymap", "vim.lsp", "vim.diagnostic",
  },
  python = {
    "False", "None", "True", "and", "as", "assert", "async", "await", "break",
    "class", "continue", "def", "del", "elif", "else", "except", "finally",
    "for", "from", "global", "if", "import", "in", "is", "lambda", "nonlocal",
    "not", "or", "pass", "raise", "return", "try", "while", "with", "yield",
    "self", "len", "print", "range", "enumerate", "isinstance", "Path", "dict",
    "list", "str", "int", "bool", "float", "asyncio", "json", "subprocess",
  },
  javascript = {
    "async", "await", "break", "case", "catch", "class", "const", "continue",
    "default", "delete", "do", "else", "export", "extends", "false", "finally",
    "for", "function", "if", "import", "in", "instanceof", "let", "new", "null",
    "of", "return", "static", "super", "switch", "this", "throw", "true", "try",
    "typeof", "undefined", "var", "void", "while", "console", "JSON", "Promise",
  },
  typescript = {
    "async", "await", "boolean", "class", "const", "enum", "export", "extends",
    "false", "function", "if", "implements", "import", "interface", "let", "null",
    "number", "private", "public", "readonly", "return", "string", "true", "type",
    "undefined", "unknown", "void", "Promise", "Record", "Partial", "Array",
  },
  qml = {
    "import", "property", "readonly", "required", "signal", "function", "component",
    "Item", "Rectangle", "Text", "TextInput", "TextArea", "MouseArea", "Row",
    "Column", "RowLayout", "ColumnLayout", "ListView", "Repeater", "Flickable",
    "ScrollView", "Canvas", "Timer", "Binding", "Layout", "anchors", "color",
    "width", "height", "visible", "enabled", "focus", "radius", "border",
    "onClicked", "onPressed", "onCompleted", "onTextChanged", "QtQuick",
  },
  go = {
    "break", "case", "chan", "const", "continue", "default", "defer", "else",
    "fallthrough", "for", "func", "go", "goto", "if", "import", "interface",
    "map", "package", "range", "return", "select", "struct", "switch", "type",
    "var", "error", "string", "int", "bool", "nil", "true", "false", "make", "append",
  },
  rust = {
    "as", "async", "await", "break", "const", "continue", "crate", "dyn", "else",
    "enum", "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop",
    "match", "mod", "move", "mut", "pub", "ref", "return", "self", "Self",
    "static", "struct", "super", "trait", "true", "type", "unsafe", "use", "where",
    "while", "Option", "Result", "Some", "None", "Ok", "Err", "String", "Vec",
  },
  sh = {
    "if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while",
    "until", "case", "esac", "function", "local", "export", "return", "exit",
    "echo", "printf", "read", "test", "set", "cd", "mkdir", "rm", "cp", "mv",
    "grep", "sed", "awk", "command", "true", "false",
  },
  c = {
    "auto", "break", "case", "char", "const", "continue", "default", "do",
    "double", "else", "enum", "extern", "float", "for", "goto", "if", "inline",
    "int", "long", "register", "return", "short", "signed", "sizeof", "static",
    "struct", "switch", "typedef", "union", "unsigned", "void", "volatile", "while",
  },
}
LANGUAGE_KEYWORDS.bash = LANGUAGE_KEYWORDS.sh
LANGUAGE_KEYWORDS.zsh = LANGUAGE_KEYWORDS.sh
LANGUAGE_KEYWORDS.cpp = LANGUAGE_KEYWORDS.c
LANGUAGE_KEYWORDS.javascriptreact = LANGUAGE_KEYWORDS.javascript
LANGUAGE_KEYWORDS.typescriptreact = LANGUAGE_KEYWORDS.typescript

-- Score a candidate against a prefix (higher is better; 0 = no match)
local function score_match(prefix, word)
  local pl = prefix:lower()
  local wl = word:lower()
  if pl == "" then
    return 10
  end
  if wl == pl then
    return 0 -- Exact match already typed
  end
  if wl:sub(1, #pl) == pl then
    local case_bonus = word:sub(1, #prefix) == prefix and 25 or 0
    return 200 + case_bonus - math.min(#word, 80)
  end
  -- Subsequence match for VS Code-like fuzzy filtering
  local pi = 1
  local streak = 0
  local score = 0
  for wi = 1, #wl do
    if pi <= #pl and wl:sub(wi, wi) == pl:sub(pi, pi) then
      pi = pi + 1
      streak = streak + 1
      score = score + 6 + streak * 3
    else
      streak = 0
    end
  end
  if pi > #pl then
    return score - math.min(#word, 60)
  end
  return 0
end

local function add_candidate(results, seen, word, kind, detail, score, source)
  if not word or word == "" or seen[word] or score <= 0 then
    return
  end
  seen[word] = true
  table.insert(results, {
    word = word,
    label = word,
    kind = kind,
    detail = detail or "",
    score = score,
    source = source or "",
  })
end

local function collect_path_candidates(before_cursor, max_items)
  -- Match trailing path fragment inside quotes or whitespace
  local raw = before_cursor:match('["\']([%w_.%-%/]+)$') or before_cursor:match('(%./[%w_.%-%/]*)$')
  if not raw or not raw:find("/") then
    return nil, {}
  end

  local dir_part = raw:match("^(.*/)") or "./"
  local file_prefix = raw:sub(#dir_part + 1)
  local base_dir = dir_part:sub(1, 1) == "/" and dir_part or (vim.fn.getcwd() .. "/" .. dir_part)
  local entries = vim.fn.readdir(base_dir)
  if type(entries) ~= "table" then
    return file_prefix, {}
  end

  local items = {}
  local seen = {}
  for _, name in ipairs(entries) do
    if name:sub(1, 1) ~= "." or file_prefix:sub(1, 1) == "." then
      local s = score_match(file_prefix, name)
      if file_prefix == "" then
        s = 120
      end
      if s > 0 then
        local is_dir = vim.fn.isdirectory(base_dir .. "/" .. name) == 1
        local suffix = is_dir and "/" or ""
        add_candidate(items, seen, name .. suffix, "path", is_dir and "folder" or "file", s, "path")
      end
    end
  end
  table.sort(items, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.label < b.label
  end)
  while #items > max_items do
    table.remove(items)
  end
  return file_prefix, items
end

-- Collect completion suggestions synchronously at the current cursor position.
-- Returns { prefix, items, cursor_row, cursor_col, mode }.
function M.complete_sync(opts)
  local cfg = require("ryoku_ide.config").get().autocomplete
  local max_items = (opts and opts.max_items) or cfg.max_items or 20
  local min_chars = (opts and opts.min_chars) or cfg.min_chars or 1
  local force = opts and opts.force or false

  local bufnr = vim.api.nvim_get_current_buf()
  local mode = vim.api.nvim_get_mode().mode
  if not force and not mode:find("^i") then
    return { prefix = "", items = {}, active = false }
  end

  local pos = vim.api.nvim_win_get_cursor(0)
  local row, col = pos[1], pos[2]
  local line = vim.api.nvim_get_current_line()
  local before = line:sub(1, col)

  -- 1. Filesystem path completion if cursor is inside a path token
  if cfg.include_paths then
    local path_prefix, path_items = collect_path_candidates(before, max_items)
    if path_prefix ~= nil and #path_items > 0 then
      return {
        prefix = path_prefix,
        items = path_items,
        row = row,
        col = col + 1,
        active = true,
        kind = "path",
      }
    end
  end

  local prefix = before:match("([%w_%.]+)$") or ""
  -- Support method/member completion like `vim.api.` by matching after last dot if needed
  local short_prefix = before:match("([%w_]+)$") or ""
  local active_prefix = short_prefix ~= "" and short_prefix or prefix

  if not force and #active_prefix < min_chars then
    return { prefix = active_prefix, items = {}, active = false }
  end

  local results = {}
  local seen = {}

  -- 2. Attached LSP synchronous request (best-effort, fast timeout)
  if cfg.include_lsp then
    local clients = vim.lsp.get_clients({ bufnr = bufnr })
    if #clients > 0 then
      local ok, lsp_res = pcall(vim.lsp.buf_request_sync, bufnr, "textDocument/completion", vim.lsp.util.make_position_params(0, "utf-8"), 120)
      if ok and type(lsp_res) == "table" then
        for _, res in pairs(lsp_res) do
          local body = res and res.result
          local list = type(body) == "table" and (body.items or body) or nil
          if type(list) == "table" then
            for _, item in ipairs(list) do
              local label = item.insertText or item.label
              if type(label) == "string" and #label > 0 then
                -- Strip simple snippet placeholders like ${1:name} for clean insertion
                local clean = label:gsub("%${%d+:([^}]*)}", "%1"):gsub("%$%d+", "")
                local s = score_match(active_prefix, item.label or clean)
                if force and active_prefix == "" then
                  s = 150
                end
                add_candidate(results, seen, clean, "lsp", item.detail or "LSP", s + 80, "lsp")
              end
            end
          end
        end
      end
    end
  end

  -- 3. Language keywords
  local ft = vim.bo[bufnr].filetype
  if cfg.include_keywords and LANGUAGE_KEYWORDS[ft] then
    for _, kw in ipairs(LANGUAGE_KEYWORDS[ft]) do
      local target = prefix:find("%.") and kw or kw
      local s = score_match(prefix:find("%.") and prefix or active_prefix, target)
      if force and active_prefix == "" then
        s = 90
      end
      add_candidate(results, seen, target, "kw", ft, s + 20, "keyword")
    end
  end

  -- 4. Identifiers from current buffer + open listed buffers
  if cfg.include_buffers then
    local bufs = { bufnr }
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if b ~= bufnr and vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted then
        table.insert(bufs, b)
      end
    end
    for b_idx, b in ipairs(bufs) do
      local line_count = vim.api.nvim_buf_line_count(b)
      local limit = math.min(line_count, b_idx == 1 and 1500 or 400)
      local lines = vim.api.nvim_buf_get_lines(b, 0, limit, false)
      local boost = b_idx == 1 and 15 or 0
      for _, l in ipairs(lines) do
        for word in l:gmatch("[%a_][%w_]+") do
          if #word >= 2 and #word <= 64 then
            local s = score_match(active_prefix, word)
            if force and active_prefix == "" then
              s = 60
            end
            if s > 0 then
              add_candidate(results, seen, word, "var", b_idx == 1 and "buffer" or "open file", s + boost, "buffer")
            end
          end
        end
      end
    end
  end

  table.sort(results, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    if #a.word ~= #b.word then
      return #a.word < #b.word
    end
    return a.word < b.word
  end)

  while #results > max_items do
    table.remove(results)
  end

  return {
    prefix = prefix:find("%.") and prefix or active_prefix,
    items = results,
    row = row,
    col = col + 1,
    active = #results > 0,
    kind = "text",
  }
end

-- Replace the active prefix before the cursor with `word` safely inside Insert or Normal mode.
function M.accept(word, prefix)
  if type(word) ~= "string" or word == "" then
    return false
  end
  prefix = type(prefix) == "string" and prefix or ""
  local pos = vim.api.nvim_win_get_cursor(0)
  local row0 = pos[1] - 1
  local col = pos[2]
  local start_col = math.max(0, col - #prefix)
  vim.api.nvim_buf_set_text(0, row0, start_col, row0, col, { word })
  vim.api.nvim_win_set_cursor(0, { row0 + 1, start_col + #word })
  return true
end

function M.setup()
  _G.NeoChudComplete = M.complete_sync
  _G.NeoChudAcceptCompletion = M.accept
  -- Keep native Neovim popup completion ergonomic in TUI mode too
  vim.opt.completeopt = { "menu", "menuone", "noselect" }
  vim.opt.pumheight = 12
end

return M
