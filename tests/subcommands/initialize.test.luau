--[[
	lute test tests/subcommands/initialize.test.luau

	`pkgtool init` (src/subcommands/initialize.luau): the manifest template, license detection and that it runs setup
	(tests/subcommands/setup.test.luau covers setup itself), and that src/generated/typedefs.luau matches
	src/types/config/ (regenerate it with `lute run .lute/generateTypedefs.luau`). Run from the repository root.
]]

const fs = require("@std/fs")
const json = require("@std/json")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const initialize = require("../../src/subcommands/initialize")
const loader = require("../../src/core/loader")
const output = require("../../src/output")
const setup = require("../../src/subcommands/setup")
const typedefs = require("../../src/generated/typedefs")
const validate = require("../../src/core/validate")

const ROOT = path.format(path.join(path.format(system.tmpdir()), `pkgtool-init-test-{process.pid()}`))
const DIR = path.format(path.join(ROOT, "My Cool_Lib"))
const HOME = path.format(path.join(ROOT, "home"))
const SOURCE_TYPES = "src/types/config"

const function file(...: string): string
	return path.format(path.join(DIR, ...))
end

const function runInit(force: boolean?): (number, { string })
	const out, lines = output.capture()
	return initialize.run({ dir = DIR, force = force, home = HOME }, { out = out }), lines
end

const function readLuaurc(): any
	return json.deserialize(fs.readFileToString(file(".luaurc"))) :: any
end

-- Relative paths of the .luau files under `dir`
const function listFiles(dir: string, prefix: string, out: { string }): { string }
	for _, entry in fs.listDirectory(dir) do
		const relative = if prefix == "" then entry.name else `{prefix}/{entry.name}`
		if entry.type == "dir" then
			listFiles(`{dir}/{entry.name}`, relative, out)
		elseif string.sub(entry.name, -5) == ".luau" then
			table.insert(out, relative)
		end
	end
	return out
end

const function clean()
	if fs.exists(ROOT) then
		fs.removeDirectory(ROOT, { recursive = true })
	end
end

test.suite("generated typedefs", function(suite)
	suite:case("match src/types/config", function(assert)
		const files = listFiles(SOURCE_TYPES, "", {})
		local count = 0
		for _ in typedefs do
			count += 1
		end
		assert.eq(count, #files, "file count differs; run 'lute run .lute/generateTypedefs.luau'")

		for _, relative in files do
			assert.eq(
				typedefs[relative],
				fs.readFileToString(`{SOURCE_TYPES}/{relative}`),
				`{relative} differs; run 'lute run .lute/generateTypedefs.luau'`
			)
		end
	end)
end)

test.suite("init", function(suite)
	suite:beforeEach(function()
		clean()
		fs.createDirectory(DIR, { makeParents = true })
	end)

	suite:afterAll(clean)

	suite:case("names packages after the directory", function(assert)
		assert.eq(initialize.packageName("My Cool_Lib"), "my-cool-lib")
		assert.eq(initialize.packageName("--weird--"), "weird")
		assert.eq(initialize.packageName("!!!"), "my-package")
	end)

	suite:case("writes a valid manifest, types and .luaurc", function(assert)
		fs.writeStringToFile(file("LICENSE"), "MIT License\n\nCopyright (c) 2026")

		const code = runInit()
		assert.eq(code, 0)

		const manifest = loader.load(file("default.pkg.luau")) :: any
		assert.eq(manifest.name, "your-scope/my-cool-lib")
		assert.eq(manifest.license, "MIT")
		assert.eq(validate.validate(manifest).errors, {})

		const typesDir = setup.typesDirectory(HOME)
		for relative, contents in typedefs do
			assert.eq(fs.readFileToString(path.format(path.join(typesDir, setup.MODULE_NAME, relative))), contents)
		end

		const luaurc = readLuaurc()
		assert.eq(luaurc.languageMode, "strict")
		assert.eq(luaurc.aliases.pkgtool, setup.aliasFor(typesDir))
		assert.eq(fs.exists(file(".pkgtool")), false)
	end)

	suite:case("leaves out the license when none is recognised", function(assert)
		runInit()
		assert.eq((loader.load(file("default.pkg.luau")) :: any).license, nil)
	end)

	suite:case("keeps an existing manifest unless forced", function(assert)
		fs.writeStringToFile(file("default.pkg.luau"), "return {}")

		const _, lines = runInit()
		assert.eq(fs.readFileToString(file("default.pkg.luau")), "return {}")
		assert.strContains(lines[1], "already exists")

		runInit(true)
		assert.strContains(fs.readFileToString(file("default.pkg.luau")), "defineConfig")
	end)

	suite:case("passes the config file choice to setup", function(assert)
		const out = output.capture()
		const code = initialize.run({ dir = DIR, config = ".config.luau", home = HOME }, { out = out })
		assert.eq(code, 0)
		assert.eq(fs.exists(file(".luaurc")), false)
		assert.strContains(fs.readFileToString(file(".config.luau")), "pkgtool = ")
	end)

	suite:case("fails when .luaurc can't be updated", function(assert)
		fs.writeStringToFile(file(".luaurc"), "{ // comment\n}")
		const code = runInit()
		assert.eq(code, 1)
		assert.eq(fs.exists(file("default.pkg.luau")), true)
	end)
end)
