-- Manager Archie: Settings.
local ui = require("archie.ui")
local settings = require("archie.settings")
local options = require("archie.options")

local M = {}

local NAME_W, VALUE_W, DESC_W = 30, 13, 54
local filter = nil

---@param input string
---@return any
local function parse_global(input)
  if input == "true" then
    return true
  elseif input == "false" then
    return false
  end
  local n = tonumber(input)
  if n then
    return n
  end
  return input
end

---@param entry table { name, kind, opt }
local function edit(entry)
  local name, kind, opt = entry.name, entry.kind, entry.opt
  local label = options.readable(name)
  local current = settings.get(name, kind)
  if current == nil then
    local saved = settings.saved(name, kind)
    current = saved
  end

  if kind == "option" and opt[2] == "boolean" then
    settings.set(name, not (current == true), kind)
    ui.refresh()
    return
  end

  if opt[4] then
    vim.ui.select(opt[4], {
      prompt = label .. " =",
      format_item = function(value)
        return value == "" and "(empty)" or tostring(value)
      end,
    }, function(choice)
      if choice ~= nil then
        settings.set(name, choice, kind)
        ui.refresh()
      end
    end)
    return
  end

  local default = ""
  if type(current) == "table" then
    default = table.concat(current, ",")
  elseif current ~= nil then
    default = tostring(current)
  end

  vim.ui.input({ prompt = label .. " = ", default = default }, function(input)
    if input == nil then
      return
    end
    local value, err
    if kind == "global" then
      value = parse_global(input)
    else
      value, err = settings.parse(opt, input)
    end
    if value == nil then
      vim.notify("Archie: " .. (err or "invalid value"), vim.log.levels.WARN)
      return
    end
    settings.set(name, value, kind)
    ui.refresh()
  end)
end

---@param entry table
local function reset(entry)
  local current = ui.current()
  if not current or not current.data then
    return
  end
  local data = current.data
  if data.kind == nil then
    return
  end
  settings.reset(data.name, data.kind)
  ui.refresh()
end

local function add_global()
  vim.ui.input({ prompt = "vim.g name: " }, function(name)
    if not name or name == "" then
      return
    end
    vim.ui.input({ prompt = ("vim.g.%s = "):format(name) }, function(input)
      if input == nil then
        return
      end
      settings.set(name, parse_global(input), "global")
      ui.refresh()
    end)
  end)
end

local function prompt_filter()
  vim.ui.input({ prompt = "Filter settings: ", default = filter or "" }, function(input)
    filter = (input ~= nil and input ~= "") and input or nil
    ui.refresh()
  end)
end

local function items()
  local needle = filter and filter:lower() or nil
  local rows = {}

  for _, group in ipairs(settings.list()) do
    local group_rows = {}
    for _, opt in ipairs(group.entries) do
      local name, kind = opt[1], group.kind
      local readable = options.readable(name)
      local haystack = (readable .. " " .. name .. " " .. (opt[3] or "")):lower()
      if not needle or haystack:find(needle, 1, true) then
        local saved, changed = settings.saved(name, kind)
        local current = settings.get(name, kind)
        if current == nil then
          current = saved
        end

        local value = settings.display(current, opt[2])
        local data = { name = name, kind = kind, opt = opt }

        group_rows[#group_rows + 1] = ui.row({
          {
            (changed and "* " or "  ") .. ui.pad(ui.truncate(readable, NAME_W - 2), NAME_W),
            changed and "ArchieModified" or "ArchieName",
          },
          { " " .. ui.pad(ui.truncate(value, VALUE_W - 1), VALUE_W), changed and "ArchieOk" or "ArchieValue" },
          { ui.truncate(opt[3] or "", DESC_W), "ArchieDesc" },
        }, function()
          edit(data)
        end, data)
      end
    end

    if #group_rows > 0 then
      rows[#rows + 1] = ui.row({
        { group.group, "ArchieSection" },
        { "  " .. group.desc, "ArchieMuted" },
      })
      vim.list_extend(rows, group_rows)
      rows[#rows + 1] = ui.row({ { "", "" } })
    end
  end

  if #rows == 0 then
    rows[1] = ui.row({ { "  No setting matches '" .. tostring(filter) .. "'", "ArchieWarn" } })
  end

  return rows
end

function M.open()
  ui.open({
    title = "Manager Archie · Settings",
    items = items,
    footer = filter and ("filter: " .. filter .. " · f clear") or "j/k move · <CR> change · r reset · a add vim.g · f filter",
    help = "· <CR> change · r reset · a add global · f filter",
    keymaps = {
      r = reset,
      a = add_global,
      f = prompt_filter,
    },
  })
end

return M
