local features = require("features")

return {
  "nvim-treesitter/nvim-treesitter",
  enabled = features.basic_amenities,
  branch = "main",
  lazy = false,
  build = ":TSUpdate",
  config = function()
    local langs = {
      "bash", "c", "cpp", "css", "diff", "dockerfile", "git_config",
      "gitcommit", "gitignore", "go", "html", "javascript", "json",
      "kotlin", "lua", "luadoc", "make", "markdown",
      "markdown_inline", "ocaml", "prisma", "python", "query", "regex",
      "ruby", "rust", "terraform", "toml", "tsx", "typescript", "vim",
      "vimdoc", "yaml",
    }

    local install = require("nvim-treesitter").install(langs)
    -- NOTE: Installation is asynchronous, so a headless `+qa` would quit with
    -- parsers still being compiled. The timeout is in milliseconds.
    if #vim.api.nvim_list_uis() == 0 then
      local ok, result = pcall(install.wait, install, 600000)
      if not ok or not result then
        local reason = ok and "some parsers failed to install" or tostring(result)
        table.insert(require("provision").failures, "nvim-treesitter: " .. reason)
      end
    end

    local group = vim.api.nvim_create_augroup("dotfiles-treesitter", { clear = true })
    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      pattern = langs,
      callback = function(args)
        pcall(vim.treesitter.start, args.buf)
        vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end,
    })
  end,
}
