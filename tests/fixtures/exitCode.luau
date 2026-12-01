--[[
	exec fixture: prints a line, then exits with code 3.
]]

const process = require("@std/process")

print("about to exit")
process.exit(3)
