--[[
	lute test tests/core/resolve.test.luau

	Merging base fields into manager sections (src/core/resolve.luau).
]]

const test = require("@std/test")

const resolve = require("../../src/core/resolve")

const BASE = table.freeze({
	name = "averis/my-lib",
	version = "1.2.0",
	description = "A library",
	license = "MIT",
	authors = { "averlyst" },
	repository = "https://github.com/averis/my-lib",
})

const function manifest(sections: { [string]: any }): { [string]: any }
	const m = table.clone(BASE) :: { [string]: any }
	for key, value in sections do
		m[key] = value
	end

	return m
end

test.suite("resolve", function(suite)
	suite:case("only resolves managers with a section, in publish order", function(assert)
		const resolved, errors = resolve.resolve(manifest({
			forest = { platform = "roblox" },
			wally = {},
		}))
		assert.eq(errors, {})
		assert.eq(#resolved, 2)
		assert.eq(resolved[1].manager, "wally")
		assert.eq(resolved[2].manager, "forest")
	end)

	suite:case("inherits shared base fields", function(assert)
		const r = resolve.resolveManager(manifest({ wally = { realm = "shared" } }), "wally") :: any
		assert.eq(r.manifest, {
			name = "averis/my-lib",
			version = "1.2.0",
			description = "A library",
			license = "MIT",
			authors = { "averlyst" },
			repository = "https://github.com/averis/my-lib",
			realm = "shared",
		})
	end)

	suite:case("section values override base values", function(assert)
		const m = manifest({ wally = { description = "Wally only", version = "9.9.9" } })
		const r = resolve.resolveManager(m, "wally") :: any
		assert.eq(r.manifest.description, "Wally only")
		assert.eq(r.manifest.version, "9.9.9")
	end)

	suite:case("does not mutate the input manifest", function(assert)
		const m = manifest({ pesde = { target = { environment = "luau" }, index = "acme" } })
		resolve.resolve(m)
		assert.eq(m.pesde.index, "acme")
		assert.eq(m.pesde.name, nil)
	end)

	suite:case("converts names for pesde", function(assert)
		const r = resolve.resolveManager(manifest({ pesde = { target = { environment = "luau" } } }), "pesde") :: any
		assert.eq(r.manifest.name, "averis/my_lib")

		const m = manifest({ pesde = { name = "other/name", target = { environment = "luau" } } })
		const overridden = resolve.resolveManager(m, "pesde") :: any
		assert.eq(overridden.manifest.name, "other/name")
	end)

	suite:case("splits names for Forest and skips fields it does not have", function(assert)
		const r = resolve.resolveManager(manifest({ forest = { platform = "roblox" } }), "forest") :: any
		assert.eq(r.manifest, {
			author = "averis",
			name = "my-lib",
			version = "1.2.0",
			description = "A library",
			license = "MIT",
			platform = "roblox",
		})

		const m = manifest({ forest = { platform = "roblox", author = "studio" } })
		const overridden = resolve.resolveManager(m, "forest") :: any
		assert.eq(overridden.manifest.author, "studio")
		assert.eq(overridden.manifest.name, "my-lib")
	end)

	suite:case("moves pkgtool-only fields to options and drops private", function(assert)
		const resolved = resolve.resolve(manifest({
			pesde = { target = { environment = "luau" }, index = "acme", private = false },
			ember = { target = { environment = "luau" }, targets = { "roblox" } },
			forest = { platform = "roblox", private = true },
		}))
		assert.eq(resolved[1].options, { index = "acme", rewriteRequires = false })
		assert.eq(resolved[1].manifest.index, nil)
		assert.eq(resolved[1].manifest.private, nil)
		assert.eq(resolved[2].options, { targets = { "roblox" }, rewriteRequires = false })
		assert.eq(resolved[2].manifest.targets, nil)
		assert.eq(resolved[3].manifest.private, nil)
	end)

	suite:case("resolves rewriteRequires from the section, then the base, then false", function(assert)
		const resolved = resolve.resolve(manifest({
			rewriteRequires = true,
			wally = { realm = "shared" },
			pesde = { target = { environment = "luau" }, rewriteRequires = false },
		}))
		assert.eq(resolved[1].options.rewriteRequires, true)
		assert.eq(resolved[1].manifest.rewriteRequires, nil)
		assert.eq(resolved[2].options.rewriteRequires, false)
		assert.eq(resolved[2].manifest.rewriteRequires, nil)

		const default = resolve.resolve(manifest({ wally = { realm = "shared" } }))
		assert.eq(default[1].options.rewriteRequires, false)
	end)

	suite:case("resolves publish from private, then publish, then true", function(assert)
		const function publishOf(base: boolean?, private: boolean?): boolean
			const m = manifest({ wally = { private = private } })
			m.publish = base
			return (resolve.resolveManager(m, "wally") :: any).publish
		end

		assert.eq(publishOf(nil, nil), true)
		assert.eq(publishOf(false, nil), false)
		assert.eq(publishOf(true, nil), true)
		assert.eq(publishOf(false, false), true)
		assert.eq(publishOf(true, true), false)
	end)
end)
