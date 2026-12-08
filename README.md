# ArchieNvim

A small, fast Neovim 0.12 config: plain Lua, built-in `vim.pack` plugins, and
**Archie** — a dependency-free plugin manager with a floating UI called
**Manager Archie** for settings and keymaps that persist across restarts.

- No plugin manager dependency. `vim.pack` installs, updates and locks plugins.
- Lazy loading by `keys`, `cmd`, `ft` or `event` costs nothing at startup.
- Per-plugin startup profile (sourced files + `config()` time).
- Manager Archie edits options and mappings, saves every change immediately,
  and re-applies them at `VimEnter` so your choices win over configs.
- Everything is plain Lua/JSON: inspect it, diff it, back it up.

## Requirements

- Neovim **0.12+** (`vim.pack`)
- `git` on `PATH`

## Install

```sh
git clone https://github.com/SurusD/ArchieNvim.git "$XDG_CONFIG_HOME/nvim"
```

On Windows (PowerShell):

```powershell
git clone https://github.com/SurusD/ArchieNvim.git "$env:LOCALAPPDATA\nvim"
```

Back up your existing config first if you have one. Start Neovim; the plugin
list is empty by default, so nothing is downloaded until you add specs.

## Structure

```
init.lua                 entry point: require "config"
lua/
  config/init.lua        startup order
  config/archie.lua      Archie setup (confirm, profile, UI, default keys)
  config/options.lua     editor defaults
  keymap/init.lua        your mappings
  plugins/init.lua       plugin specs (empty + commented examples)
  archie/                the plugin manager
    ui/                  popup framework and every view
doc/archie.txt           :help archie
```

## Startup order

1. `config.archie` — Archie reads its state and applies saved settings
   (including `mapleader`).
2. `config.options` — this config's editor defaults.
3. `keymap` — your mappings.
4. `archie.add(require("plugins"))` — installs missing plugins, loads eager
   ones, binds lazy triggers, then runs plugin `config()`.

Saved settings and keymaps are re-applied at `VimEnter`, so Manager Archie
always wins over config files and plugin setup.

## Adding plugins

Edit `lua/plugins/init.lua`. A spec is a `vim.pack` spec plus a few friendly
fields:

```lua
return {
  -- eager: loaded at startup, configured at VimEnter
  {
    src = "https://github.com/nvim-mini/mini.statusline",
    config = function()
      require("mini.statusline").setup()
    end,
  },

  -- lazy: only loaded when the mapping is used, then replayed
  {
    src = "https://github.com/ibhagwan/fzf-lua",
    keys = {
      { "<leader>ff", desc = "Find files" },
      { "<leader>fg", desc = "Live grep" },
    },
    config = function()
      require("fzf-lua").setup({})
    end,
  },

  -- lazy: on a command, with a dependency loaded first
  {
    src = "https://github.com/stevearc/oil.nvim",
    cmd = "Oil",
    dependencies = { "https://github.com/nvim-tree/nvim-web-devicons" },
    opts = { view_options = { show_hidden = true } },
    config = function(_, opts)
      require("oil").setup(opts)
    end,
  },
}
```

Restart Neovim once to install new plugins (`confirm` asks first), then use
`:Archie update` to keep them fresh. The `nvim-pack-lock.json` file records the
exact revisions; commit it with your config.

## Archie

| Command | What it does |
| --- | --- |
| `:Archie` | home menu: Profile, Update, Manager Archie |
| `:ManagerArchie` | Manager Archie: **Settings** and **Keymaps** |
| `:Archie profile` | per-plugin startup cost |
| `:Archie update` | update or delete installed plugins |
| `:Archie settings` | options and `vim.g` variables |
| `:Archie keymaps` | every mapping, editable |

Default keys: `<leader>a`, `<leader>ap`, `<leader>au`, `<leader>as`,
`<leader>ak` (this config sets `<leader>` to `<Space>`).

Inside a view: `j`/`k` move, `<CR>` change, `q`/`<Esc>` back, `g?` help,
`f` filter. Settings also use `r` (reset) and `a` (add a `vim.g`); Keymaps use
`a` (add a mapping); Profile uses `s` (sort) and `R` (restart).

Settings show readable names (`autoindent` → "Auto Indent"), the current value
and a short description, grouped by topic. Booleans toggle on `<CR>`;
numbers/strings open a prompt; fixed choices open a picker. Keymaps can be
renamed, have their command changed, be reset to the original, or deleted.

Everything is saved immediately to:

```
stdpath("state")/archie/state.json
```

and re-applied on the next start. The file is plain JSON and can be edited or
backed up.

## Health

```
:checkhealth archie
```

Reports `vim.pack`, `git`, plugin counts and the paths in use.

## Help

```
:help archie
```

Full documentation: setup options, spec fields, lazy loading, commands, state
file and Lua API.
"# ArchieNvim" 
