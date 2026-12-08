-- Plugin specs on top of vim.pack: install, ordering, lazy triggers, config.
--
-- A spec is a vim.pack spec plus these optional fields:
--   lazy         boolean            load on demand (auto-true with a trigger)
--   event        string|string[]     load on the given autocmd event(s)
--   cmd          string|string[]     load when the given command is first used
--   keys         string|table|...    load when the given key is pressed
--   ft           string|string[]     load for the given file types
--   dependencies string|table[]      plugins that must be loaded first
--   opts         table               options passed to config
--   config       function|true|string  run after the plugin is loaded
--   init         function|string     run immediately, before loading
--   enabled      boolean            false skips the plugin entirely
local uv = vim.uv
local cfg = require("archie.config")
local prof = require("archie.profiler")

local M = {}

---@type table<string, table>
local plugins = {}
local trigger_maps = {}
local trigger_cmds = {}
--- Forward declaration (defined with the startup helpers below).
local defer_config

local function notify(msg, level)
  vim.notify("Archie: " .. msg, level or vim.log.levels.WARN)
end

---@return string
local function pack_dir()
  return vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt")
end

---@param src string
---@return string
local function basename(src)
  local s = src:gsub("[/\\]+$", ""):gsub("%.git$", "")
  return s:match("[^/\\]+$") or s
end

---@param x any
---@return any[]
local function as_list(x)
  if x == nil then
    return {}
  elseif type(x) == "table" then
    return x
  end
  return { x }
end

---@param dep any
---@return string|nil
local function dep_name(dep)
  if type(dep) == "string" then
    return basename(dep)
  end
  if type(dep) == "table" then
    if dep.name then
      return dep.name
    end
    local src = dep.src or dep[1]
    if type(src) == "string" then
      return basename(src)
    end
  end
end

---@param raw string|table
---@return table|nil
local function normalize(raw)
  if type(raw) == "string" then
    raw = { src = raw }
  end
  if type(raw) ~= "table" then
    return nil
  end

  local spec = vim.deepcopy(raw)
  spec.src = spec.src or spec.url or spec[1]
  if type(spec.src) ~= "string" then
    return nil
  end
  spec.name = spec.name or basename(spec.src)
  if spec.enabled == false then
    return nil
  end

  spec.dependencies = spec.dependencies or spec.deps or {}
  local lazy = spec.lazy
  if lazy == nil then
    lazy = spec.event ~= nil or spec.cmd ~= nil or spec.keys ~= nil or spec.ft ~= nil
  end
  spec.lazy = lazy and true or false
  return spec
end

--- Sort specs so that dependencies come first.
---@param list table[]
---@return table[]
local function order_specs(list)
  local by_name, result, state = {}, {}, {}

  for _, spec in ipairs(list) do
    by_name[spec.name] = spec
  end

  local function visit(spec)
    if state[spec.name] then
      return
    end
    state[spec.name] = true
    for _, dep in ipairs(as_list(spec.dependencies)) do
      local name = dep_name(dep)
      local found = name and by_name[name]
      if found then
        visit(found)
      end
    end
    result[#result + 1] = spec
  end

  for _, spec in ipairs(list) do
    visit(spec)
  end
  return result
end

--- Run a plugin's `init` hook.
---@param spec table
local function run_init(spec)
  local init = spec.init
  if init == nil or init == false then
    return
  end
  local ok, err = pcall(function()
    if type(init) == "function" then
      init(spec, spec.opts)
    elseif type(init) == "string" then
      vim.cmd(init)
    end
  end)
  if not ok then
    notify(("init() failed for '%s': %s"):format(spec.name, tostring(err)), vim.log.levels.ERROR)
  end
end

--- Run a plugin's `config` hook.
---@param spec table
local function run_config(spec)
  local config = spec.config
  if config == nil or config == false then
    return
  end

  local ok, err = pcall(function()
    if type(config) == "function" then
      config(spec, spec.opts)
    elseif type(config) == "string" then
      vim.cmd(config)
    elseif config == true then
      local module = require(spec.name)
      if type(module) == "table" and type(module.setup) == "function" then
        module.setup(spec.opts or {})
      end
    end
  end)
  if not ok then
    notify(("config() failed for '%s': %s"):format(spec.name, tostring(err)), vim.log.levels.ERROR)
  end
end

--- Source the after/plugin scripts of a plugin loaded after startup.
---@param p table
local function source_after(p)
  if vim.v.vim_did_enter ~= 1 then
    return
  end
  for _, ext in ipairs({ "vim", "lua" }) do
    local files = vim.fn.glob(p.path .. "/after/plugin/**/*." .. ext, false, true)
    for _, file in ipairs(files) do
      pcall(vim.cmd.source, file)
    end
  end
end

--- Mark a plugin as loaded and run its config.
---@param p table
local function finish(p)
  local name = p.spec.name
  p.loaded = true
  p.loading = false
  p.pending = false
  prof.entry(name).loaded = true

  prof.timed(name, "config", function()
    run_config(p.spec)
  end)

  -- Plugin code may add keymaps/settings; saved user choices win again.
  pcall(require("archie.keymaps").apply)
  pcall(require("archie.settings").apply)

  vim.api.nvim_exec_autocmds("User", { pattern = "ArchieLoaded", data = { name = name } })
end

--- Make an eager plugin reachable during startup without sourcing it now:
--- the normal startup pass sources `plugin/` and `after/plugin/` exactly once.
--- Its config runs at VimEnter, when the plugin is ready.
---@param p table
---@return boolean
local function activate_startup(p)
  local name = p.spec.name
  if p.loaded or p.loading or p.pending then
    return true
  end
  local ok, err = pcall(vim.cmd.packadd, { name, bang = true })
  if not ok then
    notify(("failed to load '%s': %s"):format(name, tostring(err)), vim.log.levels.ERROR)
    return false
  end
  p.pending = true
  return true
end

--- Trim trigger placeholders once the real plugin files are about to load.
---@param name string
local function clear_cmds(name)
  local cmds = trigger_cmds[name]
  if not cmds then
    return
  end
  for cmd in pairs(cmds) do
    pcall(vim.api.nvim_del_user_command, cmd)
  end
  trigger_cmds[name] = nil
end

--- Load a plugin by name (idempotent).
---@param name string
---@return boolean
function M.load(name)
  local p = plugins[name]
  if not p then
    notify(("unknown plugin '%s'"):format(tostring(name)))
    return false
  end
  if p.loaded then
    return true
  end
  if p.loading then
    return false
  end

  for _, dep in ipairs(as_list(p.spec.dependencies)) do
    local dname = dep_name(dep)
    if dname and plugins[dname] then
      M.load(dname)
    end
  end

  if p.pending then
    if vim.v.vim_did_enter == 1 then
      -- Files were sourced by the startup pass; only config is left.
      finish(p)
    end
    return true
  end

  if vim.v.vim_did_enter ~= 1 then
    -- Still initializing: let Neovim's startup pass source the plugin files
    -- exactly once (`:packadd!` only adds them to 'runtimepath').
    if activate_startup(p) then
      defer_config(p)
    end
    return p.pending == true
  end

  p.loading = true
  clear_cmds(name)

  local start = uv.hrtime()
  local ok, err = pcall(function()
    vim.cmd.packadd({ name, bang = false })
  end)
  if not ok then
    p.loading = false
    notify(("failed to load '%s': %s"):format(name, tostring(err)), vim.log.levels.ERROR)
    return false
  end

  if not cfg.values.profile.sources then
    prof.add(name, "load", (uv.hrtime() - start) / 1e6)
  end

  source_after(p)
  finish(p)
  return true
end

-- Lazy triggers ---------------------------------------------------------------

---@param spec table
---@return boolean
local function is_loaded(spec)
  local p = plugins[spec.name]
  return p ~= nil and p.loaded
end

---@param spec table
local function bind_event(spec, ev)
  if is_loaded(spec) then
    return
  end
  local event, pattern = ev, nil
  if type(ev) == "table" then
    event, pattern = ev[1] or ev.event, ev.pattern
  end
  if type(event) ~= "string" then
    return
  end
  local inline_pattern
  event, inline_pattern = event:match("^(%S+)%s+(.+)$")
  pattern = pattern or inline_pattern

  local ok = pcall(vim.api.nvim_create_autocmd, event, {
    once = true,
    pattern = pattern,
    desc = "Archie: load " .. spec.name,
    callback = function()
      M.load(spec.name)
    end,
  })
  if not ok then
    notify(("unknown event '%s' for '%s'"):format(event, spec.name))
  elseif vim.v.vim_did_enter == 1 and (event == "VimEnter" or event == "UIEnter") then
    M.load(spec.name)
  end
end

---@param spec table
local function bind_cmd(spec, cmd)
  if is_loaded(spec) then
    return
  end
  cmd = cmd:gsub("^:", "")
  trigger_cmds[spec.name] = trigger_cmds[spec.name] or {}
  trigger_cmds[spec.name][cmd] = true
  local ok = pcall(vim.api.nvim_create_user_command, cmd, function(args)
    trigger_cmds[spec.name] = nil
    pcall(vim.api.nvim_del_user_command, cmd)
    M.load(spec.name)
    local call = cmd .. (args.bang and "!" or "") .. (args.args ~= "" and (" " .. args.args) or "")
    vim.schedule(function()
      pcall(vim.cmd, call)
    end)
  end, { nargs = "*", bang = true, desc = "Archie: load " .. spec.name })
  if not ok then
    trigger_cmds[spec.name][cmd] = nil
    notify(("could not create placeholder command '%s'"):format(cmd))
  end
end

---@param spec table
local function bind_key(spec, key)
  if is_loaded(spec) then
    return
  end
  local lhs, mode, desc = key, "n", nil
  if type(key) == "table" then
    lhs, mode, desc = key[1] or key.lhs, key.mode or "n", key.desc
  end
  if type(lhs) ~= "string" then
    return
  end
  mode = mode or "n"

  local id = mode .. "\0" .. lhs
  if trigger_maps[id] then
    return
  end
  trigger_maps[id] = true

  local ok = pcall(vim.keymap.set, mode, lhs, function()
    trigger_maps[id] = nil
    pcall(vim.keymap.del, mode, lhs)
    M.load(spec.name)
    -- Replay the key so the plugin's own mapping (or the user's) runs.
    vim.api.nvim_feedkeys(vim.keycode(lhs), "m", false)
  end, { desc = desc or ("Load " .. spec.name), silent = true, nowait = true })
  if not ok then
    trigger_maps[id] = nil
    notify(("could not create lazy keymap '%s'"):format(lhs))
  end
end

---@param spec table
local function bind_ft(spec, ft)
  if is_loaded(spec) then
    return
  end
  local ok = pcall(vim.api.nvim_create_autocmd, "FileType", {
    pattern = ft,
    once = true,
    desc = "Archie: load " .. spec.name,
    callback = function()
      M.load(spec.name)
    end,
  })
  if not ok then
    notify(("invalid filetype '%s' for '%s'"):format(tostring(ft), spec.name))
  elseif vim.v.vim_did_enter == 1 and vim.bo.filetype == ft then
    -- The trigger was bound after the file's FileType event already fired.
    M.load(spec.name)
  end
end

--- Triggers that do not depend on `<leader>` and must exist before the
--- startup pass reads files or another config fires an event.
---@param spec table
local function bind_passive(spec)
  for _, ev in ipairs(as_list(spec.event)) do
    bind_event(spec, ev)
  end
  for _, c in ipairs(as_list(spec.cmd)) do
    if type(c) == "string" then
      bind_cmd(spec, c)
    end
  end
  for _, ft in ipairs(as_list(spec.ft)) do
    if type(ft) == "string" then
      bind_ft(spec, ft)
    end
  end
end

---@param spec table
local function bind_keys(spec)
  for _, k in ipairs(as_list(spec.keys)) do
    bind_key(spec, k)
  end
end

---@param spec table
local function bind_triggers(spec)
  bind_passive(spec)
  bind_keys(spec)
end

-- Key placeholders of plugins added during startup are bound at VimEnter, i.e.
-- after Manager Archie applied saved settings (so `<leader>` is the final one).
local pending = {}
local pending_hooked = false

---@param spec table
local function schedule_keys(spec)
  pending[#pending + 1] = spec
  if pending_hooked then
    return
  end
  pending_hooked = true
  vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    callback = function()
      for _, item in ipairs(pending) do
        bind_keys(item)
      end
      pending = {}
    end,
  })
end

-- Adding ---------------------------------------------------------------------

--- Make `ft` triggers work: filetype detection lives in the plugin directory,
--- which is not on 'runtimepath' until the plugin loads.
---@param p table
local function source_ftdetect(p)
  if p.loaded then
    return
  end
  for _, ext in ipairs({ "vim", "lua" }) do
    local files = vim.fn.glob(p.path .. "/ftdetect/**/*." .. ext, false, true)
    for _, file in ipairs(files) do
      pcall(vim.cmd.source, file)
    end
  end
end

--- Eager plugins added during startup: their config waits for VimEnter.
local deferred = {}
local deferred_hooked = false

---@param p table
function defer_config(p)
  deferred[#deferred + 1] = p
  if deferred_hooked then
    return
  end
  deferred_hooked = true

  local function run()
    local list = deferred
    deferred = {}
    for _, item in ipairs(list) do
      if item.pending then
        finish(item)
      end
    end
  end

  if vim.v.vim_did_enter == 1 then
    run()
  else
    vim.api.nvim_create_autocmd("VimEnter", {
      once = true,
      desc = "Archie: configure eager plugins",
      callback = run,
    })
  end
end

--- Add plugin specs. Installs what is missing, then loads/configures.
---@param specs (string|table)[]
---@return table[] normalized specs
function M.add(specs)
  local list, seen = {}, {}

  local function collect(raw)
    local spec = normalize(raw)
    if not spec or seen[spec.name] then
      return
    end
    -- Adding the same plugin twice in one session would make vim.pack skip it
    -- (it is already active), leaving the entry unloaded. Keep the first one.
    if plugins[spec.name] then
      return
    end
    seen[spec.name] = true
    list[#list + 1] = spec
    -- Inline dependency specs (e.g. dependencies = { { src = "..." } })
    for _, dep in ipairs(as_list(spec.dependencies)) do
      if type(dep) == "table" then
        collect(dep)
      end
    end
  end

  for _, raw in ipairs(specs or {}) do
    collect(raw)
  end
  if #list == 0 then
    return {}
  end

  list = order_specs(list)

  local dir = pack_dir()
  local prof_specs = {}
  for _, spec in ipairs(list) do
    local p = {
      spec = spec,
      path = vim.fs.joinpath(dir, spec.name),
      loaded = false,
      loading = false,
      pending = false,
    }
    plugins[spec.name] = p
    prof_specs[#prof_specs + 1] = { name = spec.name, path = p.path, lazy = spec.lazy }
    run_init(spec)
  end
  prof.register(prof_specs)

  for _, spec in ipairs(list) do
    if spec.lazy then
      if vim.v.vim_did_enter == 1 then
        bind_triggers(spec)
      else
        -- Events, commands and filetypes must exist before files are read;
        -- only `<leader>` keymaps wait for VimEnter.
        bind_passive(spec)
        schedule_keys(spec)
      end
    end
  end

  local pack_specs = {}
  for _, spec in ipairs(list) do
    pack_specs[#pack_specs + 1] = { src = spec.src, name = spec.name, version = spec.version }
  end

  local ok, err = pcall(vim.pack.add, pack_specs, {
    confirm = cfg.values.confirm,
    load = function(plug)
      local p = plugins[plug.spec.name]
      if not p then
        return
      end
      if p.spec.lazy then
        -- Keep the plugin out of 'runtimepath' so nothing loads early.
        -- Only filetype detection is set up ahead of time.
        if p.spec.ft then
          source_ftdetect(p)
        end
      elseif vim.v.vim_did_enter == 1 then
        M.load(p.spec.name)
      elseif activate_startup(p) then
        defer_config(p)
      end
    end,
  })
  if not ok then
    notify(("could not add plugins: %s"):format(tostring(err)), vim.log.levels.ERROR)
  end

  return list
end

--- Plugin entry by name.
---@param name string
---@return table|nil
function M.get(name)
  return plugins[name]
end

--- All plugin entries, in spec order.
---@return table[]
function M.all()
  local list = {}
  for _, p in pairs(plugins) do
    list[#list + 1] = p
  end
  table.sort(list, function(a, b)
    return a.spec.name < b.spec.name
  end)
  return list
end

--- Names of all plugins loaded in this session.
---@return string[]
function M.loaded_names()
  local names = {}
  for name, p in pairs(plugins) do
    if p.loaded then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

return M
