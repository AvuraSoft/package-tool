--[[
	lute test tests/lib/orderedJson.test.luau

	Ordered, pretty-printed JSON (src/lib/orderedJson.luau): exact output, key order, escaping, errors and round trips
	through @std/json.
]]

const json = require("@std/json")
const test = require("@std/test")

const orderedJson = require("../../src/lib/orderedJson")

-- `@std/json` tags decoded objects with a userdata key, drop it so tables compare by content
const function plain(value: any): any
	if type(value) ~= "table" then
		return value
	end

	const out = {}
	for key, child in value do
		if type(key) == "string" or type(key) == "number" then
			out[key] = plain(child)
		end
	end
	return out
end

test.suite("orderedJson", function(suite)
	suite:case("writes keys in the given order, then alphabetically", function(assert)
		const text = orderedJson.serialize({ version = "1.0.0", zeta = true, name = "foo", alpha = 1 }, {
			[""] = { "name", "version" },
		})
		assert.eq(text, '{\n  "name": "foo",\n  "version": "1.0.0",\n  "alpha": 1,\n  "zeta": true\n}\n')
	end)

	suite:case("indents nested objects and arrays", function(assert)
		const text = orderedJson.serialize({ deps = { ["a/b"] = { version = "^1", alias = "b" } }, list = { 1, 2 } }, {
			["deps.*"] = { "version", "alias" },
		})
		assert.eq(
			text,
			'{\n  "deps": {\n    "a/b": {\n      "version": "^1",\n      "alias": "b"\n    }\n  },\n'
				.. '  "list": [\n    1,\n    2\n  ]\n}\n'
		)
	end)

	suite:case("writes empty tables as objects", function(assert)
		assert.eq(orderedJson.serialize({ dependencies = {} }), '{\n  "dependencies": {}\n}\n')
	end)

	suite:case("escapes strings", function(assert)
		assert.eq(orderedJson.serialize({ s = 'q " b \\ n \n c \a' }), '{\n  "s": "q \\" b \\\\ n \\n c \\u0007"\n}\n')
	end)

	suite:case("errors on values JSON cannot represent", function(assert)
		assert.throwsWith('orderedJson: cannot serialize function at "f"', orderedJson.serialize, { f = print })
		assert.throwsWith('orderedJson: cannot serialize inf at "n"', orderedJson.serialize, { n = math.huge })
	end)

	suite:case("round trips through @std/json", function(assert)
		const value = { author = "averis", n = 1.5, flag = false, deps = { ["x/y"] = "^2" }, list = { "a", "b" } }
		assert.eq(plain(json.deserialize(orderedJson.serialize(value))), value)
	end)
end)
