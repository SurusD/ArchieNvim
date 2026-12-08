-- Inspecting, editing and persisting keymaps from Manager Archie.
local M = {}

local store = require("archie.store")

M.modes = {
  { mode = "n", label = "NORMAL" },
  { mode = "x", label = "VISUAL" },
  { mode = "s", label = "SELECT" },
  { mode = "o", label = "OPERATOR" },
  { mode = "i", label = "INSERT" },
  { mode = "l", label = "LANG-ARG" },
  { mode = "c", label = "CMDLINE" },
  { mode = "t", label = "TERMINAL" },
}

local function notify(msg, level)
  vim.notify("Archie: " .. msg, level or vim.log.levels.WARN)
end

--- Translate internal key codes (e.g. a raw CR) to "<CR>".
---@param keys string
---@return string
function M.keytrans(keys)
  if type(keys) ~= "string" then
    return ""
  end
  local ok, res = pcall(vim.fn.keytrans, keys)
  return ok and res or keys
end

--- Canonical form used to match a stored mapping with a live one.
--- `<leader>` is expanded the same way vim.keymap.set expands it.
---@param lhs string
---@return string
function M.canonical(lhs)
  local leader = vim.g.mapleader or "\\"
  local localleader = vim.g.maplocalleader or leader
  local s = lhs
  s = s:gsub("<[Ll][Ee][Aa][Dd][Ee][Rr]>", function()
    return leader
  end)
  s = s:gsub("<[Ll][Oo][Cc][Aa][Ll][Ll][Ee][Aa][Dd][Ee][Rr]>", function()
    return localleader
  end)
  local ok, res = pcall(vim.api.nvim_replace_termcodes, s, true, true, true)
  return ok and res or s
end

--- Show a mapping's key with `<leader>` instead of the literal leader key.
---@param lhs string
---@return string
function M.display_lhs(lhs)
  local txt = M.keytrans(lhs)
  local leader = M.keytrans(vim.g.mapleader or "\\")
  local localleader = M.keytrans(vim.g.maplocalleader or vim.g.mapleader or "\\")
  local function starts_with(s, prefix)
    return prefix ~= "" and s:sub(1, #prefix) == prefix
  end
  if vim.g.maplocalleader and localleader ~= leader and starts_with(txt, localleader) then
    return "<localleader>" .. txt:sub(#localleader + 1)
  end
  if starts_with(txt, leader) then
    return "<leader>" .. txt:sub(#leader + 1)
  end
  return txt
end

---@param map table
---@return table
local function opts_from(map)
  local opts = {}
  if map.noremap == true or map.noremap == 1 then
    opts.noremap = true
  end
  if map.silent == true or map.silent == 1 then
    opts.silent = true
  end
  if map.expr == true or map.expr == 1 then
    opts.expr = true
  end
  if map.nowait == true or map.nowait == 1 then
    opts.nowait = true
  end
  if map.desc and map.desc ~= "" then
    opts.desc = map.desc
  end
  return opts
end

--- Recording of the "original" mapping, used by Reset.
---@param map table
---@return table
local function snapshot(map)
  return {
    mode = map.mode,
    lhs = map.lhs,
    rhs = M.keytrans(map.rhs or ""),
    opts = opts_from(map),
  }
end

--- All mappings of the current session, sorted by mode then key.
---@return table[]
function M.list()
  local out, seen = {}, {}
  for _, m in ipairs(M.modes) do
    for _, map in ipairs(vim.api.nvim_get_keymap(m.mode)) do
      local id = map.mode .. "\0" .. map.lhs
      if not seen[id] then
        seen[id] = true
        out[#out + 1] = {
          mode = map.mode,
          lhs = map.lhs,
          rhs = M.keytrans(map.rhs or ""),
          callback = map.callback,
          desc = map.desc or "",
          buffer = map.buffer == 1 or map.buffer == true,
          opts = opts_from(map),
          canon = M.canonical(map.lhs),
        }
      end
    end
  end

  -- Attach the saved record (if any) so the UI can reset it.
  for _, entry in ipairs(out) do
    for _, rec in ipairs(store.data.keymaps.overrides) do
      local canon = rec.canon or M.canonical(rec.lhs)
      if rec.mode == entry.mode and canon == entry.canon then
        entry.override = rec
        entry.original_lhs = rec.original and rec.original.lhs or nil
      end
    end
  end

  table.sort(out, function(a, b)
    if a.mode == b.mode then
      return M.display_lhs(a.lhs) < M.display_lhs(b.lhs)
    end
    return a.mode < b.mode
  end)

  return out
end

--- label for a mode, e.g. "n" -> "NORMAL"
---@param mode string
---@return string
function M.mode_label(mode)
  for _, m in ipairs(M.modes) do
    if m.mode == mode then
      return m.label
    end
  end
  return mode:upper()
end

-- Records -------------------------------------------------------------------

---@param mode string
---@param lhs string
---@return integer|nil index, table|nil record
local function find_override(mode, lhs)
  local canon = M.canonical(lhs)
  for i, rec in ipairs(store.data.keymaps.overrides) do
    local rec_canon = rec.canon or M.canonical(rec.lhs)
    if
      rec.mode == mode
      and (
        rec_canon == canon
        or (rec.original and M.canonical(rec.original.lhs) == canon)
      )
    then
      return i, rec
    end
  end
end

---@param mode string
---@param lhs string
---@return integer|nil index
local function find_removed(mode, lhs)
  local canon = M.canonical(lhs)
  for i, rec in ipairs(store.data.keymaps.removed) do
    local rec_canon = rec.canon or M.canonical(rec.lhs)
    if rec.mode == mode and rec_canon == canon then
      return i
    end
  end
end

---@param mode string
---@param lhs string
local function remember_removed(mode, lhs, restore_with)
  local i = find_removed(mode, lhs)
  if i then
    table.remove(store.data.keymaps.removed, i)
  end
  local rec = { mode = mode, lhs = lhs, canon = M.canonical(lhs) }
  if restore_with and restore_with.rhs and restore_with.rhs ~= "" then
    rec.rhs = restore_with.rhs
    rec.opts = restore_with.opts
  end
  store.data.keymaps.removed[#store.data.keymaps.removed + 1] = rec
end

-- Actions -------------------------------------------------------------------

--- Apply every saved mapping. Runs late in startup so user config wins.
function M.apply()
  local km = store.data.keymaps

  for _, rec in ipairs(km.removed) do
    pcall(vim.keymap.del, rec.mode, rec.lhs)
  end

  for _, rec in ipairs(km.overrides) do
    if type(rec.rhs) == "string" then
      local ok = pcall(vim.keymap.set, rec.mode, rec.lhs, rec.rhs, rec.opts or {})
      if not ok then
        notify(("could not restore mapping %s (%s)"):format(rec.lhs, rec.mode), vim.log.levels.WARN)
      end
    end
  end
end

--- Change the key of an existing mapping.
---@param entry table
---@param new_lhs string
---@return boolean
function M.set_lhs(entry, new_lhs)
  if new_lhs == "" then
    return false
  end
  if new_lhs == entry.lhs then
    return true
  end

  if entry.buffer then
    pcall(vim.keymap.del, entry.mode, entry.lhs)
    local ok
    if entry.callback then
      ok = pcall(vim.keymap.set, entry.mode, new_lhs, entry.callback, entry.opts)
    else
      ok = pcall(vim.keymap.set, entry.mode, new_lhs, entry.rhs, entry.opts)
    end
    notify("buffer-local mapping changed for this session only", vim.log.levels.INFO)
    return ok
  end

  if entry.callback or entry.rhs == "" then
    pcall(vim.keymap.del, entry.mode, entry.lhs)
    pcall(vim.keymap.set, entry.mode, new_lhs, entry.callback, entry.opts)
    notify(
      "mapping is a Lua function: changed now, but it cannot be saved for the next start",
      vim.log.levels.WARN
    )
    return true
  end

  -- Remove the old key for good, then save the new one.
  pcall(vim.keymap.del, entry.mode, entry.lhs)
  local idx, rec = find_override(entry.mode, entry.lhs)
  if idx then
    table.remove(store.data.keymaps.overrides, idx)
  end
  remember_removed(entry.mode, entry.lhs, { rhs = entry.rhs, opts = entry.opts })

  store.data.keymaps.overrides[#store.data.keymaps.overrides + 1] = {
    mode = entry.mode,
    lhs = new_lhs,
    canon = M.canonical(new_lhs),
    rhs = entry.rhs,
    opts = entry.opts,
    original = (rec and rec.original) or snapshot(entry),
  }
  store.save()

  local ok = pcall(vim.keymap.set, entry.mode, new_lhs, entry.rhs, entry.opts)
  if not ok then
    notify(("could not set %s (%s)"):format(new_lhs, entry.mode), vim.log.levels.ERROR)
  end
  return ok
end

--- Change the command (rhs) of an existing mapping.
---@param entry table
---@param new_rhs string
---@return boolean
function M.set_rhs(entry, new_rhs)
  if entry.callback then
    notify("this mapping uses a Lua function and cannot be edited here", vim.log.levels.WARN)
    return false
  end
  if entry.buffer then
    pcall(vim.keymap.set, entry.mode, entry.lhs, new_rhs, entry.opts)
    notify("buffer-local mapping changed for this session only", vim.log.levels.INFO)
    return true
  end

  local _, rec = find_override(entry.mode, entry.lhs)
  if rec then
    rec.rhs = new_rhs
  else
    store.data.keymaps.overrides[#store.data.keymaps.overrides + 1] = {
      mode = entry.mode,
      lhs = entry.lhs,
      canon = M.canonical(entry.lhs),
      rhs = new_rhs,
      opts = entry.opts,
      original = snapshot(entry),
    }
  end
  store.save()

  pcall(vim.keymap.set, entry.mode, entry.lhs, new_rhs, entry.opts)
  return true
end

--- Delete a mapping and remember that it should stay deleted.
---@param entry table
function M.delete(entry)
  pcall(vim.keymap.del, entry.mode, entry.lhs)
  if entry.buffer then
    notify("buffer-local mapping deleted for this session only", vim.log.levels.INFO)
    return
  end

  local idx = find_override(entry.mode, entry.lhs)
  if idx then
    table.remove(store.data.keymaps.overrides, idx)
  end
  remember_removed(entry.mode, entry.lhs, { rhs = entry.rhs, opts = entry.opts })
  store.save()
end

--- Create a new mapping.
---@param mode string
---@param lhs string
---@param rhs string
---@param opts? table
function M.add(mode, lhs, rhs, opts)
  opts = opts or {}
  local ok = pcall(vim.keymap.set, mode, lhs, rhs, opts)
  if not ok then
    notify(("could not create %s (%s)"):format(lhs, mode), vim.log.levels.ERROR)
    return false
  end
  store.data.keymaps.overrides[#store.data.keymaps.overrides + 1] = {
    mode = mode,
    lhs = lhs,
    canon = M.canonical(lhs),
    rhs = rhs,
    opts = opts,
  }
  store.save()
  return true
end

--- Undo a change made through Manager Archie.
---@param entry table
---@return boolean
function M.reset(entry)
  local idx, rec = find_override(entry.mode, entry.lhs)
  if not idx and entry.original_lhs then
    idx, rec = find_override(entry.mode, entry.original_lhs)
  end

  pcall(vim.keymap.del, entry.mode, entry.lhs)

  if rec then
    table.remove(store.data.keymaps.overrides, idx)
    local original = rec.original
    if original then
      local r = find_removed(original.mode, original.lhs)
      if r then
        table.remove(store.data.keymaps.removed, r)
      end
      if original.rhs and original.rhs ~= "" then
        pcall(vim.keymap.set, original.mode, original.lhs, original.rhs, original.opts or {})
      end
    end
    store.save()
    return true
  end

  local r = find_removed(entry.mode, entry.lhs)
  if r then
    local removed = table.remove(store.data.keymaps.removed, r)
    if removed.rhs and removed.rhs ~= "" then
      pcall(vim.keymap.set, removed.mode, removed.lhs, removed.rhs, removed.opts or {})
    end
    store.save()
    return true
  end

  notify("nothing to reset for this mapping", vim.log.levels.INFO)
  return false
end

return M
