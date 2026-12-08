-- Manager Archie: Keymaps.
local ui = require("archie.ui")
local keymaps = require("archie.keymaps")

local M = {}

local LHS_W, RHS_W, DESC_W = 24, 38, 30
local filter = nil

---@param entry table
local function show_details(entry)
  local lines = {
    "Archie: mapping details",
    ("  mode     : %s (%s)"):format(keymaps.mode_label(entry.mode), entry.mode),
    ("  key      : %s"):format(keymaps.display_lhs(entry.lhs)),
    ("  action   : %s"):format(entry.callback and "[lua function]" or entry.rhs),
    ("  desc     : %s"):format(entry.desc ~= "" and entry.desc or "-"),
    ("  scope    : %s"):format(entry.buffer and "buffer-local" or "global"),
    ("  saved    : %s"):format(entry.override and "yes, by Manager Archie" or "no"),
  }
  vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end

---@param entry table
local function change_key(entry)
  vim.ui.input({ prompt = ("New key for %s: "):format(keymaps.display_lhs(entry.lhs)), default = keymaps.display_lhs(entry.lhs) }, function(input)
    if not input or input == "" then
      return
    end
    keymaps.set_lhs(entry, input)
    ui.refresh()
  end)
end

---@param entry table
local function change_command(entry)
  if entry.callback then
    vim.notify("Archie: this mapping runs a Lua function and cannot be edited", vim.log.levels.WARN)
    return
  end
  vim.ui.input({ prompt = ("New action for %s: "):format(keymaps.display_lhs(entry.lhs)), default = entry.rhs }, function(input)
    if not input or input == "" then
      return
    end
    keymaps.set_rhs(entry, input)
    ui.refresh()
  end)
end

---@param entry table
local function delete(entry)
  vim.ui.select({ "No", "Yes, delete it" }, {
    prompt = ("Delete mapping %s (%s)?"):format(keymaps.display_lhs(entry.lhs), keymaps.mode_label(entry.mode)),
  }, function(choice)
    if choice ~= "Yes, delete it" then
      return
    end
    keymaps.delete(entry)
    vim.notify(("Archie: deleted %s (Reset to default undoes this)"):format(keymaps.display_lhs(entry.lhs)), vim.log.levels.INFO)
    ui.refresh()
  end)
end

---@param entry table
local function reset(entry)
  keymaps.reset(entry)
  ui.refresh()
end

---@param entry table
local function menu(entry)
  local choices = { "Change key", "Change command", "Show details", "Reset to default", "Delete mapping" }
  if entry.callback then
    choices = { "Change key", "Show details", "Delete mapping" }
  end

  vim.ui.select(choices, {
    prompt = ("%s  %s"):format(keymaps.mode_label(entry.mode), keymaps.display_lhs(entry.lhs)),
  }, function(choice)
    if choice == "Change key" then
      change_key(entry)
    elseif choice == "Change command" then
      change_command(entry)
    elseif choice == "Show details" then
      show_details(entry)
    elseif choice == "Reset to default" then
      reset(entry)
    elseif choice == "Delete mapping" then
      delete(entry)
    end
  end)
end

local function add_mapping()
  local choices = {}
  for _, m in ipairs(keymaps.modes) do
    choices[#choices + 1] = ("%s (%s)"):format(m.label, m.mode)
  end

  vim.ui.select(choices, { prompt = "Mode for the new mapping:" }, function(choice)
    if not choice then
      return
    end
    local mode = choice:match("%((%w+)%)$") or "n"
    vim.ui.input({ prompt = ("New key (%s): "):format(mode) }, function(lhs)
      if not lhs or lhs == "" then
        return
      end
      vim.ui.input({ prompt = ("Action for %s: "):format(lhs) }, function(rhs)
        if not rhs or rhs == "" then
          return
        end
        if keymaps.add(mode, lhs, rhs, { silent = true }) then
          vim.notify(("Archie: saved %s = %s"):format(lhs, rhs), vim.log.levels.INFO)
        end
        ui.refresh()
      end)
    end)
  end)
end

local function prompt_filter()
  vim.ui.input({ prompt = "Filter keymaps: ", default = filter or "" }, function(input)
    filter = (input ~= nil and input ~= "") and input or nil
    ui.refresh()
  end)
end

local function items()
  local needle = filter and filter:lower() or nil
  local rows = {}

  local by_mode = {}
  for _, entry in ipairs(keymaps.list()) do
    local haystack = (keymaps.display_lhs(entry.lhs) .. " " .. entry.lhs .. " " .. entry.rhs .. " " .. entry.desc):lower()
    if not needle or haystack:find(needle, 1, true) then
      by_mode[entry.mode] = by_mode[entry.mode] or {}
      table.insert(by_mode[entry.mode], entry)
    end
  end

  for _, m in ipairs(keymaps.modes) do
    local group = by_mode[m.mode]
    if group and #group > 0 then
      rows[#rows + 1] = ui.row({
        { ("%s (%s)"):format(m.label, m.mode), "ArchieSection" },
        { ("  %d mappings"):format(#group), "ArchieMuted" },
      })

      for _, entry in ipairs(group) do
        local rhs = entry.callback and "[lua function]" or entry.rhs
        rows[#rows + 1] = ui.row({
          {
            (entry.override and "* " or "  ") .. ui.pad(ui.truncate(keymaps.display_lhs(entry.lhs), LHS_W - 2), LHS_W),
            entry.override and "ArchieModified" or "ArchieKey",
          },
          { ui.pad(ui.truncate(rhs, RHS_W - 1), RHS_W), "ArchieValue" },
          { ui.truncate(entry.desc ~= "" and entry.desc or (entry.buffer and "buffer-local" or ""), DESC_W), "ArchieDesc" },
        }, function()
          menu(entry)
        end, entry)
      end

      rows[#rows + 1] = ui.row({ { "", "" } })
    end
  end

  if #rows == 0 then
    rows[1] = ui.row({ { "  No mapping matches '" .. tostring(filter) .. "'", "ArchieWarn" } })
  end

  return rows
end

function M.open()
  ui.open({
    title = "Manager Archie · Keymaps",
    items = items,
    footer = filter and ("filter: " .. filter .. " · f clear") or "j/k move · <CR> edit · a add · f filter",
    help = "· <CR> edit · a add · f filter",
    keymaps = {
      a = add_mapping,
      f = prompt_filter,
    },
  })
end

return M
