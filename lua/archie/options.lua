-- A curated, human friendly registry of Neovim options.
--
-- Format of an entry:
--   { name, type, description, values? }
--     name    - option name as used by :set / vim.o
--     type    - "boolean" | "number" | "string"
--     desc    - one sentence a human can understand
--     values  - optional list of allowed values (rendered as a picker)
--
-- Manager Archie shows the readable name ("Auto Indent"), the current value
-- and the description. Options unknown to the running Neovim are skipped.
local M = {}

-- Whole-name overrides, for names that read badly when split.
M.readable_words = {
  backspace = "Backspace",
  clipboard = "Clipboard",
  cmdheight = "Command Height",
  cpo = "Compatible",
  completeopt = "Completion Options",
  eol = "EOL",
  eof = "EOF",
  grepprg = "Grep Program",
  hlsearch = "Highlight Search",
  inccommand = "Incremental Command",
  keywordprg = "Keyword Program",
  makeprg = "Make Program",
  maplocalleader = "Map Local Leader",
  mapleader = "Map Leader",
  pumborder = "Popup Border",
  pumheight = "Popup Height",
  scrolloff = "Scroll Offset",
  shortmess = "Short Messages",
  sidescrolloff = "Side Scroll Offset",
  synmaxcol = "Syntax Max Column",
  termguicolors = "Term GUI Colors",
  timeoutlen = "Timeout Length",
  ttimeout = "Terminal Timeout",
  ttimeoutlen = "Terminal Timeout Length",
  ui = "UI",
  url = "URL",
  winborder = "Window Border",
}

-- Vocabulary used to split run-together option names ("autoindent").
local vocabulary = {
  "always", "auto", "back", "backup", "background", "below", "board", "border", "break",
  "case", "chars", "clip", "cmd", "col", "color", "colors", "column", "command",
  "complete", "conceal", "copy", "cursor", "default", "directory", "edit", "end",
  "engine", "equal", "error", "expand", "file", "fill", "fix", "flag", "fold", "format",
  "formats", "grep", "gui", "height", "hidden", "history", "hl", "ignore", "in", "inc",
  "indent", "join", "jump", "keyword", "last", "lazy", "leader", "len", "level",
  "levels", "line", "list", "make", "match", "max", "mess", "method", "mode", "mouse", "name",
  "number", "of", "off", "opt", "options", "pairs", "preserve", "prg", "pum", "read",
  "redraw", "regexp", "relative", "right", "round", "scan", "scroll", "search",
  "selection", "session", "shada", "shell", "shift", "short", "show", "side", "sign",
  "smart", "soft", "space", "spaces", "split", "status", "stop", "swap", "syn", "tab",
  "tabline", "term", "text", "time", "timeout", "undo", "update", "view", "virtual",
  "which", "wild", "win", "width", "wrap", "write",
}

local word_set = {}
do
  for _, word in ipairs(vocabulary) do
    word_set[word] = true
  end
end

local max_word = 10
do
  for word in pairs(word_set) do
    max_word = math.max(max_word, #word)
  end
end

--- Split "autoindent" into { "auto", "indent" }.
---@param part string
---@return string[]
local function segment(part)
  local ok, res = pcall(function()
    local out, i, matched = {}, 1, false
    while i <= #part do
      local found
      for len = math.min(max_word, #part - i + 1), 2, -1 do
        local candidate = part:sub(i, i + len - 1)
        if word_set[candidate] then
          found = candidate
          break
        end
      end
      if found then
        matched = true
        out[#out + 1] = found
        i = i + #found
      else
        out[#out + 1] = part:sub(i, i)
        i = i + 1
      end
    end
    -- Names that do not split (list, ruler, bomb) stay whole words.
    if not matched then
      return { part }
    end
    return out
  end)
  return ok and res or { part }
end

--- "autoindent" -> "Auto Indent", "pumheight" -> "Popup Height"
---@param name string
---@return string
function M.readable(name)
  local exact = M.readable_words[name]
  if exact then
    return exact
  end

  local words = {}
  for part in name:gmatch("[^_]+") do
    for _, piece in ipairs(segment(part)) do
      if M.readable_words[piece] then
        words[#words + 1] = M.readable_words[piece]
      else
        words[#words + 1] = piece:sub(1, 1):upper() .. piece:sub(2)
      end
    end
  end
  return table.concat(words, " ")
end

M.groups = {
  {
    name = "Editing",
    desc = "Indentation, wrapping and how text is inserted",
    options = {
      { "autoindent", "boolean", "Copy the indent from the current line when starting a new one." },
      { "smartindent", "boolean", "Add extra indent for C-like syntax (braces, keywords)." },
      { "cindent", "boolean", "Use C-style automatic indenting, based on the file type rules." },
      { "expandtab", "boolean", "Insert spaces instead of a Tab character when pressing Tab." },
      { "shiftwidth", "number", "Number of columns used for each step of (auto)indent." },
      { "tabstop", "number", "How many columns a real Tab character is displayed as." },
      { "softtabstop", "number", "Columns a Tab counts for while editing; 0 means use 'tabstop'." },
      { "smarttab", "boolean", "Tab at the start of a line uses 'shiftwidth', elsewhere 'tabstop'." },
      { "shiftround", "boolean", "Round indentation to a multiple of 'shiftwidth'." },
      { "copyindent", "boolean", "Copy the exact whitespace structure of the previous line." },
      { "preserveindent", "boolean", "Keep the existing indent characters when re-indenting." },
      { "linebreak", "boolean", "Wrap long lines at word boundaries instead of mid-word." },
      { "breakindent", "boolean", "Indent wrapped screen lines like the line they continue." },
      { "wrap", "boolean", "Display long lines as several screen lines." },
      { "textwidth", "number", "Maximum line width for automatic text wrapping; 0 disables it." },
      {
        "virtualedit",
        "string",
        "Allow the cursor past the end of a line ('all', 'block', 'insert', 'onemore').",
        { "", "all", "block", "insert", "onemore" },
      },
      {
        "backspace",
        "string",
        "What <BS> may delete: 'indent', 'eol', 'start' or a combination.",
      },
      { "whichwrap", "string", "Which keys move across line boundaries, e.g. 'b,s,h,l'." },
      { "formatoptions", "string", "How automatic formatting works while typing or with gq." },
      { "matchpairs", "string", "Pairs that % jumps between, e.g. '(:),{:},[:]'." },
      { "joinspaces", "boolean", "Insert two spaces after punctuation when joining lines." },
    },
  },
  {
    name = "Interface",
    desc = "Line numbers, columns, splits and the look of the editor",
    options = {
      { "number", "boolean", "Show absolute line numbers in the gutter." },
      { "relativenumber", "boolean", "Show line numbers relative to the cursor line." },
      { "numberwidth", "number", "Minimum width of the number column." },
      { "cursorline", "boolean", "Highlight the screen line the cursor is on." },
      { "cursorcolumn", "boolean", "Highlight the screen column the cursor is on." },
      { "colorcolumn", "string", "Columns to highlight, e.g. '80' or '80,120'." },
      {
        "signcolumn",
        "string",
        "Where to show signs (diagnostics, git): 'auto', 'yes', 'yes:1', 'no', 'number'.",
        { "auto", "yes", "yes:1", "yes:2", "yes:3", "yes:4", "yes:9", "no", "number" },
      },
      { "foldcolumn", "string", "Width of the fold column ('auto' or a number)." },
      {
        "foldmethod",
        "string",
        "How folds are computed.",
        { "manual", "indent", "expr", "marker", "syntax", "diff" },
      },
      { "foldlevel", "number", "Folds with a higher level than this are closed." },
      { "scrolloff", "number", "Lines always kept visible above and below the cursor." },
      { "sidescrolloff", "number", "Columns always kept visible left and right of the cursor." },
      { "scrolljump", "number", "Lines to scroll when the cursor leaves the window." },
      { "list", "boolean", "Show invisible characters like spaces and tabs." },
      { "listchars", "string", "Characters used for 'list', e.g. 'tab:>-,trail:·'." },
      { "laststatus", "number", "0 = no statusline, 1 = only with splits, 2 = always, 3 = global." },
      { "showtabline", "number", "0 = never, 1 = only with tabs, 2 = always show the tabline." },
      { "cmdheight", "number", "Number of lines used by the command line." },
      { "termguicolors", "boolean", "Use 24-bit RGB colors instead of 256 terminal colors." },
      {
        "background",
        "string",
        "Assumed background of the terminal; affects colorschemes.",
        { "dark", "light" },
      },
      {
        "winborder",
        "string",
        "Default border of floating windows.",
        { "none", "single", "double", "rounded", "solid", "shadow" },
      },
      { "pumheight", "number", "Maximum number of items in the completion popup." },
      { "pumborder", "string", "Border of the completion popup (0.11+).", { "", "single", "rounded", "double", "solid" } },
      { "splitright", "boolean", "Open new vertical splits to the right of the current window." },
      { "splitbelow", "boolean", "Open new horizontal splits below the current window." },
      { "equalalways", "boolean", "Keep windows equally sized when opening and closing splits." },
      { "conceallevel", "number", "How concealed text is displayed: 0 shows raw text, 2 hides it." },
      { "concealcursor", "string", "Modes in which concealed text is shown at the cursor line." },
      { "showmode", "boolean", "Show the current mode in the command line." },
      { "showcmd", "boolean", "Show the keys of a pending command." },
      { "ruler", "boolean", "Show the cursor position in the status line." },
      { "title", "boolean", "Set the terminal window title." },
      { "shortmess", "string", "Which messages are abbreviated or skipped." },
      { "fillchars", "string", "Characters used for window separators and other fill." },
      { "showbreak", "string", "String shown at the start of wrapped lines." },
    },
  },
  {
    name = "Search & Replace",
    desc = "Finding text and substituting it",
    options = {
      { "ignorecase", "boolean", "Ignore case in search patterns." },
      { "smartcase", "boolean", "Override 'ignorecase' when the search contains uppercase." },
      { "incsearch", "boolean", "Show search matches while the pattern is still being typed." },
      { "hlsearch", "boolean", "Highlight all matches of the last search." },
      { "wrapscan", "boolean", "Searches wrap around the start and end of the file." },
      { "gdefault", "boolean", "Make :substitute replace every match by default." },
      {
        "inccommand",
        "string",
        "Preview :substitute changes live ('nosplit', 'split', '').",
        { "nosplit", "split", "" },
      },
    },
  },
  {
    name = "Files & Buffers",
    desc = "Undo history, swap files, backups and encodings",
    options = {
      { "hidden", "boolean", "Keep buffers loaded after they are no longer displayed." },
      { "swapfile", "boolean", "Create a swap file for the buffer." },
      { "undofile", "boolean", "Persist the undo history in a file between sessions." },
      { "undolevels", "number", "How many undo steps are remembered." },
      { "backup", "boolean", "Keep a backup of the previous version when overwriting a file." },
      { "writebackup", "boolean", "Keep a backup while writing, even when 'nobackup' is set." },
      { "backupcopy", "string", "Whether backups are copies or renames: 'yes', 'no', 'auto'." },
      { "autoread", "boolean", "Reload buffers whose file changed outside Neovim." },
      { "confirm", "boolean", "Ask for confirmation instead of failing commands like :q." },
      { "fileformats", "string", "Line ending formats to try, e.g. 'unix,dos'." },
      { "fixendofline", "boolean", "Ensure a file ends with a final newline." },
      { "endofline", "boolean", "Write a final newline at the end of the file." },
      { "bomb", "boolean", "Prepend a UTF-8 byte order mark to the file." },
      { "shada", "string", "What is stored in the ShaDa file between sessions." },
      { "directory", "string", "Directories used for swap files, e.g. '~/.local/state/nvim/swap//'." },
      { "sessionoptions", "string", "What :mksession saves." },
      { "viewoptions", "string", "What is saved and restored by :mkview." },
    },
  },
  {
    name = "Performance",
    desc = "Timeouts, redraw behaviour and limits",
    options = {
      { "updatetime", "number", "Milliseconds of idle time before 'CursorHold' and similar events." },
      { "timeout", "boolean", "Wait for a mapped key sequence to complete." },
      { "timeoutlen", "number", "Milliseconds to wait for the next key of a mapping." },
      { "ttimeout", "boolean", "Use timeouts for terminal key codes." },
      { "ttimeoutlen", "number", "Milliseconds to wait for the rest of a terminal key code." },
      { "lazyredraw", "boolean", "Do not redraw while running macros and registers." },
      { "synmaxcol", "number", "Only highlight syntax up to this column." },
      { "redrawtime", "number", "Milliseconds before syntax highlighting gives up on a line." },
      { "history", "number", "How many command line and search history entries are kept." },
      { "regexpengine", "number", "Regex engine: 0 = automatic, 1 = old, 2 = NFA." },
    },
  },
  {
    name = "Completion",
    desc = "Insert mode completion and command line matching",
    options = {
      {
        "completeopt",
        "string",
        "Completion menu behaviour, e.g. 'menuone,noselect' or 'fuzzy'.",
      },
      { "complete", "string", "Where <C-n> looks for completions, e.g. '.,w,b,u'." },
      { "wildmode", "string", "Command line completion mode, e.g. 'last,list:longest'." },
      { "wildoptions", "string", "Extra command line completion features, e.g. 'pum,fuzzy'." },
      { "wildignore", "string", "Glob patterns of files to ignore during completion." },
      { "wildignorecase", "boolean", "Ignore case when completing file names." },
    },
  },
  {
    name = "External Tools",
    desc = "Programs Neovim calls: shell, grep, make, keyword program",
    options = {
      { "shell", "string", "Shell used for :! commands and system()." },
      { "shellcmdflag", "string", "Argument passed to the shell to run a command." },
      { "grepprg", "string", "Program used by :grep." },
      { "grepformat", "string", "How :grep output is parsed." },
      { "makeprg", "string", "Program used by :make." },
      { "errorformat", "string", "How compiler errors are parsed." },
      { "keywordprg", "string", "Program used by K to look up the word under the cursor." },
    },
  },
  {
    name = "System",
    desc = "Clipboard, mouse and terminal integration",
    options = {
      { "clipboard", "string", "Clipboard to sync with: 'unnamedplus' for the OS clipboard, '' to disable." },
      {
        "mouse",
        "string",
        "Where the mouse works: 'a' everywhere, 'n' normal, 'v' visual, 'i' insert, 'c' command.",
        { "a", "n", "v", "i", "c", "nic", "nvi", "" },
      },
      { "selection", "string", "How the mouse selects text: 'inclusive', 'exclusive', 'old'." },
    },
  },
}

--- Non-option entries shown in the settings menu.
M.globals = {
  { "mapleader", "string", "The key that <leader> expands to in mappings." },
  { "maplocalleader", "string", "The key that <localleader> expands to in buffer-local mappings." },
  { "colorscheme", "string", "Colorscheme loaded at startup (applied with :colorscheme)." },
}

local known = nil

---@param name string
---@return boolean
function M.exists(name)
  if not known then
    known = {}
    for opt in pairs(vim.api.nvim_get_all_options_info()) do
      known[opt] = true
    end
  end
  if known[name] then
    return true
  end
  -- Global variables do not need to be options.
  return false
end

--- Options metadata from Neovim itself (type, default, scope).
---@param name string
---@return table|nil
local info_cache = {}

function M.info(name)
  local cached = info_cache[name]
  if cached ~= nil then
    return cached or nil
  end
  local ok, info = pcall(vim.api.nvim_get_option_info2, name, {})
  info_cache[name] = ok and info or false
  return ok and info or nil
end

return M
