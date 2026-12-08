-- Archie: a fast, small plugin manager built on Neovim's vim.pack.
--
--   require("archie").setup({ ... })
--   require("archie").add({ { src = "https://github.com/user/plugin" } })
--
--   :Archie            home menu (profile, update, Manager Archie)
--   :ManagerArchie      Settings and Keymaps
local M = {}

local cfg = require("archie.config")
local store = require("archie.store")
local prof = require("archie.profiler")
local loader = require("archie.loader")

local did_setup = false

local function notify(msg, level)
  vim.notify("Archie: " .. msg, level or vim.log.levels.INFO)
end

-- Default keymaps -------------------------------------------------------------

local function set_default_keymaps()
  local km = cfg.values.keymaps
  if not km or km.defaults == false then
    return
  end

  local prefix = km.prefix or "<leader>a"
  local map = vim.keymap.set
  map("n", prefix, M.open, { desc = "Archie: plugin manager", silent = true })
  map("n", prefix .. "p", function()
    require("archie.ui.profile").open()
  end, { desc = "Archie: profile", silent = true })
  map("n", prefix .. "u", function()
    require("archie.ui.update").open()
  end, { desc = "Archie: update", silent = true })
  map("n", prefix .. "s", function()
    require("archie.ui.settings").open()
  end, { desc = "Archie: settings", silent = true })
  map("n", prefix .. "k", function()
    require("archie.ui.keymaps").open()
  end, { desc = "Archie: keymaps", silent = true })
end

--- Apply everything Manager Archie saved (idempotent, cheap).
function M.apply()
  require("archie.settings").apply()
  require("archie.keymaps").apply()
end

-- Setup -----------------------------------------------------------------------

---@param opts? table
---@return table config
function M.setup(opts)
  cfg.setup(opts)

  prof.start()
  store.load()
  prof.install_hooks()

  if cfg.values.apply_saved then
    require("archie.settings").apply()
  end

  local group = vim.api.nvim_create_augroup("Archie", { clear = true })

  local function late_apply()
    if cfg.values.apply_saved then
      require("archie.settings").apply()
    end
    set_default_keymaps()
    if cfg.values.apply_saved then
      require("archie.keymaps").apply()
    end
  end

  if vim.v.vim_did_enter == 1 then
    late_apply()
  else
    -- Everything user-side has run by now: let saved values and mappings win.
    vim.api.nvim_create_autocmd("VimEnter", {
      group = group,
      once = true,
      callback = late_apply,
    })
  end

  did_setup = true
  return cfg.values
end

-- Plugins ---------------------------------------------------------------------

--- Add plugin specs. Installs missing plugins, then loads/configures them.
---@param specs (string|table)[]
---@return table[]
function M.add(specs)
  if not did_setup then
    M.setup()
  end
  return loader.add(specs)
end

--- Load a plugin by name, even when it is lazy.
---@param name string
---@return boolean
function M.load(name)
  return loader.load(name)
end

--- Plugin entry (spec, path, loaded, lazy) or nil.
---@param name string
---@return table|nil
function M.get(name)
  return loader.get(name)
end

--- Update plugins. Without `force` vim.pack opens a review tab.
---@param names? string[]
---@param opts? table
function M.update(names, opts)
  opts = vim.tbl_extend("force", { force = false }, opts or {})
  local ok, err = pcall(vim.pack.update, names, opts)
  if not ok then
    notify(("update failed: %s"):format(tostring(err)), vim.log.levels.ERROR)
    return
  end
  if not opts.force then
    notify("review the new tab: :w applies the updates, :q cancels", vim.log.levels.INFO)
  else
    notify("plugins updated: restart Neovim to load the new files", vim.log.levels.INFO)
  end
end

--- Remove plugins from disk.
---@param names string[]
---@param opts? table
function M.del(names, opts)
  local ok, err = pcall(vim.pack.del, names, opts)
  if not ok then
    notify(("delete failed: %s"):format(tostring(err)), vim.log.levels.ERROR)
  end
end

-- Menus -----------------------------------------------------------------------

--- Open the Archie home menu.
function M.open()
  require("archie.ui.manager").open()
end

--- Open "Manager Archie" (Settings / Keymaps).
function M.manager()
  require("archie.ui.manager").open_manager()
end

--- Open the profile view.
function M.profile()
  require("archie.ui.profile").open()
end

--- Open the update view.
function M.updates()
  require("archie.ui.update").open()
end

--- Open the settings menu.
function M.settings()
  require("archie.ui.settings").open()
end

--- Open the keymaps menu.
function M.keymaps()
  require("archie.ui.keymaps").open()
end

-- Commands --------------------------------------------------------------------

local subcommands = { "profile", "update", "settings", "keymaps", "manager" }

local function complete(arglead)
  local out = {}
  for _, name in ipairs(subcommands) do
    if vim.startswith(name, arglead) then
      out[#out + 1] = name
    end
  end
  return out
end

local function dispatch(sub)
  if sub == "profile" or sub == "p" then
    M.profile()
  elseif sub == "update" or sub == "u" then
    M.updates()
  elseif sub == "settings" or sub == "s" then
    M.settings()
  elseif sub == "keymaps" or sub == "k" then
    M.keymaps()
  elseif sub == "manager" or sub == "m" then
    M.manager()
  else
    M.open()
  end
end

local function define_commands()
  vim.api.nvim_create_user_command("Archie", function(args)
    dispatch(args.args ~= "" and args.args or nil)
  end, {
    nargs = "?",
    desc = "Archie: plugin manager",
    complete = function(arglead)
      return complete(arglead)
    end,
    force = true,
  })

  vim.api.nvim_create_user_command("ManagerArchie", function(args)
    if args.args == "keymaps" or args.args == "k" then
      M.keymaps()
    elseif args.args == "settings" or args.args == "s" then
      M.settings()
    else
      M.manager()
    end
  end, {
    nargs = "?",
    desc = "Manager Archie: settings and keymaps",
    complete = function(arglead)
      local out = {}
      for _, name in ipairs({ "settings", "keymaps" }) do
        if vim.startswith(name, arglead) then
          out[#out + 1] = name
        end
      end
      return out
    end,
    force = true,
  })
end

define_commands()

return M
