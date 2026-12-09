-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

------------------------------------------------------------------------------
-- Markdown: Override LazyVim's wrap_spell autocmd to disable wrap in markdown
------------------------------------------------------------------------------
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function()
    vim.opt_local.wrap = false
  end,
})

------------------------------------------------------------------------------
-- :ToTemplate: pasa el string '...' de la línea actual a template literal
-- (solo convierte \n; no protege backticks ni ${)
------------------------------------------------------------------------------
vim.api.nvim_create_user_command("ToTemplate", [[s/'\(.*\)'/`\1`/e | s/\\n/\r/ge]], {})

vim.keymap.set("n", "<leader>cT", "<cmd>ToTemplate<cr>", { desc = "String a template literal" })
