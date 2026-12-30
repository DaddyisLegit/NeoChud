-- NeoChud - Optional Debugger Integration (nvim-dap)
--
-- Gracefully wraps `mfussenegger/nvim-dap` without making it a hard dependency.
-- When `nvim-dap` is installed in the user's Neovim config, exposes breakpoints,
-- stepping, stack frames, and local variables to the bottom Debug drawer.

local M = {}

local function get_dap()
  local ok, dap = pcall(require, "dap")
  if ok and type(dap) == "table" then
    return dap
  end
  return nil
end

local function collect_breakpoints()
  local out = {}
  local ok, bps_mod = pcall(require, "dap.breakpoints")
  if not ok or type(bps_mod) ~= "table" then
    return out
  end
  local all = bps_mod.get() or {}
  for bufnr, list in pairs(all) do
    local path = vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_name(bufnr) or ""
    for _, bp in ipairs(list) do
      table.insert(out, {
        path = path,
        name = path ~= "" and vim.fn.fnamemodify(path, ":t") or "[No Name]",
        line = bp.line or 1,
        condition = bp.condition or "",
      })
    end
  end
  table.sort(out, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    return a.line < b.line
  end)
  return out
end

function M.status()
  local dap = get_dap()
  if not dap then
    return {
      installed = false,
      active = false,
      status = "nvim-dap not installed",
      installHint = "Add 'mfussenegger/nvim-dap' to your Neovim plugins (plus debugpy/gdb/lldb-dap).",
      breakpoints = {},
      frames = {},
      variables = {},
    }
  end

  local session = dap.session and dap.session() or nil
  local active = session ~= nil
  local frames = {}
  local variables = {}
  local state_label = active and (session.stopped_thread_id and "Paused" or "Running") or "Idle"

  if active and session.current_frame then
    local cur = session.current_frame
    table.insert(frames, {
      id = cur.id or 0,
      name = cur.name or "<frame>",
      path = (cur.source and cur.source.path) or "",
      line = cur.line or 1,
    })
    if cur.scopes then
      for _, scope in ipairs(cur.scopes) do
        for _, v in ipairs(scope.variables or {}) do
          table.insert(variables, {
            scope = scope.name or "Local",
            name = v.name or "",
            value = tostring(v.value or ""),
            type = v.type or "",
          })
          if #variables >= 120 then
            break
          end
        end
      end
    end
  end

  return {
    installed = true,
    active = active,
    status = state_label,
    installHint = "",
    breakpoints = collect_breakpoints(),
    frames = frames,
    variables = variables,
  }
end

function M.action(kind)
  local dap = get_dap()
  if not dap then
    return {
      ok = false,
      message = "nvim-dap is not installed. Add mfussenegger/nvim-dap to enable debugging.",
      state = M.status(),
    }
  end

  local fn_map = {
    toggle_breakpoint = dap.toggle_breakpoint,
    continue = dap.continue,
    step_over = dap.step_over,
    step_into = dap.step_into,
    step_out = dap.step_out,
    stop = dap.terminate,
    restart = dap.restart,
  }
  local fn = fn_map[kind]
  if not fn then
    return { ok = false, message = "Unknown debug action: " .. tostring(kind), state = M.status() }
  end
  local ok, err = pcall(fn)
  if not ok then
    return { ok = false, message = tostring(err), state = M.status() }
  end
  return { ok = true, message = "DAP: " .. kind, state = M.status() }
end

function M.setup()
  _G.NeoChudDapStatus = M.status
  _G.NeoChudDapAction = M.action
end

return M
