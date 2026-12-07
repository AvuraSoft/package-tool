--[[
	lute test tests/lib/configLuau.test.luau

	Aliases in .config.luau files (src/lib/configLuau.luau): reading them, replacing and inserting entries without
	touching the rest of the file, creating missing `luau`/`aliases` tables, following locals and casts, rejecting
	configs it can't edit, and new files that evaluate to the right table.
]]

const luau = require("@std/luau")
const test = require("@std/test")

const configLuau = require("../../src/lib/configLuau")

const NAME = "pkgtool"
const VALUE = "~/.pkgtool/typedefs/1.0.0"

--[[
	Sets the alias and fails the test with the error if it can't.
]]
const function set(assert: any, source: string, value: string?): string
	const updated, err = configLuau.setAlias(source, NAME, value or VALUE)
	assert.eq(err, nil)
	return updated :: string
end

--[[
	Runs config source the way Luau does and returns its `luau` table.
]]
const function evaluate(source: string): any
	const loaded = luau.load(luau.compile(source), "=.config.luau")
	return (loaded() :: any).luau
end

test.suite("configLuau findAlias", function(suite)
	suite:case("reads a string alias", function(assert)
		const lookup = configLuau.findAlias(`return \{ luau = \{ aliases = \{ {NAME} = "src/types" } } }`, NAME)
		assert.eq(lookup, { current = "src/types", literal = true })
	end)

	suite:case("reports a missing alias, aliases table or luau table as unset", function(assert)
		for _, source in
			{
				"return {}",
				"return { luau = {} }",
				'return { luau = { aliases = { other = "x" } } }',
			}
		do
			assert.eq(configLuau.findAlias(source, NAME), { current = nil, literal = false })
		end
	end)

	suite:case("reads bracketed keys, casts, parentheses and locals", function(assert)
		const source = [[
local paths = { types = "src/types" }
const aliases = { ["pkgtool"] = ("src/types" :: string) }
const config: any = { luau = { aliases = aliases } }
return (config :: any)
]]
		assert.eq(configLuau.findAlias(source, NAME), { current = "src/types", literal = true })
	end)

	suite:case("returns the source of a non-literal value", function(assert)
		const lookup = configLuau.findAlias(`return \{ luau = \{ aliases = \{ {NAME} = paths.types } } }`, NAME)
		assert.eq(lookup, { current = "paths.types", literal = false })
	end)

	suite:case("explains configs it can't read", function(assert)
		const cases = {
			{ "return {", "could not be parsed" },
			{ "local x = 1", "does not return a config table" },
			{ "return makeConfig()", "returns a call expression instead of a table constructor" },
			{ "return { luau = base }", "sets luau to a global expression instead of a table constructor" },
			{ "return { luau = { aliases = 1 } }", "sets luau.aliases to a number expression" },
		}
		for _, case in cases do
			const lookup, err = configLuau.findAlias(case[1], NAME)
			assert.eq(lookup, nil)
			assert.strContains(err :: string, case[2])
			assert.eq(configLuau.setAlias(case[1], NAME, VALUE), nil)
		end
	end)
end)

test.suite("configLuau listAliases", function(suite)
	suite:case("lists plain and bracketed keys, following locals", function(assert)
		const source = table.concat({
			'const shared = "./shared"',
			"return {",
			"\tluau = {",
			"\t\taliases = {",
			"\t\t\tShared = shared,",
			'\t\t\t["my-dep"] = "../Packages/dep",',
			'\t\t\tother = os.getenv("X"),',
			"\t\t},",
			"\t},",
			"}",
		}, "\n")

		assert.eq(configLuau.listAliases(source), {
			Shared = { current = "./shared", literal = true },
			["my-dep"] = { current = "../Packages/dep", literal = true },
			other = { current = 'os.getenv("X")', literal = false },
		})
	end)

	suite:case("returns no aliases when the tables are missing, and errors like findAlias", function(assert)
		assert.eq(configLuau.listAliases("return { luau = { languagemode = 'strict' } }"), {})
		assert.eq(configLuau.listAliases("return {}"), {})

		const aliases, err = configLuau.listAliases("return 1")
		assert.eq(aliases, nil)
		assert.strContains(err :: string, "instead of a table constructor")
	end)
end)

test.suite("configLuau setAlias", function(suite)
	suite:case("replaces an existing value and keeps everything else", function(assert)
		const source =
			`-- Project config\nreturn \{\n\tluau = \{\n\t\taliases = \{\n\t\t\t{NAME} = "old", -- types\n\t\t},\n\t},\n}\n`
		const expected =
			`-- Project config\nreturn \{\n\tluau = \{\n\t\taliases = \{\n\t\t\t{NAME} = "{VALUE}", -- types\n\t\t},\n\t},\n}\n`
		assert.eq(set(assert, source), expected)
	end)

	suite:case("replaces a non-literal value", function(assert)
		const source = `return \{ luau = \{ aliases = \{ ["{NAME}"] = paths.types :: string } } }`
		assert.eq(set(assert, source), `return \{ luau = \{ aliases = \{ ["{NAME}"] = "{VALUE}" } } }`)
	end)

	suite:case("adds an entry on its own line in a multi-line table", function(assert)
		const source =
			'-- Config\nreturn {\n\tluau = {\n\t\taliases = {\n\t\t\tpkgs = "Packages", -- deps\n\t\t},\n\t},\n}\n'
		assert.eq(
			set(assert, source),
			`-- Config\nreturn \{\n\tluau = \{\n\t\taliases = \{\n\t\t\tpkgs = "Packages", -- deps\n\t\t\t{NAME} = "{VALUE}",\n\t\t},\n\t},\n}\n`
		)
	end)

	suite:case("adds a separator after a last entry without one", function(assert)
		const source = 'return {\n  luau = {\n    aliases = {\n      pkgs = "Packages" -- deps\n    }\n  }\n}\n'
		assert.eq(
			set(assert, source),
			`return \{\n  luau = \{\n    aliases = \{\n      pkgs = "Packages", -- deps\n      {NAME} = "{VALUE}",\n    }\n  }\n}\n`
		)
	end)

	suite:case("adds an entry after the last one in a single-line table", function(assert)
		assert.eq(
			set(assert, 'return { luau = { aliases = { pkgs = "Packages" } } }'),
			`return \{ luau = \{ aliases = \{ pkgs = "Packages", {NAME} = "{VALUE}" } } }`
		)
		assert.eq(
			set(assert, 'return { luau = { aliases = { pkgs = "Packages"; } } }'),
			`return \{ luau = \{ aliases = \{ pkgs = "Packages"; {NAME} = "{VALUE}", } } }`
		)
		assert.eq(
			set(assert, "return { luau = { aliases = {} } }"),
			`return \{ luau = \{ aliases = \{ {NAME} = "{VALUE}" } } }`
		)
	end)

	suite:case("creates a missing aliases table", function(assert)
		const source = 'return {\n\tluau = {\n\t\tlanguagemode = "strict",\n\t},\n}\n'
		assert.eq(
			set(assert, source),
			`return \{\n\tluau = \{\n\t\tlanguagemode = "strict",\n\t\taliases = \{\n\t\t\t{NAME} = "{VALUE}",\n\t\t},\n\t},\n}\n`
		)
	end)

	suite:case("creates a missing luau table", function(assert)
		assert.eq(
			set(assert, "return {\n}\n"),
			`return \{\n\tluau = \{\n\t\taliases = \{\n\t\t\t{NAME} = "{VALUE}",\n\t\t},\n\t},\n}\n`
		)
		assert.eq(set(assert, "return {}"), `return \{ luau = \{ aliases = \{ {NAME} = "{VALUE}" } } }`)
	end)

	suite:case("edits the table a local declares", function(assert)
		const source = 'const aliases = { pkgs = "Packages" }\n\nreturn { luau = { aliases = aliases } }\n'
		assert.eq(
			set(assert, source),
			`const aliases = \{ pkgs = "Packages", {NAME} = "{VALUE}" }\n\nreturn \{ luau = \{ aliases = aliases } }\n`
		)
	end)

	suite:case("keeps CRLF line endings", function(assert)
		const source = "return {\r\n\tluau = {\r\n\t\taliases = {\r\n\t\t},\r\n\t},\r\n}\r\n"
		assert.eq(
			set(assert, source),
			`return \{\r\n\tluau = \{\r\n\t\taliases = \{\r\n\t\t\t{NAME} = "{VALUE}",\r\n\t\t},\r\n\t},\r\n}\r\n`
		)
	end)

	suite:case("finds columns after multi-byte characters", function(assert)
		const source = 'return { luau = { aliases = { ["é"] = "é" } } }'
		assert.eq(set(assert, source), `return \{ luau = \{ aliases = \{ ["é"] = "é", {NAME} = "{VALUE}" } } }`)
	end)

	suite:case("escapes the value", function(assert)
		const value = 'C:\\Users\\a "b"'
		const updated = set(assert, "return {}", value)
		assert.eq(evaluate(updated).aliases[NAME], value)
		assert.eq(configLuau.findAlias(updated, NAME), { current = 'C:\\\\Users\\\\a \\"b\\"', literal = true })
	end)

	suite:case("produces configs that still evaluate", function(assert)
		for _, source in
			{
				"return {}",
				"return {\n}\n",
				'return { luau = { languagemode = "strict" } }',
				'return {\n\tluau = {\n\t\taliases = {\n\t\t\tpkgs = "Packages"\n\t\t}\n\t}\n}\n',
			}
		do
			assert.eq(evaluate(set(assert, source)).aliases[NAME], VALUE)
		end
	end)
end)

test.suite("configLuau create", function(suite)
	suite:case("writes a config that evaluates to the settings", function(assert)
		const source = configLuau.create({ languagemode = "strict", aliases = { [NAME] = VALUE, ["my-alias"] = "x" } })
		assert.eq(
			source,
			`return \{\n\tluau = \{\n\t\tlanguagemode = "strict",\n\t\taliases = \{\n\t\t\t["my-alias"] = "x",\n\t\t\t{NAME} = "{VALUE}",\n\t\t},\n\t},\n}\n`
		)
		assert.eq(evaluate(source), { languagemode = "strict", aliases = { [NAME] = VALUE, ["my-alias"] = "x" } })
		assert.eq(configLuau.findAlias(source, NAME), { current = VALUE, literal = true })
	end)
end)
