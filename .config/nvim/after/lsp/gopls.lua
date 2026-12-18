-- GoのLSP設定

---@type vim.lsp.Config
return {
	capabilities = {
		workspace = {
			didChangeWatchedFiles = {
				dynamicRegistration = false,
			},
		},
	},
	settings = {
		gopls = {
			-- 不要なディレクトリを除外
			directoryFilters = { "-**/node_modules", "-**/vendor", "-**/.git" },
		},
	},
}
