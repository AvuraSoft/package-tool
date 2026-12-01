--[[
	lute test tests/core/versionFields.test.luau

	Finding and rewriting version fields in manifest source (src/core/versionFields.luau): comments, formatting and
	quote styles are kept, section overrides are found, and unsupported values are reported.
]]

const test = require("@std/test")

const versionFields = require("../../src/core/versionFields")

const SOURCE = [[
const defineConfig: typeof(require("@pkgtool/config")) = function(a) return a end

-- The manifest
return defineConfig({
	name = "averis/my-lib",
	version = "1.0.0", -- release version
	description = "version = '9.9.9' in a string is not a field",
	wally = { version = ('0.9.0' :: any), realm = "shared" },
	pesde = { target = { environment = "luau" } },
	forest = { platform = "roblox", dependencies = { ["a/b"] = { version = "^1" } } },
})
]]

test.suite("versionFields", function(suite)
	suite:case("finds the base version and section overrides only", function(assert)
		const fields, errors = versionFields.find(SOURCE)
		assert.eq(errors, {})
		assert.eq(#fields, 2)
		assert.eq(fields[1].path, "version")
		assert.eq(fields[1].value, "1.0.0")
		assert.eq(fields[2].path, "wally.version")
		assert.eq(fields[2].value, "0.9.0")
	end)

	suite:case("rewrites versions and keeps everything else", function(assert)
		const result, changes, errors = versionFields.rewrite(SOURCE, function(field)
			return if field.path == "version" then "1.1.0" else "0.9.1"
		end)
		assert.eq(errors, {})
		assert.eq(changes, {
			{ path = "version", from = "1.0.0", to = "1.1.0" },
			{ path = "wally.version", from = "0.9.0", to = "0.9.1" },
		})

		const expected = string.gsub(SOURCE, '"1%.0%.0", %-%- release', '"1.1.0", -- release')
		const expectedFull = string.gsub(expected, "'0%.9%.0'", "'0.9.1'")
		assert.eq(result, expectedFull)
	end)

	suite:case("leaves fields alone when update returns nil", function(assert)
		const result, changes = versionFields.rewrite(SOURCE, function(field)
			return if field.path == "wally.version" then "0.9.5" else nil
		end)
		assert.eq(#changes, 1)
		assert.strContains(result, 'version = "1.0.0"')
		assert.strContains(result, "'0.9.5'")
	end)

	suite:case("returns the source unchanged when nothing changes", function(assert)
		const result, changes = versionFields.rewrite(SOURCE, function(field)
			return field.value
		end)
		assert.eq(result, SOURCE)
		assert.eq(changes, {})
	end)

	suite:case("reports versions that are not string literals", function(assert)
		const _, errors = versionFields.find('return { name = "a/b", version = getVersion() }')
		assert.strContains(errors[1], 'Property "version" must be a string literal to be rewritten')

		const _, interpErrors = versionFields.find('return { name = "a/b", version = `1.{minor}.0` }')
		assert.strContains(interpErrors[1], 'Property "version" must be')
	end)

	suite:case("reports a missing manifest table or a parse error", function(assert)
		const _, errors = versionFields.find("return { version = '1.0.0' }")
		assert.strContains(errors[1], "No manifest table with 'name' and 'version' fields was found")

		const _, parseErrors = versionFields.find("return {")
		assert.strContains(parseErrors[1], "could not be parsed")
	end)
end)
