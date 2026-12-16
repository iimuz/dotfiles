-- diffview-plus.nvim
-- see: <https://github.com/dlyongemallo/diffview-plus.nvim>
--
-- gitの差分表示

-- PR の view を開いている間だけ、gitsigns の印と語の色を PR 全体の差分にする。
-- 開いている PR の view を開いた順に持ち、閉じたら残りのうち最後のものの比較元に戻す。
local review_views = {}

local function apply_base(base, on_done)
	-- gitsigns は比較元を非同期に切り替え、切り替え中に読み込んだファイルは元の比較元のまま残るので、終わってから先へ進む。
	-- 別のリポジトリのファイルを開いていると、そこには merge-base が無く切り替えが途中で止まる。直さずに通知する。
	require("gitsigns").change_base(
		base,
		true,
		vim.schedule_wrap(function(err)
			if err then
				vim.notify(err, vim.log.levels.ERROR)
			end
			require("gitsigns").toggle_word_diff(base ~= nil)
			if on_done then
				on_done()
			end
		end)
	)
end

local function open_pr_view(base_ref)
	local result = vim.system({ "git", "merge-base", base_ref, "HEAD" }, { text = true }):wait()
	if result.code ~= 0 then
		vim.notify(vim.trim(result.stderr), vim.log.levels.ERROR)
		return
	end
	local merge_base = vim.trim(result.stdout)
	apply_base(merge_base, function()
		vim.cmd("DiffviewOpen " .. merge_base .. "...HEAD --imply-local")
		local entry = { view = require("diffview.lib").get_current_view(), base = merge_base }
		review_views = vim.list_extend(vim.list_slice(review_views), { entry })
	end)
end

local function on_view_closed(view)
	local remaining = vim.tbl_filter(function(entry)
		return entry.view ~= view
	end, review_views)
	if #remaining == #review_views then
		return
	end
	review_views = remaining
	local last = remaining[#remaining]
	apply_base(last and last.base)
end

return {
	"dlyongemallo/diffview-plus.nvim",
	version = "*",
	enabled = true,
	opts = {
		view = {
			default = { layout = "diff1_plain" },
			file_history = { layout = "diff1_inline" },
			cycle_layouts = { default = { "diff1_plain", "diff2_horizontal", "diff1_inline" } },
		},
		keymaps = {
			-- diff1_plain は窓が 1 つで、Neovim 本来の ]c が動かないので gitsigns の hunk 移動に置き換える。
			diff1 = {
				{
					"n",
					"]c",
					function()
						require("gitsigns").nav_hunk("next")
					end,
					{ desc = "GitSigns: Next hunk." },
				},
				{
					"n",
					"[c",
					function()
						require("gitsigns").nav_hunk("prev")
					end,
					{ desc = "GitSigns: Previous hunk." },
				},
			},
		},
		hooks = { view_closed = on_view_closed },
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
					open_pr_view(branch_name)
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
			function()
				open_pr_view("origin/HEAD")
			end,
			desc = "⭐︎Diffview: Open PR.",
		},
	},
}
