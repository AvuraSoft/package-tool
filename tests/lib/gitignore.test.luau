--[[
	lute test tests/lib/gitignore.test.luau

	Reading `.gitignore` (src/lib/gitignore.luau): lines as Wally reads them, and which top-level files and folders
	they ignore.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const gitignore = require("../../src/lib/gitignore")

const DIR = path.format(path.join(path.format(system.tmpdir()), `pkgtool-gitignore-test-{process.pid()}`))

test.suite("gitignore", function(suite)
	suite:afterAll(function()
		if fs.exists(DIR) then
			fs.removeDirectory(DIR, { recursive = true })
		end
	end)

	suite:case("reads lines with CRLF endings, or nil without a file", function(assert)
		fs.createDirectory(DIR, { makeParents = true })
		assert.eq(gitignore.readLines(DIR), nil)

		fs.writeStringToFile(path.format(path.join(DIR, ".gitignore")), "a\r\n\r\nb\r\n")
		assert.eq(gitignore.readLines(DIR), { "a", "", "b" })
	end)

	suite:case("matches top-level names", function(assert)
		const lines = { "# Packages", "/pesde.toml", "*_packages/", "  Packages  ", "!keep", "", "src/out" }
		assert.eq(gitignore.ignoresTopLevel(lines, "pesde.toml"), true)
		assert.eq(gitignore.ignoresTopLevel(lines, "luau_packages"), true)
		assert.eq(gitignore.ignoresTopLevel(lines, "Packages"), true)
		assert.eq(gitignore.ignoresTopLevel(lines, "keep"), false)
		assert.eq(gitignore.ignoresTopLevel(lines, "src"), false)
		assert.eq(gitignore.ignoresTopLevel(lines, "wally.toml"), false)
		assert.eq(gitignore.ignoresTopLevel(nil, "Packages"), false)
	end)
end)
