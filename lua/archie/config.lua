-- Archie configuration.
-- Everything here can be overridden with :lua require("archie").setup({ ... })
local M = {}

---@class ArchieConfig
M.defaults = {
  -- Ask before installing newly added plugins (vim.pack's own prompt).
  confirm = true,

  -- Apply values saved by Manager Archie on startup.
  apply_saved = true,

  -- Where Manager Archie stores settings and keymaps.
  -- Default: stdpath("state")/archie/state.json
  store = nil,

  profile = {
    -- Collect timings at all (very cheap).
    enabled = true,
    -- Attribute every sourced file to its plugin. Gives per-plugin startup cost
    -- including plugin/ and after/plugin/ scripts. Disable to save a few µs.
    sources = true,
  },

  ui = {
    border = "rounded",
    -- Fractions of the screen used by the popup (clamped by max_*).
    width = 0.62,
    height = 0.72,
    max_width = 110,
    max_height = 32,
    -- Override highlight groups, e.g. { ArchieTitle = { bold = true } }.
    highlights = {},
  },

  keymaps = {
    -- Default keymaps created by Archie. Set to false to define your own.
    --   <leader>a  -> :Archie
    --   <leader>ap -> profile
    --   <leader>au -> update
    --   <leader>as -> Manager Archie: settings
    --   <leader>ak -> Manager Archie: keymaps
    defaults = true,
    prefix = "<leader>a",
  },
}

---@type ArchieConfig
M.values = vim.deepcopy(M.defaults)

--- Merge user options into the defaults.
---@param opts? table
---@return ArchieConfig
function M.setup(opts)
  M.values = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return M.values
end

return M
