return {
  -- Render plots and images inline in Kitty
  {
    "3rd/image.nvim",
    build = false,
    opts = {
      backend = "kitty",
      processor = "magick_cli",
      max_width = 100,
      max_height = 12,
      max_height_window_percentage = math.huge,
      max_width_window_percentage = math.huge,
      window_overlap_clear_enabled = true,
      window_overlap_clear_ft_ignore = { "cmp_menu", "cmp_docs", "" },
    },
  },

  -- Convert .ipynb <-> .md on the fly so render-markdown.nvim renders it nicely
  {
    "GCBallesteros/jupytext.nvim",
    opts = {
      style = "markdown",
      output_extension = "md",
      force_ft = "markdown",
    },
  },

  -- LSP (autocomplete, diagnostics) inside markdown code blocks
  {
    "quarto-dev/quarto-nvim",
    dependencies = {
      "jmbuhr/otter.nvim",
      "nvim-treesitter/nvim-treesitter",
    },
    ft = { "quarto", "markdown" },
    opts = {
      lspFeatures = {
        languages = { "python" },
        chunks = "all",
        diagnostics = { enabled = true },
        completion = { enabled = true },
      },
      codeRunner = {
        enabled = true,
        default_method = "molten",
      },
    },
    config = function(_, opts)
      require("quarto").setup(opts)
      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "markdown", "quarto" },
        callback = function(args)
          vim.schedule(function()
            if vim.api.nvim_buf_is_valid(args.buf) then
              pcall(require("otter").activate)
            end
          end)
        end,
      })
    end,
    keys = {
      { "<leader>mc", ":QuartoSend<CR>", desc = "Quarto: Run current cell" },
      { "<leader>ma", ":QuartoSendAll<CR>", desc = "Quarto: Run all cells" },
    },
  },

  -- Run Jupyter kernels and display outputs inside Neovim
  {
    "benlubas/molten-nvim",
    version = "^1.0.0",
    dependencies = { "3rd/image.nvim" },
    build = ":UpdateRemotePlugins",
    init = function()
      vim.g.molten_image_provider = "image.nvim"
      vim.g.molten_output_win_max_height = 20
      vim.g.molten_auto_open_output = false
      vim.g.molten_wrap_output = true
      vim.g.molten_virt_text_output = true
      vim.g.molten_virt_lines_off_by_1 = true
    end,
    keys = {
      { "<leader>mi", ":MoltenInit<CR>", desc = "Molten: Init kernel" },
      { "<leader>me", ":MoltenEvaluateOperator<CR>", desc = "Molten: Evaluate operator" },
      { "<leader>ml", ":MoltenEvaluateLine<CR>", desc = "Molten: Evaluate line" },
      { "<leader>mv", ":<C-u>MoltenEvaluateVisual<CR>gv", mode = "v", desc = "Molten: Evaluate visual" },
      { "<leader>mo", ":MoltenEnterOutput<CR>", desc = "Molten: Enter output" },
      { "<leader>mh", ":MoltenHideOutput<CR>", desc = "Molten: Hide output" },
      { "<leader>md", ":MoltenDelete<CR>", desc = "Molten: Delete output" },
      { "<leader>mr", ":MoltenRestart!<CR>", desc = "Molten: Restart kernel" },
    },
  },
}
