-- LSP Management and Keybindings

local M = {}

function M.setup()
	-- see: <https://github.com/neovim/nvim-lspconfig?tab=readme-ov-file#suggested-configuration>
	vim.api.nvim_create_autocmd("LspAttach", {
		callback = function(ctx)
			-- キーマッピング
			local set = vim.keymap.set

			set("n", "gd", vim.lsp.buf.definition, { desc = "⭐︎LSP: Go to definition.", buffer = ctx.buf })
			set("n", "gD", vim.lsp.buf.declaration, { desc = "⭐︎LSP: Go to declaration.", buffer = ctx.buf })
			set("n", "[d", function()
				vim.diagnostic.jump({ count = -1, float = true })
			end, { desc = "⭐︎LSP: Go to previous diagnostics.", buffer = ctx.buf })
			set("n", "]d", function()
				vim.diagnostic.jump({ count = 1, float = true })
			end, { desc = "⭐︎LSP: Go to next diagnostics.", buffer = ctx.buf })
			set(
				"n",
				"<C-k>",
				vim.lsp.buf.signature_help,
				{ desc = "⭐︎LSP: Show signature help.", buffer = ctx.buf }
			)
			set(
				"n",
				"<Leader>le",
				vim.diagnostic.open_float,
				{ desc = "⭐︎LSP: Show line diagnostics.", buffer = ctx.buf }
			)
			set(
				"n",
				"<Leader>ll",
				vim.diagnostic.setloclist,
				{ desc = "⭐︎LSP: Set loclist diagnostics.", buffer = ctx.buf }
			)
			set("n", "<Leader>ls", "<cmd>lsp restart<CR>", { desc = "⭐︎LSP: Restart lsp.", buffer = ctx.buf })
			set("n", "<Leader>lS", "<cmd>checkhealth vim.lsp<CR>", { desc = "⭐︎LSP: Show lsp info.", buffer = ctx.buf })
		end,
	})
end

return M
