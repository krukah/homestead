return {
  {
    "coder/claudecode.nvim",
    dependencies = { "folke/snacks.nvim" },
    -- Start the websocket server at launch so the CLI can `/ide` at any time.
    event = "VeryLazy",
    opts = {
      -- Claude runs in the zellij "cc" tab, not inside Neovim. This plugin only
      -- serves the IDE websocket; connect the CLI with `/ide` or `claude --ide`.
      terminal = { provider = "none" },
    },
    cmd = {
      "ClaudeCode",
      "ClaudeCodeAdd",
      "ClaudeCodeSend",
      "ClaudeCodeTreeAdd",
      "ClaudeCodeStatus",
      "ClaudeCodeStart",
      "ClaudeCodeStop",
      "ClaudeCodeDiffAccept",
      "ClaudeCodeDiffDeny",
      "ClaudeCodeCloseAllDiffs",
    },
    keys = {
      { "<leader>a", nil, desc = "AI/Claude Code" },
      { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
      { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current buffer to Claude" },
      { "<leader>at", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file from explorer to Claude" },
      { "<leader>a?", "<cmd>ClaudeCodeStatus<cr>", desc = "Claude connection status" },
      { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
      { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny Claude diff" },
    },
  },

  {
    "coder/claudecode.nvim",
    init = function()
      require("prclaude").setup()
      require("prchecks").setup()
    end,
    keys = {
      { "<leader>gc", function() require("prclaude").pick() end, desc = "PR comments → Claude" },
      { "<leader>gC", function() require("prclaude").pick({ all = true }) end, desc = "PR comments, all → Claude" },
      { "<leader>gf", function() require("prchecks").pick() end, desc = "PR failed checks → Claude" },
      { "<leader>gF", function() require("prchecks").pick({ all = true }) end, desc = "PR checks, all → Claude" },
    },
  },
}
