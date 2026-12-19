-- tpope/vim-surround
--
-- visual modeで選択した文字列を囲む

return {
	"tpope/vim-surround",
	event = { "BufRead", "BufNewFile" },
	dependencies = { "tpope/vim-repeat" },
}
