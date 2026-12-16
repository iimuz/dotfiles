-- Colorscheme

return {
	-- cyberdream
	-- see: <https://github.com/scottmckendry/cyberdream.nvim>
	{
		"scottmckendry/cyberdream.nvim",
		lazy = false,
		priority = 1000,
		config = function()
			require("cyberdream").setup({
				-- cyberdream は GitSigns*Inline を背景色に寄せて混ぜていて、word_diff の語の色がほとんど見えない。
				-- gitsigns は *LnInline を default = true で作るので、テーマ側の定義が優先される。
				highlights = {
					GitSignsAddLnInline = { link = "DiffAdd" },
					GitSignsChangeLnInline = { link = "DiffText" },
					GitSignsDeleteLnInline = { link = "DiffDelete" },
				},
			})
			vim.cmd([[ colorscheme cyberdream ]])
		end,
	},
}
