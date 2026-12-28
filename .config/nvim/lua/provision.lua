-- Failure reporting for the headless plugin install run by the neovim cookbook.
local M = {}

-- NOTE: lazy.nvim turns errors raised in a plugin's `config` into messages, so
-- code running there records its failure here instead of raising.
M.failures = {}

local function collect_plugin_failures()
  local has_errors = require("lazy.core.plugin").has_errors
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    if not plugin._.installed or has_errors(plugin) then
      table.insert(M.failures, name .. ": installation failed")
    end
  end
end

-- Quit with an error if anything failed. Neovim itself exits 0 even when a
-- plugin could not be installed or init.lua raised an error.
function M.finish()
  local ok, err = pcall(collect_plugin_failures)
  if not ok then
    table.insert(M.failures, "lazy.nvim: " .. tostring(err))
  end

  if #M.failures > 0 then
    io.stderr:write("\n" .. table.concat(M.failures, "\n") .. "\n")
    vim.cmd("cquit 1")
  end
end

return M
