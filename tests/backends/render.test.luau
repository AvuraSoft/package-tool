--[[
	lute test tests/backends/render.test.luau

	Backend output (src/backends/): golden manifests rendered from tests/fixtures/validAll.pkg.luau, defaults, default
	excludes, and that every rendered file parses back. Run from the repository root.

	After an intentional output change, regenerate the goldens with `lute run .lute/updateGoldens.luau` and review the
	diff.
]]

const fs = require("@std/fs")
const json = require("@std/json")
const test = require("@std/test")

const BackendTypes = require("../../src/backends/types")
const CoreTypes = require("../../src/core/types")
const backends = require("../../src/backends")
const loader = require("../../src/core/loader")
const resolve = require("../../src/core/resolve")
const toml = require("../../src/lib/toml")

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

const CONTEXT: BackendTypes.RenderContext = { sourceFile = "validAll.pkg.luau" }

const BASE = table.freeze({
	name = "averis/my-lib",
	version = "1.0.0",
	license = "MIT",
	authors = { "averlyst" },
})

-- Resolves `section` as the only manager section of a minimal manifest
const function resolveOne(id: CoreTypes.ManagerId, section: { [string]: any }): CoreTypes.Resolved
	const m = table.clone(BASE) :: { [string]: any }
	m[id] = section
	return resolve.resolveManager(m, id) :: CoreTypes.Resolved
end

const function renderOne(id: CoreTypes.ManagerId, section: { [string]: any }): string
	return backends.get(id).render(resolveOne(id, section), CONTEXT)
end

-- Other managers' files, which Wally's exclude always lists after the source manifest
const OTHER_MANAGER_FILES =
	table.freeze({ "pesde.toml", "pesde.lock", "ember.toml", "ember.lock", "forest.json", "forest-lock.json" })

-- The Wally exclude list expected for `before` (ending with the source manifest), then `after` (.gitignore lines)
const function wallyExclude(before: { string }, after: { string }?): { string }
	const out = table.clone(before)
	table.move(OTHER_MANAGER_FILES, 1, #OTHER_MANAGER_FILES, #out + 1, out)
	if after then
		table.move(after, 1, #after, #out + 1, out)
	end
	return out
end

test.suite("backend registry", function(suite)
	suite:case("has a backend for every manager", function(assert)
		for _, id in CoreTypes.MANAGERS do
			const backend = backends.get(id)
			assert.eq(backend.id, id)
		end
	end)
end)

test.suite("golden manifests", function(suite)
	suite:case("match tests/golden/", function(assert)
		const resolved = resolve.resolve(loader.load("tests/fixtures/validAll.pkg.luau") :: any)
		assert.eq(#resolved, #CoreTypes.MANAGERS)

		for _, r in resolved do
			const backend = backends.get(r.manager)
			const golden = fs.readFileToString(`tests/golden/{backend.manifestFile}`)
			assert.eq(backend.render(r, CONTEXT), golden, `{backend.manifestFile} differs from its golden file`)
		end

		const full = resolve.resolve(loader.load("tests/fixtures/validEmber.pkg.luau") :: any)
		const golden = fs.readFileToString("tests/golden/ember-full.toml")
		assert.eq(backends.get("ember").render(full[1], { sourceFile = "validEmber.pkg.luau" }), golden)
	end)

	suite:case("parse back", function(assert)
		const resolved = resolve.resolve(loader.load("tests/fixtures/validAll.pkg.luau") :: any)
		const byId: { [string]: CoreTypes.Resolved } = {}
		for _, r in resolved do
			byId[r.manager] = r
		end

		const wally = toml.deserialize(backends.get("wally").render(byId.wally, CONTEXT)) :: any
		assert.eq(wally.package.name, "averis/my-lib")
		assert.eq(wally.dependencies.Promise, "evaera/promise@4.0.0")

		const pesde = toml.deserialize(backends.get("pesde").render(byId.pesde, CONTEXT)) :: any
		assert.eq(pesde.name, "averis/my_lib")
		assert.eq(pesde.dependencies.promise, { wally = "evaera/promise", version = "^4.0.0" })

		const ember = toml.deserialize(backends.get("ember").render(byId.ember, CONTEXT)) :: any
		assert.eq(ember.dependencies.Traits, { workspace = "chief/traits", version = "^" })

		const forest = plain(json.deserialize(backends.get("forest").render(byId.forest, CONTEXT)))
		assert.eq(forest.author, "averis")
		assert.eq(forest.dependencies["user1/promise"], { version = "^3.1.0", alias = "promise3" })
	end)

	suite:case("do not modify the resolved manifest", function(assert)
		const r = resolveOne("ember", { target = { environment = "luau", excludes = { "tests" } } })
		backends.get("ember").render(r, CONTEXT)
		assert.eq(r.manifest.target.excludes, { "tests" })
	end)
end)

test.suite("wally render", function(suite)
	suite:case("defaults realm and registry", function(assert)
		const parsed = toml.deserialize(renderOne("wally", {})) :: any
		assert.eq(parsed.package.realm, "shared")
		assert.eq(parsed.package.registry, "https://github.com/UpliftGames/wally-index")
	end)

	suite:case("keeps an explicit realm and registry", function(assert)
		const parsed = toml.deserialize(renderOne("wally", { realm = "server", registry = "https://x" })) :: any
		assert.eq(parsed.package.realm, "server")
		assert.eq(parsed.package.registry, "https://x")
	end)

	suite:case("excludes the source manifest once", function(assert)
		const parsed = toml.deserialize(renderOne("wally", { exclude = { "tests", "validAll.pkg.luau" } })) :: any
		assert.eq(parsed.package.exclude, wallyExclude({ "tests", "validAll.pkg.luau" }))
	end)

	suite:case("excludes the other managers' manifests and lockfiles once", function(assert)
		const parsed = toml.deserialize(renderOne("wally", { exclude = { "ember.lock" } })) :: any
		assert.eq(parsed.package.exclude, {
			"ember.lock",
			"validAll.pkg.luau",
			"pesde.toml",
			"pesde.lock",
			"ember.toml",
			"forest.json",
			"forest-lock.json",
		})
	end)

	suite:case("writes include as given when wally.toml is not excluded", function(assert)
		const parsed = toml.deserialize(renderOne("wally", { include = { "src" } })) :: any
		assert.eq(parsed.package.include, { "src" })
		assert.eq(parsed.package.exclude, wallyExclude({ "validAll.pkg.luau" }))
	end)

	suite:case("includes wally.toml when exclude would drop it", function(assert)
		const parsed = toml.deserialize(renderOne("wally", { include = { "src", "src/*" }, exclude = { "*" } })) :: any
		assert.eq(parsed.package.include, { "src", "src/*", "wally.toml" })
		assert.eq(parsed.package.exclude, wallyExclude({ "*", "validAll.pkg.luau" }))

		const unchanged = toml.deserialize(renderOne("wally", { include = { "*.toml" }, exclude = { "*" } })) :: any
		assert.eq(unchanged.package.include, { "*.toml" })
	end)

	suite:case("moves .gitignore into exclude when it would drop wally.toml", function(assert)
		const r = resolveOne("wally", {})
		const context: BackendTypes.RenderContext =
			{ sourceFile = "validAll.pkg.luau", gitignore = { "build", "", "*.toml" } }
		const parsed = toml.deserialize(backends.get("wally").render(r, context)) :: any
		assert.eq(parsed.package.include, { "wally.toml" })
		assert.eq(parsed.package.exclude, wallyExclude({ "validAll.pkg.luau" }, { "build", "*.toml" }))
	end)

	suite:case("ignores .gitignore when include is set or it keeps wally.toml", function(assert)
		const wally = backends.get("wally")
		const withInclude = wally.render(
			resolveOne("wally", { include = { "src" } }),
			{ sourceFile = "validAll.pkg.luau", gitignore = { "*.toml" } }
		)
		assert.eq((toml.deserialize(withInclude) :: any).package.include, { "src" })

		const harmless =
			wally.render(resolveOne("wally", {}), { sourceFile = "validAll.pkg.luau", gitignore = { "build" } })
		assert.eq((toml.deserialize(harmless) :: any).package.include, nil)
		assert.eq((toml.deserialize(harmless) :: any).package.exclude, wallyExclude({ "validAll.pkg.luau" }))
	end)

	suite:case("leaves out empty dependency tables instead of writing []", function(assert)
		const text = renderOne("wally", { dependencies = {}, dev_dependencies = {} })
		assert.strNotContains(text, "dependencies")
		toml.deserialize(text)
	end)

	suite:case("writes place with Wally's key names", function(assert)
		const parsed = toml.deserialize(renderOne("wally", {
			place = {
				shared_packages = "game.ReplicatedStorage.Packages",
				server_packages = "game.ServerStorage.Packages",
			},
		})) :: any
		assert.eq(parsed.place, {
			["shared-packages"] = "game.ReplicatedStorage.Packages",
			["server-packages"] = "game.ServerStorage.Packages",
		})
	end)

	suite:case("renames dependency tables", function(assert)
		const parsed = toml.deserialize(renderOne("wally", {
			server_dependencies = { A = "a/a@1.0.0" },
			dev_dependencies = { B = "b/b@1.0.0" },
		})) :: any
		assert.eq(parsed["server-dependencies"], { A = "a/a@1.0.0" })
		assert.eq(parsed["dev-dependencies"], { B = "b/b@1.0.0" })
	end)
end)

test.suite("pesde render", function(suite)
	suite:case("adds the default index but no Wally index without Wally dependencies", function(assert)
		const parsed = toml.deserialize(renderOne("pesde", { target = { environment = "luau" } })) :: any
		assert.eq(parsed.indices, { default = "https://github.com/pesde-pkg/index" })
		assert.eq(parsed.wally_indices, nil)
	end)

	suite:case("keeps explicit indices", function(assert)
		const parsed = toml.deserialize(renderOne("pesde", {
			target = { environment = "luau" },
			indices = { default = "https://my-index", other = "https://other" },
			wally_indices = { default = "https://my-wally" },
			dependencies = { p = { wally = "evaera/promise", version = "^4" } },
		})) :: any
		assert.eq(parsed.indices, { default = "https://my-index", other = "https://other" })
		assert.eq(parsed.wally_indices, { default = "https://my-wally" })
	end)

	suite:case("leaves pkgtool options out of the manifest", function(assert)
		const parsed =
			toml.deserialize(renderOne("pesde", { target = { environment = "luau" }, index = "acme" })) :: any
		assert.eq(parsed.index, nil)
	end)
end)

test.suite("ember render", function(suite)
	suite:case("excludes the source manifest", function(assert)
		const parsed = toml.deserialize(renderOne("ember", { target = { environment = "lute" } })) :: any
		assert.eq(parsed.target.excludes, { "validAll.pkg.luau" })
	end)

	suite:case("leaves pkgtool options out of the manifest", function(assert)
		const parsed = toml.deserialize(renderOne("ember", {
			target = { environment = "lute" },
			targets = { "roblox" },
		})) :: any
		assert.eq(parsed.targets, nil)
		assert.eq(parsed.package.targets, nil)
	end)

	suite:case("excludes the source manifest from every target of a list", function(assert)
		const parsed = toml.deserialize(renderOne("ember", {
			target = { { environment = "roblox", excludes = { "tests" } }, { environment = "lute" } },
		})) :: any
		assert.eq(parsed.target, {
			{ environment = "roblox", excludes = { "tests", "validAll.pkg.luau" } },
			{ environment = "lute", excludes = { "validAll.pkg.luau" } },
		})
	end)

	suite:case("writes Ember's key names", function(assert)
		const parsed = toml.deserialize(renderOne("ember", {
			target = { environment = "lute" },
			dev_dependencies = { a = { name = "x/a", version = "^1", default_features = false } },
			peer_dependencies = { b = { workspace = "x/b" } },
			overrides = { ["a.c"] = { name = "x/c", version = "^2", default_features = true }, ["a.d"] = "b" },
			workspace = { dependencies = { e = { name = "x/e", version = "^3", default_features = false } } },
			feature_files = { extra = { entry = "src/extra.luau", files = { "src/extra" } } },
			features = { extra = {} },
			studio = { file = "game.rbxl", sync_dir = "sync", roblox_packages = "ReplicatedStorage.Packages" },
			config = { server_packages_out = "packages/srv", definition_files = false, aliases = true },
		})) :: any
		assert.eq(parsed["dev-dependencies"], { a = { name = "x/a", version = "^1", ["default-features"] = false } })
		assert.eq(parsed["peer-dependencies"], { b = { workspace = "x/b" } })
		assert.eq(
			parsed.overrides,
			{ ["a.c"] = { name = "x/c", version = "^2", ["default-features"] = true }, ["a.d"] = "b" }
		)
		assert.eq(parsed.workspace.dependencies.e["default-features"], false)
		assert.eq(parsed["feature-files"], { extra = { entry = "src/extra.luau", files = { "src/extra" } } })
		assert.eq(parsed.features, { extra = {} })
		assert.eq(
			parsed.studio,
			{ file = "game.rbxl", ["sync-dir"] = "sync", ["roblox-packages"] = "ReplicatedStorage.Packages" }
		)
		assert.eq(
			parsed.config,
			{ ["server-packages-out"] = "packages/srv", ["definition-files"] = false, aliases = true }
		)
	end)
end)

test.suite("forest render", function(suite)
	suite:case("writes mounts, overrides and excludes, ordering mount dependencies", function(assert)
		const text = renderOne("forest", {
			platform = "roblox",
			mounts = { ["Server/Packages"] = { dependencies = { ["a/b"] = { alias = "b2", version = "^1" } } } },
			overrides = { ["a/c"] = "^2" },
			excludes = { ["a/d"] = "=1.0.0" },
		})
		assert.strContains(text, '"a/b": {\n          "version": "^1",\n          "alias": "b2"')
		const parsed = plain(json.deserialize(text))
		assert.eq(parsed.overrides, { ["a/c"] = "^2" })
		assert.eq(parsed.excludes, { ["a/d"] = "=1.0.0" })
	end)
end)
