--[[
	lute test tests/lib/toml.test.luau

	TOML serialization (src/lib/toml.luau): exact output, key order, section depth, escaping, numbers, errors, and
	round trips through the bundled parser.
]]

const test = require("@std/test")

const toml = require("../../src/lib/toml")

test.suite("toml.serialize", function(suite)
	suite:case("writes root values, then sections", function(assert)
		const text = toml.serialize({
			name = "acme/foo",
			package = { version = "1.0.0", authors = { "Jane", "John" }, private = false },
			dependencies = { Promise = "evaera/promise@4.0.0" },
		})
		assert.eq(
			text,
			'name = "acme/foo"\n\n'
				.. "[dependencies]\n"
				.. 'Promise = "evaera/promise@4.0.0"\n\n'
				.. "[package]\n"
				.. 'authors = ["Jane", "John"]\n'
				.. "private = false\n"
				.. 'version = "1.0.0"\n'
		)
	end)

	suite:case("orders keys by path, then alphabetically", function(assert)
		const text = toml.serialize({
			package = { version = "1.0.0", name = "acme/foo", license = "MIT", authors = {} },
			dependencies = { b = { version = "^1", name = "x/b" }, a = { name = "x/a", version = "^2" } },
		}, {
			keyOrder = {
				[""] = { "package", "dependencies" },
				package = { "name", "version" },
				["dependencies.*"] = { "name", "version" },
			},
		})
		assert.eq(
			text,
			"[package]\n"
				.. 'name = "acme/foo"\n'
				.. 'version = "1.0.0"\n'
				.. "authors = []\n"
				.. 'license = "MIT"\n\n'
				.. "[dependencies]\n"
				.. 'a = { name = "x/a", version = "^2" }\n'
				.. 'b = { name = "x/b", version = "^1" }\n'
		)
	end)

	suite:case("writes deeper tables inline by default", function(assert)
		const text = toml.serialize({ target = { environment = "luau", scripts = { build = "build.luau" } } })
		assert.eq(text, '[target]\nenvironment = "luau"\nscripts = { build = "build.luau" }\n')
	end)

	suite:case("writes nested sections up to sectionDepth", function(assert)
		const text = toml.serialize(
			{ target = { environment = "luau", scripts = { build = "build.luau" } } },
			{ sectionDepth = 2 }
		)
		assert.eq(text, '[target]\nenvironment = "luau"\n\n[target.scripts]\nbuild = "build.luau"\n')
	end)

	suite:case("writes arrays of tables as [[section]] headers, ordered by the array's path", function(assert)
		const text = toml.serialize({
			target = {
				{ main = "a", environment = "roblox" },
				{},
				{ environment = "lune", requires = { lune = "^1" } },
			},
			rules = { { "nested" } },
		}, { keyOrder = { target = { "environment", "main" } } })
		assert.eq(
			text,
			'rules = [["nested"]]\n\n'
				.. "[[target]]\n"
				.. 'environment = "roblox"\n'
				.. 'main = "a"\n\n'
				.. "[[target]]\n\n"
				.. "[[target]]\n"
				.. 'environment = "lune"\n'
				.. 'requires = { lune = "^1" }\n'
		)
		assert.eq(#(toml.deserialize(text).target :: { any }), 3)
	end)

	suite:case("writes arrays of tables inline below sectionDepth", function(assert)
		const text = toml.serialize({ highlight = { rules = { { type = "keyword" } } } })
		assert.eq(text, '[highlight]\nrules = [{ type = "keyword" }]\n')
	end)

	suite:case("omits empty sections and documents", function(assert)
		assert.eq(toml.serialize({}), "")
		assert.eq(toml.serialize({ dependencies = {}, name = "x" }), 'dependencies = []\nname = "x"\n')
		assert.eq(toml.serialize({ dependencies = { a = {} } }), "[dependencies]\na = []\n")
	end)

	suite:case("quotes keys that are not bare", function(assert)
		assert.eq(
			toml.serialize({ ["forest/signal"] = "^2", ["server-dependencies"] = "x", ["a b"] = 1 }),
			'"a b" = 1\n"forest/signal" = "^2"\nserver-dependencies = "x"\n'
		)
	end)

	suite:case("escapes strings", function(assert)
		assert.eq(
			toml.serialize({ s = 'quote " backslash \\ newline \n tab \t bell \a' }),
			's = "quote \\" backslash \\\\ newline \\n tab \\t bell \\u0007"\n'
		)
	end)

	suite:case("formats numbers", function(assert)
		assert.eq(
			toml.serialize({ a = 1, b = -3, c = 0.5, d = 1e20, e = math.huge, f = -math.huge, g = 0 / 0, h = 0.1 }),
			"a = 1\nb = -3\nc = 0.5\nd = 1e+20\ne = inf\nf = -inf\ng = nan\nh = 0.1\n"
		)
	end)

	suite:case("errors on values TOML cannot represent", function(assert)
		assert.throwsWith('toml: cannot serialize function at "f"', toml.serialize, { f = print })
		assert.throwsWith('toml: key 1 at "t" must be a string', toml.serialize, { t = { [1] = "a", [3] = "b" } })
	end)
end)

test.suite("toml round trip", function(suite)
	suite:case("parses what it serializes", function(assert)
		const document = {
			name = "acme/my_lib",
			version = "1.2.0-rc.1",
			private = false,
			includes = { "src/**/*.luau", "LICENSE" },
			target = { environment = "roblox", lib = "src/init.luau", build_files = { "src" } },
			wally_indices = { default = "https://github.com/UpliftGames/wally-index" },
			dependencies = {
				promise = { wally = "evaera/promise", version = "^4.0.0" },
				git = { repo = "acme/packages", rev = "aeff6", path = "foo" },
			},
			engines = { lune = "^0.8.9" },
			weird = { ["key with spaces"] = 'v "q" \\ \n', numbers = { 1, 2.5, -7 } },
		}

		assert.eq(toml.deserialize(toml.serialize(document)), document)
		assert.eq(toml.deserialize(toml.serialize(document, { sectionDepth = 3 })), document)
	end)

	suite:case("parses the Wally README sample manifest", function(assert)
		const fs = require("@std/fs")
		const parsed = toml.deserialize(fs.readFileToString("tests/fixtures/wally-sample.toml")) :: any
		assert.eq(parsed.package.name, "lpghatguy/asink")
		assert.eq(parsed.dependencies.Roact, "roblox/roact@1.2.0")
	end)
end)
