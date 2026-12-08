-- Persistent state for Manager Archie (settings + keymaps).
-- Stored as JSON so it is easy to read, diff and version-control.
local uv = vim.uv
local M = {}

local EMPTY = {
  version = 1,
  -- Global options (vim.o) changed in the UI: name -> value
  settings = {},
  -- Global variables (vim.g) changed in the UI: name -> value
  globals = {},
  keymaps = {
    -- Keymaps saved by the UI: { mode, lhs, rhs, opts, original? }
    overrides = {},
    -- Keymaps deleted by the UI: { mode, lhs }
    removed = {},
  },
}

M.data = vim.deepcopy(EMPTY)

--- Path of the state file.
---@return string
function M.path()
  local cfg = require("archie.config").values
  return cfg.store or vim.fs.joinpath(vim.fn.stdpath("state"), "archie", "state.json")
end

---@param x any
---@return table
local function as_table(x)
  return type(x) == "table" and x or {}
end

--- Make sure a freshly decoded JSON blob has every expected field.
---@param data table
---@return table
local function repair(data)
  data.version = 1
  data.settings = as_table(data.settings)
  data.globals = as_table(data.globals)
  data.keymaps = as_table(data.keymaps)
  data.keymaps.overrides = as_table(data.keymaps.overrides)
  data.keymaps.removed = as_table(data.keymaps.removed)
  return data
end

--- Read the state file from disk.
---@return table
function M.load()
  M.data = vim.deepcopy(EMPTY)

  local ok, lines = pcall(vim.fn.readfile, M.path())
  if not ok or type(lines) ~= "table" or #lines == 0 then
    return M.data
  end

  local ok_decode, decoded = pcall(vim.json.decode, table.concat(lines, "\n"))
  if ok_decode and type(decoded) == "table" then
    M.data = repair(decoded)
  else
    vim.notify("Archie: could not parse " .. M.path(), vim.log.levels.WARN)
  end

  return M.data
end

--- Write the state file to disk (atomically when possible).
---@return boolean
function M.save()
  local path = M.path()
  local dir = vim.fs.dirname(path)
  if dir and dir ~= "" then
    pcall(vim.fn.mkdir, dir, "p")
  end

  local ok, json = pcall(vim.json.encode, M.data)
  if not ok then
    vim.notify("Archie: could not encode state: " .. tostring(json), vim.log.levels.ERROR)
    return false
  end

  local lines = vim.split(json .. "\n", "\n")
  local tmp = path .. ".tmp"
  if not pcall(vim.fn.writefile, lines, tmp) then
    return pcall(vim.fn.writefile, lines, path)
  end

  if not uv.fs_rename(tmp, path) then
    pcall(vim.fn.delete, tmp)
    return pcall(vim.fn.writefile, lines, path)
  end

  return true
end

--- Reset everything Archie remembers.
function M.reset()
  M.data = vim.deepcopy(EMPTY)
  M.save()
end

M.EMPTY = EMPTY

return M
