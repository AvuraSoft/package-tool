--[[
	lute test tests/core/loader.test.luau

	Loading `.pkg.luau` manifests (src/core/loader.luau). Run from the repository root.
]]

const test = require("@std/test")

const loader = require("../../src/core/loader")

test.suite("loader", function(suite)
	suite:case("loads a minimal manifest", function(assert)
		const manifest, err = loader.load("tests/fixtures/validMinimal.pkg.luau")
		assert.eq(err, nil)
		assert.eq((manifest :: any).name, "meow/meow")
	end)

	suite:case("loads a manifest with every section", function(assert)
		const manifest = loader.load("tests/fixtures/validAll.pkg.luau") :: any
		assert.eq(manifest.forest.platform, "roblox")
		assert.eq(manifest.pesde.target.environment, "roblox")
	end)

	suite:case("rejects files without the .pkg.luau suffix", function(assert)
		const manifest, err = loader.load("wally.toml")
		assert.eq(manifest, nil)
		assert.strContains(err :: string, "must have the .pkg.luau suffix")
	end)

	suite:case("reports missing files", function(assert)
		const manifest, err = loader.load("missing.pkg.luau")
		assert.eq(manifest, nil)
		assert.strContains(err :: string, "Manifest not found: missing.pkg.luau")
	end)

	suite:case("reports manifests that fail to load", function(assert)
		const manifest, err = loader.load("tests/fixtures/loaderSyntaxError.pkg.luau")
		assert.eq(manifest, nil)
		assert.strContains(err :: string, "Failed to load manifest")
	end)

	suite:case("reports manifests that do not return a table", function(assert)
		const manifest, err = loader.load("tests/fixtures/loaderNotTable.pkg.luau")
		assert.eq(manifest, nil)
		assert.strContains(err :: string, "must return a table")
	end)
end)
