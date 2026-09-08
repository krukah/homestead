return {
  {
    "mrcjkb/rustaceanvim",
    opts = {
      server = {
        default_settings = {
          ["rust-analyzer"] = {
            -- A separate target dir keeps rust-analyzer off the cargo lock the
            -- CLI holds, so `cargo build` and the editor never block each other.
            cargo = { targetDir = true, buildScripts = { enable = true } },
            check = { command = "clippy", extraArgs = { "--all-targets" } },
            procMacro = { enable = true },
            files = { excludeDirs = { ".git", "node_modules", "target" } },
          },
        },
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        vtsls = {
          settings = {
            typescript = {
              tsserver = { maxTsServerMemory = 8192 },
            },
          },
        },
        eslint = {
          settings = { workingDirectories = { mode = "auto" } },
        },
      },
    },
  },

  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        "graphql",
        "hcl",
        "kdl",
        "make",
        "sql",
        "tsx",
      })
    end,
  },
}
