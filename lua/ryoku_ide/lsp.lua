-- NeoChud - Optional Built-in LSP Setup & Navigation Helpers
--
-- Uses Neovim 0.11+'s native `vim.lsp.config` / `vim.lsp.enable` API to wire up
-- installed language servers automatically WITHOUT requiring Mason or external plugins.
-- Missing servers are silently skipped so startup stays clean and fast.
--
-- Also exposes safe, synchronous/quick-timeout navigation helpers used by the
-- Quickshell right-click menu and shortcuts (F12, Shift+F12, K, F2).

local M = {}

local function has_client(bufnr)
  if not vim.lsp or not vim.lsp.get_clients then
    return false
  end
  return #vim.lsp.get_clients({ bufnr = bufnr or 0 }) > 0
end

local function uri_to_path(uri)
  if type(uri) ~= "string" or uri == "" then
    return ""
  end
  local ok, p = pcall(vim.uri_to_fname, uri)
  return ok and p or ""
end

local function normalize_locations(result)
  local items = {}
  if type(result) ~= "table" then
    return items
  end
  local raw = result
  if raw.uri or raw.targetUri then
    raw = { raw }
  end
  local cwd = vim.fn.getcwd()
  local prefix = cwd .. "/"
  for _, loc in ipairs(raw) do
    local uri = loc.uri or loc.targetUri
    local range = loc.range or loc.targetSelectionRange or loc.targetRange
    local path = uri_to_path(uri)
    if path ~= "" and range and range.start then
      local rel = path:sub(1, #prefix) == prefix and path:sub(#prefix + 1) or path
      local lnum = (range.start.line or 0) + 1
      local col = (range.start.character or 0) + 1
      local preview = ""
      local f = io.open(path, "r")
      if f then
        local idx = 1
        for line in f:lines() do
          if idx == lnum then
            preview = line:gsub("^%s+", ""):sub(1, 140)
            break
          end
          idx = idx + 1
        end
        f:close()
      end
      table.insert(items, {
        path = path,
        rel = rel,
        name = vim.fn.fnamemodify(path, ":t"),
        line = lnum,
        col = col,
        text = preview,
      })
    end
  end
  return items
end

function M.definition()
  local bufnr = vim.api.nvim_get_current_buf()
  if not has_client(bufnr) then
    return { ok = false, message = "No LSP server attached to this buffer" }
  end
  local params = vim.lsp.util.make_position_params(0, "utf-8")
  local ok, res = pcall(vim.lsp.buf_request_sync, bufnr, "textDocument/definition", params, 800)
  if not ok or type(res) ~= "table" then
    return { ok = false, message = "LSP definition request timed out" }
  end
  local locs = {}
  for _, r in pairs(res) do
    if r and r.result then
      for _, loc in ipairs(normalize_locations(r.result)) do
        table.insert(locs, loc)
      end
    end
  end
  if #locs == 0 then
    return { ok = false, message = "No definition found" }
  end
  if #locs == 1 then
    local target = locs[1]
    vim.cmd.edit(vim.fn.fnameescape(target.path))
    pcall(vim.api.nvim_win_set_cursor, 0, { target.line, math.max(0, target.col - 1) })
    pcall(vim.cmd, "normal! zz")
    return { ok = true, jumped = true, location = target }
  end
  return { ok = true, jumped = false, items = locs, title = "Definitions" }
end

function M.references()
  local bufnr = vim.api.nvim_get_current_buf()
  if not has_client(bufnr) then
    return { ok = false, message = "No LSP server attached to this buffer" }
  end
  local params = vim.lsp.util.make_position_params(0, "utf-8")
  params.context = { includeDeclaration = true }
  local ok, res = pcall(vim.lsp.buf_request_sync, bufnr, "textDocument/references", params, 1000)
  if not ok or type(res) ~= "table" then
    return { ok = false, message = "LSP references request timed out" }
  end
  local locs = {}
  for _, r in pairs(res) do
    if r and r.result then
      for _, loc in ipairs(normalize_locations(r.result)) do
        table.insert(locs, loc)
      end
    end
  end
  if #locs == 0 then
    return { ok = false, message = "No references found" }
  end
  return { ok = true, items = locs, title = "References (" .. #locs .. ")" }
end

function M.hover()
  local bufnr = vim.api.nvim_get_current_buf()
  if not has_client(bufnr) then
    return { ok = false, message = "No LSP server attached to this buffer" }
  end
  local params = vim.lsp.util.make_position_params(0, "utf-8")
  local ok, res = pcall(vim.lsp.buf_request_sync, bufnr, "textDocument/hover", params, 800)
  if not ok or type(res) ~= "table" then
    return { ok = false, message = "LSP hover request timed out" }
  end
  local parts = {}
  for _, r in pairs(res) do
    local contents = r and r.result and r.result.contents
    if contents then
      local ok_md, lines = pcall(vim.lsp.util.convert_input_to_markdown_lines, contents)
      if ok_md and type(lines) == "table" then
        for _, l in ipairs(lines) do
          table.insert(parts, l)
        end
      elseif type(contents) == "string" then
        table.insert(parts, contents)
      end
    end
  end
  local text = vim.trim(table.concat(parts, "\n"))
  if text == "" then
    return { ok = false, message = "No hover documentation available" }
  end
  local pos = vim.api.nvim_win_get_cursor(0)
  return {
    ok = true,
    symbol = vim.fn.expand("<cword>"),
    text = text,
    line = pos[1],
    col = pos[2] + 1,
  }
end

function M.rename(new_name)
  local bufnr = vim.api.nvim_get_current_buf()
  if not has_client(bufnr) then
    return { ok = false, message = "No LSP server attached to this buffer" }
  end
  if type(new_name) ~= "string" or vim.trim(new_name) == "" then
    return { ok = false, message = "New symbol name cannot be empty" }
  end
  local params = vim.lsp.util.make_position_params(0, "utf-8")
  params.newName = vim.trim(new_name)
  local ok, res = pcall(vim.lsp.buf_request_sync, bufnr, "textDocument/rename", params, 1000)
  if not ok or type(res) ~= "table" then
    return { ok = false, message = "LSP rename request timed out" }
  end
  local applied = false
  for client_id, r in pairs(res) do
    if r and r.result then
      local client = vim.lsp.get_client_by_id(client_id)
      local enc = (client and client.offset_encoding) or "utf-16"
      local ok_apply = pcall(vim.lsp.util.apply_workspace_edit, r.result, enc)
      if ok_apply then
        applied = true
      end
    end
  end
  if not applied then
    return { ok = false, message = "LSP server returned no rename edits" }
  end
  return { ok = true, message = "Renamed symbol to " .. params.newName }
end

function M.setup()
  _G.NeoChudLspDefinition = M.definition
  _G.NeoChudLspReferences = M.references
  _G.NeoChudLspHover = M.hover
  _G.NeoChudLspRename = M.rename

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
