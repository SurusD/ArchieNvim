-- Archie configuration: the plugin manager, Manager Archie and its state.
--
-- Called first so saved settings (including vim.g.mapleader) are available to
-- the rest of the config. Plugins are added at the very end of config/init.lua.
local archie = require("archie")

archie.setup({
  -- Ask before installing newly added plugins (vim.pack's prompt).
  confirm = true,

  -- Apply the values saved by Manager Archie on every start.
  apply_saved = true,

  profile = {
    enabled = true,
    -- Count every sourced file per plugin, including after/plugin.
    sources = true,
  },

  ui = {
    border = "rounded",
    width = 0.62,
    height = 0.75,
    max_width = 110,
    -- Customise the popup look, e.g.:
    -- highlights = { ArchieTitle = { bold = true, fg = "#8bd5ca" } },
  },

  keymaps = {
    -- <leader>a  :Archie        <leader>ap profile
    -- <leader>au update         <leader>as settings
    -- <leader>ak keymaps
    defaults = true,
    prefix = "<leader>a",
  },
})
