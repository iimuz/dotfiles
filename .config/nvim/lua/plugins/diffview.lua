-- diffview-plus.nvim
-- see: <https://github.com/dlyongemallo/diffview-plus.nvim>
--
-- gitの差分表示

return {
	"dlyongemallo/diffview-plus.nvim",
	version = "*",
	enabled = true,
	opts = {
		view = {
			default = { layout = "diff1_inline" },
			file_history = { layout = "diff1_inline" },
			cycle_layouts = { default = { "diff1_inline", "diff2_horizontal" } },
			inline = { style = "overleaf" },
		},
	},
	cmd = { "DiffviewOpen", "DiffviewFileHistory" },
	keys = {
		{
			"<Leader>db",
			function()
				vim.ui.input({ prompt = "Enter base branch name: " }, function(branch_name)
					if branch_name == nil or branch_name == "" then
						return
					end
					local result = vim.system({ "git", "merge-base", branch_name, "HEAD" }, { text = true }):wait()
					if result.code ~= 0 then
						vim.notify(vim.trim(result.stderr), vim.log.levels.ERROR)
						return
					end
					vim.cmd("DiffviewOpen " .. vim.trim(result.stdout) .. "...HEAD --imply-local")
				end)
			end,
			desc = "Diffview: PR for specific branch.",
		},
		{
			"<Leader>dl",
			"<cmd>DiffviewFileHistory --range=origin/HEAD...HEAD --right-only --no-merges<CR>",
			desc = "Diffview: Open large PR.",
		},
		{ "<Leader>df", "<cmd>DiffviewFileHistory %<CR>", desc = "Diffview: Open file history." },
		{ "<Leader>do", "<cmd>DiffviewOpen<CR>", desc = "Diffview: Open diffview." },
		{
			"<Leader>dp",
			"<cmd>DiffviewOpen origin/HEAD...HEAD --imply-local<CR>",
			desc = "⭐︎Diffview: Open PR.",
		},
	},
}
