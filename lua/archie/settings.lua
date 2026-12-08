-- Reading, applying and persisting settings edited in Manager Archie.
local M = {}

local store = require("archie.store")
local options = require("archie.options")

local function notify(msg, level)
  vim.notify("Archie: " .. msg, level or vim.log.levels.WARN)
end

--- "global" | "win" | "buf"
---@param name string
---@return string
local function scope_of(name)
  local info = options.info(name)
  return info and info.scope or "global"
end

--- Write an option to the global value *and* the current window/buffer when it
--- has a local scope, so the change is visible right away.
---@param name string
---@param value any
---@return boolean
local function write_option(name, value)
  local scope = scope_of(name)
  local ok = pcall(function()
    vim.o[name] = value
  end)

  if scope == "win" then
    ok = pcall(function()
      vim.wo[0][name] = value
    end) or ok
  elseif scope == "buf" then
    ok = pcall(function()
      vim.bo[0][name] = value
    end) or ok
  end

  return ok
end

---@param name string
---@param kind "option"|"global"
---@return any
function M.get(name, kind)
  if kind == "global" then
    return vim.g[name]
  end

  local scope = scope_of(name)
  if scope == "win" then
    local ok, value = pcall(function()
      return vim.wo[0][name]
    end)
    if ok then
      return value
    end
  elseif scope == "buf" then
    local ok, value = pcall(function()
      return vim.bo[0][name]
    end)
    if ok then
      return value
    end
  end

  local ok, value = pcall(function()
    return vim.o[name]
  end)
  return ok and value or nil
end

--- Default value as reported by Neovim (nil for vim.g entries).
---@param name string
---@param kind "option"|"global"
---@return any
function M.default(name, kind)
  if kind == "global" then
    return nil
  end
  local info = options.info(name)
  return info and info.default or nil
end

--- Saved (persisted) value, if the user ever changed this setting.
---@param name string
---@param kind "option"|"global"
---@return any, boolean
function M.saved(name, kind)
  local section = kind == "global" and store.data.globals or store.data.settings
  local value = section[name]
  return value, value ~= nil
end

--- Human readable value, used by the UI.
---@param value any
---@param kind string
---@return string
function M.display(value, kind)
  if value == nil then
    return "unset"
  end
  if type(value) == "boolean" then
    return value and "On" or "Off"
  end
  if type(value) == "table" then
    return table.concat(value, ",")
  end
  if kind == "string" and value == "" then
    return "''"
  end
  return tostring(value)
end

--- Convert user input to the option's value type.
---@param opt table
---@param input string
---@return any, string|nil
function M.parse(opt, input)
  if opt[2] == "boolean" then
    local v = input:lower()
    if v == "true" or v == "on" or v == "yes" or v == "1" then
      return true
    elseif v == "false" or v == "off" or v == "no" or v == "0" then
      return false
    end
    return nil, "expected on/off"
  elseif opt[2] == "number" then
    local n = tonumber(input)
    if not n then
      return nil, "expected a number"
    end
    return n
  end
  return input
end

--- Change a setting immediately and remember it for the next start.
---@param name string
---@param value any
---@param kind "option"|"global"
---@return boolean
function M.set(name, value, kind)
  kind = kind or "option"

  if kind == "global" then
    if name == "colorscheme" then
      local ok, err = pcall(vim.cmd.colorscheme, value)
      if not ok then
        notify(tostring(err), vim.log.levels.ERROR)
        return false
      end
    else
      vim.g[name] = value
    end
    store.data.globals[name] = value
  else
    local ok = write_option(name, value)
    if not ok then
      notify(("invalid value for '%s'"):format(name), vim.log.levels.ERROR)
      return false
    end
    store.data.settings[name] = value
  end

  store.save()
  return true
end

--- Forget a saved value and restore Neovim's default.
---@param name string
---@param kind "option"|"global"
function M.reset(name, kind)
  kind = kind or "option"

  if kind == "global" then
    store.data.globals[name] = nil
    if name == "mapleader" then
      vim.g.mapleader = nil
    elseif name == "maplocalleader" then
      vim.g.maplocalleader = nil
    else
      vim.g[name] = nil
    end
    store.save()
    return
  end

  store.data.settings[name] = nil
  local default = M.default(name, kind)
  if default ~= nil then
    write_option(name, default)
  end
  store.save()
end

--- Apply every saved setting. Called on startup and after plugin configs ran.
function M.apply()
  local data = store.data
  local failed = {}

  for name, value in pairs(data.settings) do
    if not write_option(name, value) then
      failed[#failed + 1] = name
    end
  end

  -- Colorscheme last: it depends on 'background' and 'termguicolors'.
  local colorscheme = data.globals.colorscheme
  for name, value in pairs(data.globals) do
    if name ~= "colorscheme" then
      pcall(function()
        vim.g[name] = value
      end)
    end
  end
  if type(colorscheme) == "string" and colorscheme ~= "" then
    pcall(vim.cmd.colorscheme, colorscheme)
  end

  if #failed > 0 then
    table.sort(failed)
    notify(("could not apply: %s"):format(table.concat(failed, ", ")), vim.log.levels.WARN)
  end
end

--- All entries for the settings menu, in display order.
---@return { group: string, desc: string, entries: table[] }[]
function M.list()
  local groups = {}

  for _, group in ipairs(options.groups) do
    local entries = {}
    for _, opt in ipairs(group.options) do
      if options.exists(opt[1]) then
        entries[#entries + 1] = opt
      end
    end
    groups[#groups + 1] = { group = group.name, desc = group.desc, entries = entries, kind = "option" }
  end

  -- vim.g values: the defaults above plus anything saved by the user.
  local seen, globals = {}, {}
  for _, entry in ipairs(options.globals) do
    seen[entry[1]] = true
    if entry[1] == "colorscheme" or vim.g[entry[1]] ~= nil or store.data.globals[entry[1]] ~= nil then
      globals[#globals + 1] = entry
    end
  end
  local extra = vim.tbl_keys(store.data.globals)
  table.sort(extra)
  for _, name in ipairs(extra) do
    if not seen[name] then
      globals[#globals + 1] = { name, type(store.data.globals[name]) == "number" and "number" or "string", "" }
    end
  end
  groups[#groups + 1] = {
    group = "Global Variables",
    desc = "Custom vim.g values, e.g. plugin flags",
    entries = globals,
    kind = "global",
  }

  return groups
end

return M
