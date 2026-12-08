-- "Archie" home menu and "Manager Archie" menu (Settings / Keymaps).
local ui = require("archie.ui")

local M = {}

local function section(title, desc)
  return ui.row({
    { title, "ArchieSection" },
    { "  " .. desc, "ArchieMuted" },
  })
end

local function entry(name, desc, action, hint)
  local segs = {
    { "  " .. ui.pad(name, 20), "ArchieName" },
    { desc, "ArchieDesc" },
  }
  if hint then
    segs[#segs + 1] = { "  " .. hint, "ArchieMuted" }
  end
  return ui.row(segs, action)
end

local function home_items()
  local loader = require("archie.loader")
  local prof = require("archie.profiler")
  local all = loader.all()
  local loaded = #loader.loaded_names()
  local lazy = 0
  for _, p in ipairs(all) do
    if p.spec.lazy then
      lazy = lazy + 1
    end
  end

  local rows = {
    ui.row({
      { ("%d plugins · %d loaded · %d lazy · %.1f ms"):format(#all, loaded, lazy, prof.plugin_ms()), "ArchieMuted" },
    }),
    ui.row({ { "", "" } }),
    section("Plugin Manager", "install, profile and update"),
    entry("Profile", "Startup cost of every plugin", function()
      require("archie.ui.profile").open()
    end),
    entry("Update", "Download and apply the latest versions", function()
      require("archie.ui.update").open()
    end),
    ui.row({ { "", "" } }),
    section("Manager Archie", "settings and keymaps"),
    entry("Settings", "Options (vim.o) and variables (vim.g)", function()
      require("archie.ui.manager").open_settings()
    end),
    entry("Keymaps", "Every mapping, editable and saved", function()
      require("archie.ui.manager").open_keymaps()
    end),
  }

  if #all == 0 then
    rows[#rows + 1] = ui.row({ { "", "" } })
    rows[#rows + 1] = ui.row({
      { "  No plugins yet: add specs to lua/plugins/init.lua", "ArchieWarn" },
    })
  end

  return rows
end

function M.open()
  ui.open({
    title = "Archie",
    items = home_items,
    footer = "j/k move · <CR> open · q close",
    help = "· <CR> open",
  })
end

-- Manager Archie ---------------------------------------------------------------

local function manager_items()
  local store = require("archie.store")
  local keymaps = require("archie.keymaps")

  local saved = 0
  for _ in pairs(store.data.settings) do
    saved = saved + 1
  end
  local maps = #keymaps.list()

  return {
    ui.row({
      { "Everything here is saved and applied on the next start.", "ArchieMuted" },
    }),
    ui.row({ { "", "" } }),
    entry("Settings", "Options and vim.g variables", function()
      M.open_settings()
    end, ("%d changed"):format(saved)),
    entry("Keymaps", "Change, delete or add mappings", function()
      M.open_keymaps()
    end, ("%d mappings"):format(maps)),
  }
end

function M.open_manager()
  ui.open({
    title = "Manager Archie",
    items = manager_items,
    footer = "j/k move · <CR> open · q back",
  })
end

function M.open_settings()
  require("archie.ui.settings").open()
end

function M.open_keymaps()
  require("archie.ui.keymaps").open()
end

return M
