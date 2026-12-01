--[[
	lute test tests/lib/glob.test.luau

	Glob matching (src/lib/glob.luau) with the rules Wally's `include` and `exclude` use: `*` crossing '/', `**/`
	matching no directories, `?`, character classes and brace alternatives.
]]

const test = require("@std/test")

const glob = require("../../src/lib/glob")

test.suite("glob", function(suite)
	suite:case("matches literals whole", function(assert)
		assert.eq(glob.matches("wally.toml", "wally.toml"), true)
		assert.eq(glob.matches("wally.toml", "src/wally.toml"), false)
		assert.eq(glob.matches("src", "src/init.luau"), false)
	end)

	suite:case("lets * and ** cross directories", function(assert)
		assert.eq(glob.matches("*", "src/util/init.luau"), true)
		assert.eq(glob.matches("src/*", "src/util/init.luau"), true)
		assert.eq(glob.matches("src/**", "src/util/init.luau"), true)
		assert.eq(glob.matches("*.toml", "wally.toml"), true)
		assert.eq(glob.matches("*.toml", "wally.lock"), false)
		assert.eq(glob.matches("src/*", "src"), false)
	end)

	suite:case("lets **/ match no directories", function(assert)
		assert.eq(glob.matches("**/wally.toml", "wally.toml"), true)
		assert.eq(glob.matches("**/wally.toml", "a/b/wally.toml"), true)
		assert.eq(glob.matches("**/a/**/b", "a/b"), true)
		assert.eq(glob.matches("**/a/**/b", "x/a/y/z/b"), true)
		assert.eq(glob.matches("**/a/**/b", "x/ab"), false)
	end)

	suite:case("supports ?, classes and braces", function(assert)
		assert.eq(glob.matches("?.luau", "a.luau"), true)
		assert.eq(glob.matches("?.luau", "ab.luau"), false)
		assert.eq(glob.matches("[a-c].luau", "b.luau"), true)
		assert.eq(glob.matches("[!a-c].luau", "b.luau"), false)
		assert.eq(glob.matches("[!a-c].luau", "d.luau"), true)
		assert.eq(glob.matches("*.{toml,json}", "forest.json"), true)
		assert.eq(glob.matches("*.{toml,json}", "init.luau"), false)
		assert.eq(glob.matches("{a,{b,c}}", "c"), true)
	end)

	suite:case("treats Lua pattern characters literally", function(assert)
		assert.eq(glob.matches("a%b.(x)", "a%b.(x)"), true)
		assert.eq(glob.matches("a.b", "axb"), false)
		assert.eq(glob.matches("{unclosed", "{unclosed"), true)
	end)

	suite:case("matchesAny handles nil and lists", function(assert)
		assert.eq(glob.matchesAny(nil, "x"), false)
		assert.eq(glob.matchesAny({ "a", "*.toml" }, "wally.toml"), true)
	end)
end)
