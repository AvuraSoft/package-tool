--[[
	lute test tests/core/licenses.test.luau

	The runtime license list (src/core/licenses.luau) matches the `License` type, and SPDX expressions are split into
	identifiers correctly.
]]

const fs = require("@std/fs")
const test = require("@std/test")

const licenses = require("../../src/core/licenses")

const TYPE_FILE = "src/types/config/validateTypes/licenses.luau"

test.suite("licenses", function(suite)
	suite:case("runtime list matches the License type", function(assert)
		const fromType: { string } = {}
		for id in string.gmatch(fs.readFileToString(TYPE_FILE), '|%s*"([^"]+)"') do
			table.insert(fromType, id)
		end

		const runtime = table.clone(licenses.KNOWN)
		table.sort(fromType)
		table.sort(runtime)
		assert.eq(runtime, fromType)
	end)

	suite:case("accepts known identifiers and expressions", function(assert)
		assert.eq(licenses.unknownIdentifiers("MIT"), {})
		assert.eq(licenses.unknownIdentifiers("MIT OR Apache-2.0"), {})
		assert.eq(licenses.unknownIdentifiers("(MIT AND ISC)"), {})
		assert.eq(licenses.unknownIdentifiers("SEE LICENSE IN LICENSE.txt"), {})
	end)

	suite:case("reports unknown identifiers", function(assert)
		assert.eq(licenses.unknownIdentifiers("MTI"), { "MTI" })
		assert.eq(licenses.unknownIdentifiers("MIT OR Apache2"), { "Apache2" })
	end)
end)
