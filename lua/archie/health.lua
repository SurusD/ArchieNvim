-- :checkhealth archie
local M = {}

function M.check()
  vim.health.start("archie")

  if type(vim.pack) == "table" and type(vim.pack.add) == "function" then
    vim.health.ok("vim.pack is available (Neovim 0.12+)")
  else
    vim.health.error("vim.pack is missing; Archie needs Neovim 0.12 or newer")
  end

  if vim.fn.executable("git") == 1 then
    vim.health.ok("git: " .. vim.fn.system({ "git", "--version" }):gsub("%s+$", ""))
  else
    vim.health.error("git is not executable; installing and updating plugins will fail")
  end

  local ok, loader = pcall(require, "archie.loader")
  if ok then
    local all = loader.all()
    local loaded = #loader.loaded_names()
    if #all == 0 then
      vim.health.warn("No plugin specs added yet (see lua/plugins/init.lua)")
    else
      vim.health.ok(("%d plugins, %d loaded in this session"):format(#all, loaded))
    end
  end

  local doc = vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt")
  vim.health.info("Plugin directory: " .. doc)
  vim.health.info("Lockfile: " .. vim.fs.joinpath(vim.fn.stdpath("config"), "nvim-pack-lock.json"))
  vim.health.info("Manager state: " .. require("archie.store").path())
end

return M
