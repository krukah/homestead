-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

require("worktrees").setup()
vim.keymap.set("n", "<leader>gw", function()
  require("worktrees").pick()
end, { desc = "Switch worktree" })
vim.keymap.set("n", "<leader>ac", function()
  require("worktrees").claude_here()
end, { desc = "Claude tab here" })
