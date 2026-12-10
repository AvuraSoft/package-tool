--[[
	pkgtool's home directory, where it keeps files that outlive a run: `PKGTOOL_HOME`, or `.pkgtool` in the user's
	home directory.

	Example:
	```luau
	print(home.directory()) -- C:\Users\me\.pkgtool
	```
]]

const path = require("@std/path")
const process = require("@std/process")

-- Functions --

--[[
	Returns `PKGTOOL_HOME`, or `.pkgtool` in the home directory.
]]
const function directory(): string
	const fromEnv = process.env.PKGTOOL_HOME
	if fromEnv and fromEnv ~= "" then
		return fromEnv
	end

	return path.format(path.join(path.format(process.homedir()), ".pkgtool"))
end

return table.freeze({
	directory = directory,
})
