-- Archie: plugin updates (thin UI over vim.pack.update / vim.pack.del).
local ui = require("archie.ui")

local M = {}

local NAME_W, REV_W, VER_W = 30, 10, 14

---@return table[]
local function plugins()
  local ok, list = pcall(vim.pack.get, nil, { info = false })
  if not ok then
    return {}
  end
  table.sort(list, function(a, b)
    return a.spec.name < b.spec.name
  end)
  return list
end

local function update_all()
  require("archie").update()
end

---@param p table
local function update_one(p)
  require("archie").update({ p.spec.name })
end

---@param p table
local function delete_one(p)
  if p.active then
    vim.notify(
      ("Archie: '%s' is active. Remove it from lua/plugins/init.lua, restart, then delete it here."):format(
        p.spec.name
      ),
      vim.log.levels.WARN
    )
    return
  end
  vim.ui.select({ "No", ("Yes, delete %s"):format(p.spec.name) }, {
    prompt = "Remove the plugin from disk?",
  }, function(choice)
    if not choice or choice == "No" then
      return
    end
    pcall(require("archie").del, { p.spec.name })
    ui.refresh()
  end)
end

local function items()
  local list = plugins()
  local rows = {
    ui.row({
      { "Updates are applied by vim.pack.", "ArchieMuted" },
    }),
    ui.row({
      { "After 'u' a review tab opens: :w applies the updates, :q cancels.", "ArchieMuted" },
    }),
    ui.row({ { "", "" } }),
    ui.row({
      { ui.pad("Plugin", NAME_W), "ArchieMuted" },
      { ui.pad("Revision", REV_W), "ArchieMuted" },
      { ui.pad("Version", VER_W), "ArchieMuted" },
      { "State", "ArchieMuted" },
    }),
  }

  for _, p in ipairs(list) do
    local version = p.spec.version and tostring(p.spec.version) or "default branch"
    rows[#rows + 1] = ui.row({
      { ui.pad(ui.truncate(p.spec.name, NAME_W - 1), NAME_W), "ArchieName" },
      { ui.pad(ui.truncate((p.rev or ""):sub(1, 7), REV_W - 1), REV_W), "ArchieValue" },
      { ui.pad(ui.truncate(version, VER_W - 1), VER_W), "ArchieDesc" },
      { p.active and "active" or "not loaded", p.active and "ArchieOk" or "ArchieMuted" },
    }, function()
      update_one(p)
    end, p)
  end

  if #list == 0 then
    rows[#rows + 1] = ui.row({
      { "  No plugins managed by vim.pack yet. Add specs to lua/plugins/init.lua.", "ArchieWarn" },
    })
  end

  return rows
end

function M.open()
  ui.open({
    title = "Archie · Update",
    items = items,
    footer = "u update all · <CR> update selected · d delete · r refresh · q back",
    help = "· u update all · <CR> update selected · d delete · r refresh",
    keymaps = {
      u = update_all,
      r = function()
        ui.refresh()
      end,
      d = function()
        local item = ui.current()
        if item and item.data then
          delete_one(item.data)
        end
      end,
    },
  })
end

return M
