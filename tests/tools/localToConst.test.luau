--[[
	lute test tests/tools/localToConst.test.luau

	The `local` to `const` migration (.lute/transforms/localToConst.luau): which declarations are converted, and that
	`const function` and `export function` are left alone.
]]

const test = require("@std/test")

const localToConst = require("../../.lute/transforms/localToConst")

test.suite("localToConst", function(suite)
	suite:case("converts locals that are never reassigned", function(assert)
		const result, count = localToConst.convertSource("local x = 1\nlocal function f() end\n")
		assert.eq(result, "const x = 1\nconst function f() end\n")
		assert.eq(count, 2)
	end)

	suite:case("leaves reassigned and uninitialized locals alone", function(assert)
		const source = "local x = 1\nx = 2\nlocal function f() end\nf = nil\nlocal y\nlocal a, b = 1\n"
		const result, count = localToConst.convertSource(source)
		assert.eq(result, source)
		assert.eq(count, 0)
	end)

	suite:case("leaves const and export functions alone", function(assert)
		const source = "const function f() end\nexport function g() end\n"
		const result, count = localToConst.convertSource(source)
		assert.eq(result, source)
		assert.eq(count, 0)
	end)
end)
