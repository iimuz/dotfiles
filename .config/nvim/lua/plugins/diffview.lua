-- diffview-plus.nvim
-- see: <https://github.com/dlyongemallo/diffview-plus.nvim>
--
-- gitの差分表示

-- PR の view を開いている間だけ、gitsigns の印と語の色を PR 全体の差分にする。
-- 開いている PR の view を開いた順に持ち、表示中か最後に開いた PR の view の比較元を使う。
local review_views = {}
local active = nil

-- change_base の global は、切り替え中に接続したバッファを元の比較元のまま残し、
-- 別のリポジトリのバッファで止まると残りも切り替えないので、バッファごとに合わせる。
-- 比較元を変えるのは PR のリポジトリのバッファだけにする。
local function sync_buf(bufnr)
	local bcache = require("gitsigns.cache").cache[bufnr]
	if not bcache then
		return
	end
	local want = active and bcache.git_obj.repo.toplevel == active.root and active.base or nil
	if bcache.git_obj.revision == want then
		return
	end
	vim.api.nvim_buf_call(bufnr, function()
		require("gitsigns").change_base(want)
	end)
end

local function set_active(entry)
	if entry == active then
		return
	end
	active = entry
	for bufnr in pairs(require("gitsigns.cache").cache) do
		sync_buf(bufnr)
	end
	require("gitsigns").toggle_word_diff(active ~= nil)
end

-- 比較元を変えた後に接続したバッファも、最初の更新で比較元を合わせる
vim.api.nvim_create_autocmd("User", {
	pattern = "GitSignsUpdate",
	callback = function(args)
		-- gitsigns は data の無い GitSignsUpdate も出す
		local bufnr = args.data and args.data.buffer
		if active and bufnr then
			vim.schedule(function()
				sync_buf(bufnr)
			end)
		end
	end,
})

local function git(args, cwd)
	local result = vim.system(vim.list_extend({ "git" }, args), { text = true, cwd = cwd }):wait()
	if result.code ~= 0 then
		vim.notify(vim.trim(result.stderr), vim.log.levels.ERROR)
		return nil
	end
	return vim.trim(result.stdout)
end

local function open_pr_view(base_ref)
	-- 作業ディレクトリがリポジトリの外でも、開いている view かファイルのリポジトリを使う
	local current = require("diffview.lib").get_current_view()
	local dir = current and current.adapter.ctx.toplevel or vim.fn.expand("%:p:h")
	local root = git({ "rev-parse", "--show-toplevel" }, vim.fn.isdirectory(dir) == 1 and dir or nil)
	local merge_base = root and git({ "merge-base", base_ref, "HEAD" }, root)
	if not merge_base then
		return
	end
	vim.cmd("DiffviewOpen -C" .. vim.fn.fnameescape(root) .. " " .. merge_base .. "...HEAD --imply-local")
	local entry = { view = require("diffview.lib").get_current_view(), base = merge_base, root = root }
	review_views = vim.list_extend(vim.list_slice(review_views), { entry })
	set_active(entry)
end

local function find_entry(view)
	return vim.iter(review_views):find(function(entry)
		return entry.view == view
	end)
end

local function on_view_enter(view)
	local entry = find_entry(view)
	if entry then
		set_active(entry)
	end
end

local function on_view_closed(view)
	if not find_entry(view) then
		return
	end
	review_views = vim.tbl_filter(function(entry)
		return entry.view ~= view
	end, review_views)
	set_active(review_views[#review_views])
end

return {
	"dlyongemallo/diffview-plus.nvim",
	version = "*",
	enabled = true,
	opts = {
		view = {
			default = { layout = "diff1_plain" },
			file_history = { layout = "diff1_inline" },
			-- diff1_plain は右側だけを出し、削除したファイルが空になるので、片側だけの差分は 1 つの窓にその側の内容を出す
			one_sided_layout = "raw",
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
		hooks = { view_enter = on_view_enter, view_closed = on_view_closed },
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
