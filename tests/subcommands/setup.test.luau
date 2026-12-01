--[[
	lute test tests/subcommands/setup.test.luau

	`pkgtool setup` (src/subcommands/setup.luau): installing the type definitions per version, `~/` alias paths, and
	alias handling in .luaurc and .config.luau (creating, merging, upgrading pkgtool's own aliases, keeping others
	unless forced, unparsable files, refusing a directory with both). Works in a scratch directory under the system
	temp directory.
]]

const fs = require("@std/fs")
const json = require("@std/json")
const luau = require("@std/luau")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const meta = require("../../src/meta")
const output = require("../../src/output")
const setup = require("../../src/subcommands/setup")
const typedefs = require("../../src/generated/typedefs")

const ROOT = path.format(path.join(path.format(system.tmpdir()), `pkgtool-setup-test-{process.pid()}`))
const PROJECT = path.format(path.join(ROOT, "project"))
const HOME = path.format(path.join(ROOT, "home"))
const TYPES_DIR = setup.typesDirectory(HOME)
const ALIAS = setup.aliasFor(TYPES_DIR)

const function file(...: string): string
	return path.format(path.join(PROJECT, ...))
end

const function runSetup(force: boolean?, config: setup.ConfigFile?): (number, string)
	const out, lines = output.capture()
	const code = setup.run({ dir = PROJECT, force = force, config = config, home = HOME }, { out = out })
	return code, table.concat(lines, "\n")
end

--[[
	Runs the project's .config.luau the way Luau does and returns its `luau` table.
]]
const function evaluateConfigLuau(): any
	const source = fs.readFileToString(file(".config.luau"))
	return (luau.load(luau.compile(source), "=.config.luau")() :: any).luau
end

const function readAlias(): string?
	const decoded = json.deserialize(fs.readFileToString(file(".luaurc"))) :: any
	return decoded.aliases.pkgtool
end

const function clean()
	if fs.exists(ROOT) then
		fs.removeDirectory(ROOT, { recursive = true })
	end
end

test.suite("setup paths", function(suite)
	suite:case("installs per version", function(assert)
		assert.eq(TYPES_DIR, path.format(path.join(HOME, "typedefs", meta.TOOL_VERSION)))
	end)

	suite:case("writes paths inside the home directory with ~/", function(assert)
		const home = path.format(process.homedir())
		assert.eq(setup.aliasFor(path.format(path.join(home, ".pkgtool", "typedefs"))), "~/.pkgtool/typedefs")

		const outside = setup.aliasFor(path.format(path.join(path.format(path.dirname(home)), "elsewhere")))
		assert.eq(string.sub(outside, 1, 2) == "~/", false)
		assert.eq(string.find(outside, "\\", 1, true), nil)
	end)

	suite:case("recognises aliases it wrote", function(assert)
		assert.eq(setup.isManagedAlias("~/.pkgtool/typedefs/0.1.0"), true)
		assert.eq(setup.isManagedAlias("~/.pkgtool/typedefs/0.1.0/"), true)
		assert.eq(setup.isManagedAlias("C:\\Users\\me\\.pkgtool\\typedefs\\0.2.0-rc.1"), true)
		assert.eq(setup.isManagedAlias("~/.pkgtool/typedefs/0.1.0/config"), false)
		assert.eq(setup.isManagedAlias("src/types"), false)
	end)
end)

test.suite("setup", function(suite)
	suite:beforeEach(function()
		clean()
		fs.createDirectory(PROJECT, { makeParents = true })
	end)

	suite:afterAll(clean)

	suite:case("installs the type definitions and creates .luaurc", function(assert)
		const code = runSetup()
		assert.eq(code, 0)

		for relative, contents in typedefs do
			assert.eq(fs.readFileToString(path.format(path.join(TYPES_DIR, setup.MODULE_NAME, relative))), contents)
		end

		const decoded = json.deserialize(fs.readFileToString(file(".luaurc"))) :: any
		assert.eq(decoded.languageMode, "strict")
		assert.eq(decoded.aliases.pkgtool, ALIAS)
	end)

	suite:case("replaces outdated files of the same version", function(assert)
		const stale = path.format(path.join(TYPES_DIR, "old.luau"))
		fs.createDirectory(TYPES_DIR, { makeParents = true })
		fs.writeStringToFile(stale, "return nil")

		runSetup()
		assert.eq(fs.exists(stale), false)
	end)

	suite:case("is idempotent", function(assert)
		runSetup()
		const before = fs.readFileToString(file(".luaurc"))
		const code, text = runSetup()
		assert.eq(code, 0)
		assert.eq(fs.readFileToString(file(".luaurc")), before)
		assert.strContains(text, "already points")
	end)

	suite:case("merges the alias into an existing .luaurc", function(assert)
		fs.writeStringToFile(file(".luaurc"), '{ "languageMode": "nonstrict", "aliases": { "pkgs": "Packages" } }')

		assert.eq(runSetup(), 0)
		const decoded = json.deserialize(fs.readFileToString(file(".luaurc"))) :: any
		assert.eq(decoded.languageMode, "nonstrict")
		assert.eq(decoded.aliases.pkgs, "Packages")
		assert.eq(decoded.aliases.pkgtool, ALIAS)
	end)

	suite:case("moves pkgtool's aliases from other versions", function(assert)
		for _, old in { "~/.pkgtool/typedefs/0.0.1", "C:/Users/me/.pkgtool/typedefs/0.0.1" } do
			fs.writeStringToFile(file(".luaurc"), `\{ "aliases": \{ "pkgtool": "{old}" } }`)
			const _, text = runSetup()
			assert.eq(readAlias(), ALIAS)
			assert.strContains(text, `from {old}`)
		end
	end)

	suite:case("keeps a different alias unless forced", function(assert)
		fs.writeStringToFile(file(".luaurc"), '{ "aliases": { "pkgtool": "elsewhere" } }')

		const _, text = runSetup()
		assert.eq(readAlias(), "elsewhere")
		assert.strContains(text, 'already maps "pkgtool" to "elsewhere"')

		runSetup(true)
		assert.eq(readAlias(), ALIAS)
	end)

	suite:case("fails without touching a .luaurc it cannot parse", function(assert)
		fs.writeStringToFile(file(".luaurc"), "{ // comment\n}")

		const code, text = runSetup()
		assert.eq(code, 1)
		assert.eq(fs.readFileToString(file(".luaurc")), "{ // comment\n}")
		assert.strContains(text, "could not be parsed as JSON")
	end)

	suite:case("creates .config.luau when asked", function(assert)
		const code, text = runSetup(false, ".config.luau")
		assert.eq(code, 0)
		assert.eq(fs.exists(file(".luaurc")), false)
		assert.strContains(text, "Created .config.luau")

		const config = evaluateConfigLuau()
		assert.eq(config.languagemode, "strict")
		assert.eq(config.aliases.pkgtool, ALIAS)

		const before = fs.readFileToString(file(".config.luau"))
		const _, again = runSetup()
		assert.eq(fs.readFileToString(file(".config.luau")), before)
		assert.strContains(again, ".config.luau already points")
	end)

	suite:case("adds the alias to an existing .config.luau and keeps the rest", function(assert)
		fs.writeStringToFile(
			file(".config.luau"),
			'-- Project settings\nreturn {\n\tluau = {\n\t\tlanguagemode = "nonstrict",\n\t\taliases = {\n\t\t\tpkgs = "Packages",\n\t\t},\n\t},\n}\n'
		)

		assert.eq(runSetup(), 0)
		assert.eq(fs.exists(file(".luaurc")), false)
		assert.eq(
			fs.readFileToString(file(".config.luau")),
			`-- Project settings\nreturn \{\n\tluau = \{\n\t\tlanguagemode = "nonstrict",\n\t\taliases = \{\n\t\t\tpkgs = "Packages",\n\t\t\tpkgtool = "{ALIAS}",\n\t\t},\n\t},\n}\n`
		)
	end)

	suite:case("prefers an existing config over the requested one", function(assert)
		fs.writeStringToFile(file(".luaurc"), "{}")
		const _, text = runSetup(false, ".config.luau")
		assert.eq(fs.exists(file(".config.luau")), false)
		assert.eq(readAlias(), ALIAS)
		assert.strContains(text, "Using the existing .luaurc instead of creating .config.luau")
	end)

	suite:case("moves pkgtool's alias and keeps others unless forced in .config.luau", function(assert)
		fs.writeStringToFile(
			file(".config.luau"),
			'return { luau = { aliases = { pkgtool = "~/.pkgtool/typedefs/0.0.1" } } }'
		)
		const _, moved = runSetup()
		assert.eq(evaluateConfigLuau().aliases.pkgtool, ALIAS)
		assert.strContains(moved, "from ~/.pkgtool/typedefs/0.0.1")

		fs.writeStringToFile(file(".config.luau"), "return { luau = { aliases = { pkgtool = elsewhere } } }")
		const _, kept = runSetup()
		assert.strContains(kept, 'already maps "pkgtool" to elsewhere,')
		assert.eq(fs.readFileToString(file(".config.luau")), "return { luau = { aliases = { pkgtool = elsewhere } } }")

		runSetup(true)
		assert.eq(evaluateConfigLuau().aliases.pkgtool, ALIAS)
	end)

	suite:case("fails without touching a .config.luau it cannot edit", function(assert)
		for _, case in { { "return {", "could not be parsed" }, { "return makeConfig()", "call expression" } } do
			fs.writeStringToFile(file(".config.luau"), case[1])

			const code, text = runSetup()
			assert.eq(code, 1)
			assert.eq(fs.readFileToString(file(".config.luau")), case[1])
			assert.strContains(text, case[2])
			assert.strContains(text, `add pkgtool = "{ALIAS}" to luau.aliases yourself`)
		end
	end)

	suite:case("refuses a project with both .luaurc and .config.luau", function(assert)
		fs.writeStringToFile(file(".luaurc"), "{}")
		fs.writeStringToFile(file(".config.luau"), "return {}")

		const code, text = runSetup()
		assert.eq(code, 1)
		assert.strContains(text, "Both .luaurc and .config.luau exist")
		assert.eq(fs.readFileToString(file(".luaurc")), "{}")
		assert.eq(fs.readFileToString(file(".config.luau")), "return {}")
	end)
end)
