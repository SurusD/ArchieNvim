-- Startup order:
--   1. Archie: read Manager Archie's state, apply saved settings (incl. mapleader)
--   2. Your editor defaults
--   3. Your keymaps
--   4. Plugins: install/lazy-load/configure, then saved keymaps win at VimEnter
require "config.archie"
require "config.options"
require "keymap"

require("archie").add(require "plugins")
