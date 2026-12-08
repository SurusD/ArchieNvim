-- A tiny dependency-free popup used by every Archie/Manager Archie view.
local api = vim.api
local cfg = require("archie.config")

local M = {}

local ns = api.nvim_create_namespace("archie.view")

local state = {
  buf = nil,
  win = nil,
  opts = nil,
  items = {},
  stack = {},
}

local extra_bound = {}

local augroup = nil

local function ensure_group()
  if augroup then
    return
  end
  augroup = api.nvim_create_augroup("ArchieUI", { clear = true })
  api.nvim_create_autocmd("WinClosed", {
    group = augroup,
    callback = function(ev)
      if state.win and tonumber(ev.match) == state.win then
        state.win, state.buf, state.opts, state.items, state.stack = nil, nil, nil, {}, {}
      end
    end,
  })
end

local hl_defaults = {
  ArchieNormal = { link = "NormalFloat" },
  ArchieBorder = { link = "FloatBorder" },
  ArchieTitle = { link = "Title" },
  ArchieCursorLine = { link = "CursorLine" },
  ArchieSection = { link = "Type" },
  ArchieName = { link = "Normal" },
  ArchieValue = { link = "String" },
  ArchieDesc = { link = "Comment" },
  ArchieMuted = { link = "Comment" },
  ArchieModified = { link = "DiagnosticWarn" },
  ArchieOk = { link = "DiagnosticOk" },
  ArchieWarn = { link = "DiagnosticWarn" },
  ArchieError = { link = "DiagnosticError" },
  ArchieBar = { link = "DiagnosticInfo" },
  ArchieBarEmpty = { link = "Comment" },
  ArchieKey = { link = "Special" },
}

local function ensure_hl()
  local user = (cfg.values.ui and cfg.values.ui.highlights) or {}
  for name, def in pairs(hl_defaults) do
    api.nvim_set_hl(0, name, user[name] or def)
  end
end

-- Helpers used by the views ------------------------------------------------

--- Pad text on the right to `width` cells.
---@param text string
---@param width integer
---@return string
function M.pad(text, width)
  local w = api.nvim_strwidth(text)
  if w >= width then
    return text
  end
  return text .. (" "):rep(width - w)
end

--- Shorten text to `width` cells, adding an ellipsis.
---@param text string
---@param width integer
---@return string
function M.truncate(text, width)
  if width <= 0 then
    return ""
  end
  if api.nvim_strwidth(text) <= width then
    return text
  end
  local chars = vim.fn.strchars(text)
  while chars > 0 and vim.fn.strdisplaywidth(vim.fn.strcharpart(text, 0, chars)) > width - 1 do
    chars = chars - 1
  end
  return vim.fn.strcharpart(text, 0, chars) .. "…"
end

--- A one-cell-per-unit progress bar of `width` cells.
---@param value number
---@param max number
---@param width integer
---@return string
function M.bar(value, max, width)
  if max <= 0 then
    return ("░"):rep(width)
  end
  local filled = math.floor(math.max(0, math.min(1, value / max)) * width + 0.5)
  return ("█"):rep(filled) .. ("░"):rep(math.max(0, width - filled))
end

--- Build a single segment item: M.row({ { "text", "Hl" }, ... }, action)
---@param segs table
---@param action? function
---@param data? any
---@return table
function M.row(segs, action, data)
  return { segs = segs, action = action, data = data }
end

-- Window -------------------------------------------------------------------

---@param lines string[]
---@return table
local function geometry(lines)
  local ui = cfg.values.ui
  local columns, rows = vim.o.columns, vim.o.lines
  local content = 10
  for _, line in ipairs(lines) do
    content = math.max(content, api.nvim_strwidth(line))
  end

  local width = math.max(content + 2, math.floor(columns * ui.width))
  width = math.min(width, ui.max_width, columns - 4)
  width = math.max(width, 24)

  local height = math.max(1, math.min(#lines, ui.max_height, rows - 4, math.floor(rows * ui.height)))
  return {
    width = width,
    height = height,
    row = math.max(1, math.floor((rows - height) / 2) - 1),
    col = math.max(0, math.floor((columns - width) / 2)),
  }
end

local function bind(buf)
  local function map(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true, desc = desc })
  end

  map("q", M.back, "Archie: back")
  map("<Esc>", M.back, "Archie: back")
  map("<CR>", function()
    M.select()
  end, "Archie: select")
  map("g?", function()
    local extra = (state.opts and state.opts.help) and "  " .. state.opts.help or ""
    vim.notify(
      "Archie: j/k move · <CR> select · q back · r refresh" .. extra,
      vim.log.levels.INFO
    )
  end, "Archie: help")
  map("r", M.refresh, "Archie: refresh")
end

local function create_window()
  local buf = api.nvim_create_buf(false, true)
  pcall(api.nvim_buf_set_name, buf, "archie://" .. tostring(buf))
  vim.bo[buf].filetype = "archie"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].undolevels = -1
  bind(buf)
  return buf
end

--- Bind per-view extra keymaps, removing ones from the previous view.
---@param buf integer
---@param map table|nil
local function bind_extra(buf, map)
  map = map or {}
  for lhs in pairs(extra_bound) do
    if not map[lhs] then
      pcall(vim.keymap.del, "n", lhs, { buffer = buf })
      extra_bound[lhs] = nil
    end
  end
  -- Restore default keys that the previous view's extras shadowed.
  bind(buf)
  for lhs, fn in pairs(map) do
    vim.keymap.set("n", lhs, fn, { buffer = buf, silent = true, nowait = true })
    extra_bound[lhs] = true
  end
end

---@param buf integer
---@param items table[]
local function draw(buf, items)
  local lines, marks = {}, {}
  for i, item in ipairs(items) do
    local parts, col = {}, 0
    for _, seg in ipairs(item.segs) do
      parts[#parts + 1] = seg[1]
      if seg[2] and #seg[1] > 0 then
        marks[#marks + 1] = { i - 1, col, col + #seg[1], seg[2] }
      end
      col = col + #seg[1]
    end
    lines[i] = table.concat(parts)
  end

  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    api.nvim_buf_set_extmark(buf, ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
end

--- Render the current view again.
---@param keep_cursor? boolean
function M.render(keep_cursor)
  local opts = state.opts
  if not opts then
    return
  end
  ensure_hl()
  ensure_group()

  local items = type(opts.items) == "function" and opts.items() or opts.items or {}
  state.items = items

  local prev_line = 1
  if keep_cursor and state.win and api.nvim_win_is_valid(state.win) then
    prev_line = api.nvim_win_get_cursor(state.win)[1]
  end

  if not state.buf or not api.nvim_buf_is_valid(state.buf) then
    state.buf = create_window()
    state.win = nil
  end

  if not state.win or not api.nvim_win_is_valid(state.win) then
    state.win = api.nvim_open_win(state.buf, true, {
      relative = "editor",
      width = 10,
      height = 1,
      row = 1,
      col = 0,
      style = "minimal",
      border = cfg.values.ui.border,
    })
    vim.wo[state.win].wrap = false
    vim.wo[state.win].number = false
    vim.wo[state.win].relativenumber = false
    vim.wo[state.win].signcolumn = "no"
    vim.wo[state.win].foldcolumn = "0"
    vim.wo[state.win].cursorline = true
    vim.wo[state.win].winhl = "Normal:ArchieNormal,CursorLine:ArchieCursorLine,FloatBorder:ArchieBorder"
  end

  draw(state.buf, items)
  bind_extra(state.buf, opts.keymaps)

  local lines = api.nvim_buf_get_lines(state.buf, 0, -1, false)
  local geo = geometry(lines)
  local footer = opts.footer or "j/k move · <CR> select · q back"
  if api.nvim_strwidth(footer) > geo.width - 4 then
    footer = M.truncate(footer, geo.width - 4)
  end

  api.nvim_win_set_config(state.win, {
    relative = "editor",
    width = geo.width,
    height = geo.height,
    row = geo.row,
    col = geo.col,
    style = "minimal",
    border = cfg.values.ui.border,
    title = " " .. (opts.title or "Archie") .. " ",
    title_pos = "center",
    footer = " " .. footer .. " ",
    footer_pos = "center",
  })

  api.nvim_set_current_win(state.win)
  local line = math.min(prev_line, math.max(1, #lines))
  pcall(api.nvim_win_set_cursor, state.win, { line, 0 })
end

--- Open a view. If a view is already open it becomes the "back" target.
---@param opts table
function M.open(opts)
  if state.win and api.nvim_win_is_valid(state.win) and state.opts then
    state.stack[#state.stack + 1] = {
      opts = state.opts,
      line = api.nvim_win_get_cursor(state.win)[1],
    }
  end
  state.opts = opts
  M.render(false)
end

--- Item under the cursor plus its line number.
---@return table|nil, integer
function M.current()
  if not state.win or not api.nvim_win_is_valid(state.win) then
    return nil, 1
  end
  local line = api.nvim_win_get_cursor(state.win)[1]
  return state.items[line], line
end

--- Re-render the current view (after a change).
function M.refresh()
  M.render(true)
end

--- Go back to the previous view, or close.
function M.back()
  local prev = table.remove(state.stack)
  if prev then
    state.opts = prev.opts
    local items = type(prev.opts.items) == "function" and prev.opts.items() or prev.opts.items or {}
    state.items = items
    M.render(false)
    local line = math.min(prev.line or 1, math.max(1, #items))
    pcall(api.nvim_win_set_cursor, state.win, { line, 0 })
    return
  end
  M.close()
end

--- Close the popup and forget the navigation history.
function M.close()
  state.stack = {}
  state.opts = nil
  state.items = {}
  if state.win and api.nvim_win_is_valid(state.win) then
    pcall(api.nvim_win_close, state.win, true)
  end
  state.win, state.buf = nil, nil
end

--- Run the action of the item under the cursor.
function M.select()
  if not state.win or not api.nvim_win_is_valid(state.win) then
    return
  end
  local line = api.nvim_win_get_cursor(state.win)[1]
  local item = state.items[line]
  if item and item.action then
    item.action()
  end
end

--- Is a view currently open?
---@return boolean
function M.is_open()
  return state.win ~= nil and api.nvim_win_is_valid(state.win)
end

return M
