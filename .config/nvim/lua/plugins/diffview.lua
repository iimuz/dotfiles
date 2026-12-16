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
local function sync_buf(bufnr, on_done)
	local bcache = require("gitsigns.cache").cache[bufnr]
	local want = bcache and active and bcache.git_obj.repo.toplevel == active.root and active.base or nil
	if not bcache or bcache.git_obj.revision == want then
		if on_done then
			on_done()
		end
		return
	end
	vim.api.nvim_buf_call(bufnr, function()
		require("gitsigns").change_base(want, false, on_done)
	end)
end

-- on_done は接続済みのバッファすべての比較元を変え終えてから呼ぶ
local function set_active(entry, on_done)
	if entry == active then
		if on_done then
			on_done()
		end
		return
	end
	active = entry
	local bufs = vim.tbl_keys(require("gitsigns.cache").cache)
	local pending = #bufs + 1
	local function done()
		pending = pending - 1
		if pending == 0 and on_done then
			vim.schedule(on_done)
		end
	end
	for _, bufnr in ipairs(bufs) do
		sync_buf(bufnr, done)
	end
	require("gitsigns").toggle_word_diff(active ~= nil)
	done()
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
		return nil, vim.trim(result.stderr)
	end
	return vim.trim(result.stdout)
end

local function notify_error(err)
	vim.notify(err, vim.log.levels.ERROR)
end

-- 開いている view か表示中のファイルのリポジトリを使い、見つからなければ作業ディレクトリのリポジトリを使う
local function find_root()
	local current = require("diffview.lib").get_current_view()
	local dir = current and current.adapter.ctx.toplevel or vim.fn.expand("%:p:h")
	local root, err = git({ "rev-parse", "--show-toplevel" }, vim.fn.isdirectory(dir) == 1 and dir or nil)
	if root then
		return root
	end
	root = git({ "rev-parse", "--show-toplevel" })
	if not root then
		notify_error(err)
	end
	return root
end

local function open_pr_view(base_ref)
	local root = find_root()
	if not root then
		return
	end
	local merge_base, err = git({ "merge-base", base_ref, "HEAD" }, root)
	if not merge_base then
		notify_error(err)
		return
	end
	-- view を開いた時点で、表示するファイルの印が PR 全体の差分になっているようにする
	set_active({ base = merge_base, root = root }, function()
		vim.cmd("DiffviewOpen -C" .. vim.fn.fnameescape(root) .. " " .. merge_base .. "...HEAD --imply-local")
		local entry = { view = require("diffview.lib").get_current_view(), base = merge_base, root = root }
		review_views = vim.list_extend(vim.list_slice(review_views), { entry })
		set_active(entry)
	end)
end

local function find_entry(view)
	return view and vim.iter(review_views):find(function(entry)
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
	-- :tabclose では移動先の view_enter が先に来るので、移動先が PR の view ならその比較元を残す
	local current = find_entry(require("diffview.lib").get_current_view())
	set_active(current or review_views[#review_views])
end

local cycle_names = { "diff1_plain", "diff2_horizontal", "diff1_inline" }
-- 追加や削除したファイルは diff1_plain だと片側が空になり、diff1_raw は巡回の途中に戻せないので、
-- 左右比較と、片側の内容を 1 つの窓に出す diff1_inline を行き来する。
local one_sided_cycle_names = { "diff2_horizontal", "diff1_inline" }

local function is_one_sided(entry)
	return entry.status == "A" or entry.status == "?" or entry.status == "D"
end

-- Diffview の既定の巡回は全ファイルを同じレイアウトに変え、片側だけのファイルも diff1_plain にして空にするので、
-- 片側だけのファイルには diff1_plain の代わりに diff1_inline を使う。
local function cycle_layout()
	local view = require("diffview.lib").get_current_view()
	local DiffView = require("diffview.scene.views.diff.diff_view").DiffView
	local cur = view and view:instanceof(DiffView) and view.cur_entry
	if not cur or cur.kind == "conflicting" then
		require("diffview.actions").cycle_layout()
		return
	end
	local config = require("diffview.config")
	local names = is_one_sided(cur) and one_sided_cycle_names or cycle_names
	local idx = vim.iter(ipairs(names)):find(function(_, name)
		return cur.layout.name == name
	end) or 0
	local target = names[idx % #names + 1]
	for _, entry in ipairs(vim.list_extend(vim.list_slice(view.panel.files.working), view.panel.files.staged)) do
		local name = (target == "diff1_plain" and is_one_sided(entry)) and "diff1_inline" or target
		entry:convert_layout(config.name_to_layout(name))
	end
	view:set_file(cur, false)
end

local cycle_layout_map = { "n", "g<C-x>", cycle_layout, { desc = "Cycle through available layouts" } }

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
			view = { cycle_layout_map },
			file_panel = { cycle_layout_map },
			file_history_panel = { cycle_layout_map },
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
