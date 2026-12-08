-- Per-plugin timing for the profile view.
--
-- Two measurements are combined:
--   * "source" - time spent sourcing every file that belongs to a plugin
--     (plugin/, after/plugin/, ftplugin/, ...). Collected via SourcePre/Post.
--   * "config" - time spent inside the plugin's config() function.
-- The explicit :packadd call is also measured ("load") as a fallback when
-- source hooks are disabled.
local uv = vim.uv
local M = {}

local is_win = vim.fn.has("win32") == 1

---@type table<string, table>
M.entries = {}
---@type { prefix: string, name: string }[]
local prefixes = {}
---@type { file: string, t: number }[]
local stack = {}

local t0 = nil
local installed = false

local function normalize(path)
  local p = vim.fs.normalize(path)
  if is_win then
    p = p:lower()
  end
  return p
end

---@param name string
---@return table
function M.entry(name)
  local e = M.entries[name]
  if not e then
    e = {
      name = name,
      source_ms = 0,
      load_ms = 0,
      config_ms = 0,
      source_count = 0,
      load_count = 0,
      config_count = 0,
      lazy = false,
      loaded = false,
    }
    M.entries[name] = e
  end
  return e
end

function M.start()
  if not t0 then
    t0 = uv.hrtime()
  end
end

--- Milliseconds since Archie's setup() ran, frozen at VimEnter.
---@return number
function M.startup_ms()
  if M.startup then
    return M.startup
  end
  if not t0 then
    return 0
  end
  return (uv.hrtime() - t0) / 1e6
end

--- Register plugins so sourced files can be attributed to them.
---@param specs { name: string, path: string, lazy?: boolean }[]
function M.register(specs)
  for _, spec in ipairs(specs) do
    local e = M.entry(spec.name)
    e.lazy = spec.lazy or false
    e.path = spec.path
    local prefix = normalize(spec.path) .. "/"
    local exists = false
    for _, p in ipairs(prefixes) do
      if p.name == spec.name then
        p.prefix = prefix
        exists = true
      end
    end
    if not exists then
      prefixes[#prefixes + 1] = { prefix = prefix, name = spec.name }
    end
  end
end

---@param path string
---@return string|nil
local function owner(path)
  for _, p in ipairs(prefixes) do
    if path:sub(1, #p.prefix) == p.prefix then
      return p.name
    end
  end
end

--- Add time to a plugin.
---@param name string
---@param kind "source"|"load"|"config"
---@param ms number
function M.add(name, kind, ms)
  local e = M.entry(name)
  e[kind .. "_ms"] = e[kind .. "_ms"] + ms
  e[kind .. "_count"] = e[kind .. "_count"] + 1
end

--- Run fn and attribute its duration to `name` as `kind`.
---@param name string
---@param kind "source"|"load"|"config"
---@param fn function
---@return boolean, any
function M.timed(name, kind, fn)
  local start = uv.hrtime()
  local ok, res = pcall(fn)
  M.add(name, kind, (uv.hrtime() - start) / 1e6)
  return ok, res
end

--- Install the SourcePre/SourcePost hooks (idempotent).
function M.install_hooks()
  if installed then
    return
  end
  installed = true

  local group = vim.api.nvim_create_augroup("ArchieProfile", { clear = true })

  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function()
      M.startup = (uv.hrtime() - (t0 or uv.hrtime())) / 1e6
    end,
  })

  vim.api.nvim_create_autocmd("SourcePre", {
    group = group,
    callback = function(ev)
      stack[#stack + 1] = { file = normalize(ev.file), t = uv.hrtime() }
    end,
  })

  vim.api.nvim_create_autocmd("SourcePost", {
    group = group,
    callback = function(ev)
      local file = normalize(ev.file)
      for i = #stack, 1, -1 do
        if stack[i].file == file then
          local start = stack[i].t
          table.remove(stack, i)
          local name = owner(file)
          if name then
            local ms = (uv.hrtime() - start) / 1e6
            local e = M.entry(name)
            e.source_ms = e.source_ms + ms
            e.source_count = e.source_count + 1
          end
          break
        end
      end
    end,
  })
end

--- All entries sorted by total time (descending).
---@return table[]
function M.all()
  local list = {}
  for _, e in pairs(M.entries) do
    -- "source" is the most complete measurement; fall back to packadd timing.
    e.total_ms = (e.source_ms > 0 and e.source_ms or e.load_ms) + e.config_ms
    list[#list + 1] = e
  end
  table.sort(list, function(a, b)
    if a.total_ms == b.total_ms then
      return a.name < b.name
    end
    return a.total_ms > b.total_ms
  end)
  return list
end

--- Sum of all per-plugin load + config time.
---@return number
function M.plugin_ms()
  local total = 0
  for _, e in pairs(M.entries) do
    total = total + (e.source_ms > 0 and e.source_ms or e.load_ms) + e.config_ms
  end
  return total
end

return M
