-- Archie: per-plugin profile.
local ui = require("archie.ui")

local M = {}

local sort_by = "time"
local NAME_W, MS_W, BAR_W = 28, 10, 18

---@param entry table
local function details(entry)
  local lines = {
    ("Archie: %s"):format(entry.name),
    ("  status  : %s"):format(not entry.loaded and "lazy (not loaded)" or "loaded"),
    ("  path    : %s"):format(entry.path or "?"),
    ("  sources : %d files · %.2f ms"):format(entry.source_count, entry.source_ms),
    ("  packadd : %.2f ms"):format(entry.load_ms),
    ("  config  : %d calls · %.2f ms"):format(entry.config_count, entry.config_ms),
    ("  total   : %.2f ms"):format(entry.total_ms or 0),
  }
  vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end

---@param value number
---@return string
local function ms(value)
  if value >= 100 then
    return ("%.0f ms"):format(value)
  elseif value >= 10 then
    return ("%.1f ms"):format(value)
  end
  return ("%.2f ms"):format(value)
end

local function items()
  local prof = require("archie.profiler")
  local list = prof.all()

  if sort_by == "name" then
    table.sort(list, function(a, b)
      return a.name < b.name
    end)
  end

  local loaded, lazy = 0, 0
  for _, e in ipairs(list) do
    if e.loaded then
      loaded = loaded + 1
    end
    if e.lazy then
      lazy = lazy + 1
    end
  end

  local rows = {
    ui.row({
      { ("startup %s"):format(ms(prof.startup_ms())), "ArchieOk" },
      { ("   plugins %s"):format(ms(prof.plugin_ms())), "ArchieValue" },
      { ("   %d plugins · %d loaded · %d lazy"):format(#list, loaded, lazy), "ArchieMuted" },
    }),
    ui.row({
      {
        "Sorted by " .. (sort_by == "name" and "name" or "time") .. " · timings are measured, not guessed",
        "ArchieMuted",
      },
    }),
  }

  if not require("archie.config").values.profile.sources then
    rows[#rows + 1] = ui.row({
      { "Source timings are off (profile.sources = false): eager plugins show packadd time only.", "ArchieWarn" },
    })
  end

  rows[#rows + 1] = ui.row({ { "", "" } })
  rows[#rows + 1] = ui.row({
    { ui.pad("Plugin", NAME_W), "ArchieMuted" },
    { ui.pad("Load", MS_W), "ArchieMuted" },
    { ui.pad("Config", MS_W), "ArchieMuted" },
    { ui.pad("Total", MS_W), "ArchieMuted" },
    { "Cost", "ArchieMuted" },
  })

  local max = 0.001
  for _, e in ipairs(list) do
    max = math.max(max, e.total_ms or 0)
  end

  for _, e in ipairs(list) do
    local total = e.total_ms or 0
    local loaded_now = e.loaded or e.source_count > 0
    rows[#rows + 1] = ui.row({
      { ui.pad(ui.truncate(e.name, NAME_W - 1), NAME_W), loaded_now and "ArchieName" or "ArchieMuted" },
      { ui.pad(loaded_now and ms(e.source_ms > 0 and e.source_ms or e.load_ms) or "—", MS_W), "ArchieValue" },
      { ui.pad(loaded_now and ms(e.config_ms) or "—", MS_W), "ArchieValue" },
      {
        ui.pad(loaded_now and ms(total) or "—", MS_W),
        total > 20 and "ArchieWarn" or "ArchieOk",
      },
      { ui.bar(total, max, BAR_W), "ArchieBar" },
    }, function()
      details(e)
    end, e)
  end

  if #list == 0 then
    rows[#rows + 1] = ui.row({ { "  No plugins added yet.", "ArchieWarn" } })
  end

  return rows
end

function M.open()
  ui.open({
    title = "Archie · Profile",
    items = items,
    footer = "j/k move · <CR> details · s sort · R restart · q back",
    help = "· <CR> details · s sort · R restart",
    keymaps = {
      s = function()
        sort_by = sort_by == "time" and "name" or "time"
        ui.refresh()
      end,
      R = function()
        ui.close()
        vim.cmd("restart")
      end,
    },
  })
end

return M
