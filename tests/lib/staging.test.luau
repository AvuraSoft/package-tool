--[[
	lute test tests/lib/staging.test.luau

	Temporary manifest files (src/lib/staging.luau): originals are backed up outside the project and restored on
	success, on error and when called twice, leftover backups are found and restored, and emptied backup directories
	are removed. Works in a scratch directory
	under the system temp directory.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const staging = require("../../src/lib/staging")

const DIR = path.format(path.join(path.format(system.tmpdir()), `pkgtool-staging-test-{process.pid()}`))
const BACKUP_DIR = staging.backupDirectory(DIR)

const function file(name: string): string
	return path.format(path.join(DIR, name))
end

const function backup(name: string): string
	return path.format(path.join(BACKUP_DIR, name))
end

const function readPath(filePath: string): string?
	return if fs.exists(filePath) then fs.readFileToString(filePath) else nil
end

const function read(name: string): string?
	return readPath(file(name))
end

const function clean()
	for _, dir in { DIR, BACKUP_DIR } do
		if fs.exists(dir) then
			fs.removeDirectory(dir, { recursive = true })
		end
	end
end

test.suite("staging", function(suite)
	suite:beforeEach(function()
		clean()
		fs.createDirectory(DIR, { makeParents = true })
	end)

	suite:afterAll(clean)

	suite:case("keeps backups outside the project directory", function(assert)
		assert.eq(string.find(BACKUP_DIR, DIR, 1, true), nil)
		assert.strContains(BACKUP_DIR, "pkgtool-backups")
	end)

	suite:case("writes a new file and removes it on restore", function(assert)
		const staged = staging.stage(DIR, "wally.toml", "generated")
		assert.eq(read("wally.toml"), "generated")
		assert.eq(staged.backupPath, nil)

		staging.restore(staged)
		assert.eq(read("wally.toml"), nil)
	end)

	suite:case("backs up and restores an existing file", function(assert)
		fs.writeStringToFile(file("wally.toml"), "original")

		const staged = staging.stage(DIR, "wally.toml", "generated")
		assert.eq(read("wally.toml"), "generated")
		assert.eq(readPath(backup("wally.toml")), "original")
		assert.eq(fs.listDirectory(DIR), { { name = "wally.toml", type = "file" } })

		staging.restore(staged)
		staging.restore(staged)
		assert.eq(read("wally.toml"), "original")
		assert.eq(readPath(backup("wally.toml")), nil)
	end)

	suite:case("removes the backup directory once it is empty", function(assert)
		fs.writeStringToFile(file("wally.toml"), "original")
		fs.writeStringToFile(file("pesde.toml"), "original pesde")

		const wally = staging.stage(DIR, "wally.toml", "generated")
		const pesde = staging.stage(DIR, "pesde.toml", "generated")
		staging.restore(wally)
		-- Still holds the pesde.toml backup
		assert.eq(fs.exists(BACKUP_DIR), true)

		staging.restore(pesde)
		assert.eq(fs.exists(BACKUP_DIR), false)
	end)

	suite:case("withManifest returns the callback result and restores", function(assert)
		fs.writeStringToFile(file("pesde.toml"), "original")

		const seen = staging.withManifest(DIR, "pesde.toml", "generated", function()
			return read("pesde.toml")
		end)
		assert.eq(seen, "generated")
		assert.eq(read("pesde.toml"), "original")
	end)

	suite:case("withManifest restores and re-raises on error", function(assert)
		fs.writeStringToFile(file("ember.toml"), "original")

		assert.throwsWith("publish failed", function()
			staging.withManifest(DIR, "ember.toml", "generated", function(): boolean
				error("publish failed", 0)
			end)
		end)
		assert.eq(read("ember.toml"), "original")
		assert.eq(readPath(backup("ember.toml")), nil)
	end)

	suite:case("refuses to overwrite a leftover backup", function(assert)
		fs.writeStringToFile(file("forest.json"), "current")
		fs.createDirectory(BACKUP_DIR, { makeParents = true })
		fs.writeStringToFile(backup("forest.json"), "older original")

		const ok, err = pcall(staging.stage, DIR, "forest.json", "generated")
		assert.eq(ok, false)
		assert.strContains(tostring(err), "a backup of forest.json from an earlier run exists")
		assert.eq(read("forest.json"), "current")
		assert.eq(readPath(backup("forest.json")), "older original")
	end)

	suite:case("finds and restores leftover backups", function(assert)
		assert.eq(staging.findStaleBackups(DIR), {})

		fs.writeStringToFile(file("wally.toml"), "generated")
		fs.createDirectory(BACKUP_DIR, { makeParents = true })
		fs.writeStringToFile(backup("wally.toml"), "original")
		fs.writeStringToFile(backup("pesde.toml"), "original pesde")

		assert.eq(staging.findStaleBackups(DIR), { "pesde.toml", "wally.toml" })

		staging.restoreStale(DIR, "wally.toml")
		staging.restoreStale(DIR, "pesde.toml")
		assert.eq(read("wally.toml"), "original")
		assert.eq(read("pesde.toml"), "original pesde")
		assert.eq(staging.findStaleBackups(DIR), {})
		assert.eq(fs.exists(BACKUP_DIR), false)
	end)
end)
