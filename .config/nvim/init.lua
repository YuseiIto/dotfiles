-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable", lazypath,
  })

  -- NOTE: lazy.nvim records its own checked-out commit in the lockfile on
  -- startup, before `:Lazy restore` could read it, so pin it here.
  local lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json"
  local lock = vim.json.decode(table.concat(vim.fn.readfile(lockfile), "\n"))
  vim.fn.system({ "git", "-C", lazypath, "checkout", "--quiet", lock["lazy.nvim"].commit })
  if vim.v.shell_error ~= 0 then
    error("lazy.nvim: could not check out the commit in lazy-lock.json")
  end
end
vim.opt.rtp:prepend(lazypath)

local features = require "features"

require "base"
require "key"      -- Key bindings
require("lazy").setup("plugins", {
  -- No bundled plugin currently requires luarocks. Re-enable if a future
  -- plugin needs it (the :checkhealth will tell you).
  rocks = { enabled = false },
})
require "color"    -- Colors

if features.lsp then
require "lsp/lsp"  -- LSP Configurations
end
