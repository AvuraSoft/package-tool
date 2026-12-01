--[[
	pkgtool's name and version, shared by the CLI and the subcommands.

	Release builds check that the pushed tag matches `TOOL_VERSION` (see `.github/workflows/release.yml`).
]]

-- Constants --
const TOOL_NAME = "pkgtool"
const TOOL_VERSION = "0.1.0-dev"

return table.freeze({
	TOOL_NAME = TOOL_NAME,
	TOOL_VERSION = TOOL_VERSION,
})
