--[[
	lute test tests/subcommands/version.test.luau

	`pkgtool version` (src/subcommands/version.luau): next-version rules for bump/drop/set, and rewriting a manifest file
	in a scratch directory.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const output = require("../../src/output")
const version = require("../../src/subcommands/version")

const DIR = path.format(path.join(path.format(system.tmpdir()), `pkgtool-version-test-{process.pid()}`))
const MANIFEST = path.format(path.join(DIR, "default.pkg.luau"))

const SOURCE = [[
return {
	name = "averis/my-lib",
	version = "1.2.3", -- current release
	wally = { version = "0.4.0", realm = "shared" },
}
]]

const function nextOf(current: string, action: version.Action, argument: string?, pre: string?): string
	const result, err = version.nextVersion(current, action, argument, pre)
	return result or `error: {err}`
end

const function runVersion(options: { [string]: any }): (number, { string }, string)
	const out, lines = output.capture()
	const opts = table.clone(options) :: any
	opts.manifest = opts.manifest or MANIFEST
	const code = version.run(opts, { out = out })
	return code, lines, if fs.exists(MANIFEST) then fs.readFileToString(MANIFEST) else ""
end

test.suite("version.nextVersion", function(suite)
	suite:case("bumps by keyword with SemVer resets", function(assert)
		assert.eq(nextOf("1.2.3", "bump"), "1.2.4")
		assert.eq(nextOf("1.2.3", "bump", "patch"), "1.2.4")
		assert.eq(nextOf("1.2.3", "bump", "minor"), "1.3.0")
		assert.eq(nextOf("1.2.3", "bump", "major"), "2.0.0")
	end)

	suite:case("promotes pre-releases", function(assert)
		assert.eq(nextOf("1.2.3-rc.1", "bump"), "1.2.3")
		assert.eq(nextOf("1.3.0-rc.1", "bump", "minor"), "1.3.0")
		assert.eq(nextOf("1.3.1-rc.1", "bump", "minor"), "1.4.0")
		assert.eq(nextOf("2.0.0-rc.1", "bump", "major"), "2.0.0")
		assert.eq(nextOf("2.1.0-rc.1", "bump", "major"), "3.0.0")
	end)

	suite:case("drops build metadata", function(assert)
		assert.eq(nextOf("1.2.3+build.7", "bump"), "1.2.4")
	end)

	suite:case("appends a pre-release identifier", function(assert)
		assert.eq(nextOf("1.2.3", "bump", "minor", "rc.1"), "1.3.0-rc.1")
		assert.strContains(nextOf("1.2.3", "bump", nil, "bad_id"), "is not a valid SemVer version")
	end)

	suite:case("adds and subtracts deltas component by component", function(assert)
		assert.eq(nextOf("1.2.3", "bump", "0.1.0"), "1.3.3")
		assert.eq(nextOf("1.2.3", "drop"), "1.2.2")
		assert.eq(nextOf("1.2.3", "drop", "1.0.0"), "0.2.3")
		assert.strContains(nextOf("1.2.0", "drop"), "negative component")
		assert.strContains(nextOf("1.2.3", "drop", "minor"), "takes a version delta")
	end)

	suite:case("sets and validates versions", function(assert)
		assert.eq(nextOf("1.2.3", "set", "2.0.0-beta.1"), "2.0.0-beta.1")
		assert.strContains(nextOf("1.2.3", "set", "2.0"), "is not a valid SemVer version")
	end)
end)

test.suite("version.run", function(suite)
	suite:beforeEach(function()
		if fs.exists(DIR) then
			fs.removeDirectory(DIR, { recursive = true })
		end
		fs.createDirectory(DIR, { makeParents = true })
		fs.writeStringToFile(MANIFEST, SOURCE)
	end)

	suite:afterAll(function()
		if fs.exists(DIR) then
			fs.removeDirectory(DIR, { recursive = true })
		end
	end)

	suite:case("bumps every version field and keeps comments", function(assert)
		const code, lines, text = runVersion({ action = "bump" })
		assert.eq(code, 0)
		assert.strContains(text, 'version = "1.2.4", -- current release')
		assert.strContains(text, 'wally = { version = "0.4.1", realm = "shared" }')
		assert.eq(lines, { "success: version: 1.2.3 -> 1.2.4", "success: wally.version: 0.4.0 -> 0.4.1" })
	end)

	suite:case("set changes only the base version", function(assert)
		const code, lines, text = runVersion({ action = "set", argument = "3.0.0" })
		assert.eq(code, 0)
		assert.strContains(text, 'version = "3.0.0"')
		assert.strContains(text, 'version = "0.4.0"')
		assert.strContains(lines[1], 'Property "wally.version" overrides the version and was not changed')
	end)

	suite:case("dry runs leave the file unchanged", function(assert)
		const code, lines, text = runVersion({ action = "bump", argument = "major", dryRun = true })
		assert.eq(code, 0)
		assert.eq(text, SOURCE)
		assert.strContains(lines[#lines], "was not written")
	end)

	suite:case("writes nothing when any field fails", function(assert)
		const code, lines, text = runVersion({ action = "drop", argument = "0.0.4" })
		assert.eq(code, 1)
		assert.eq(text, SOURCE)
		assert.strContains(table.concat(lines, "\n"), 'Property "version": Result has a negative component')
	end)

	suite:case("rejects --pre outside bump and missing manifests", function(assert)
		const code, lines = runVersion({ action = "drop", pre = "rc.1" })
		assert.eq(code, 1)
		assert.strContains(lines[1], "--pre can only be used with 'version bump'")

		const missingCode, missingLines = runVersion({ action = "bump", manifest = "missing.pkg.luau" })
		assert.eq(missingCode, 1)
		assert.strContains(missingLines[1], "Manifest not found")
	end)
end)
