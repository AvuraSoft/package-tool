--[[
	lute test tests/backends/commands.test.luau

	Backend commands (src/backends/): publish and dry-run arguments, preflight checks, dry-run artifacts, and errors
	found in the output of managers that exit with code 0 when publishing fails.
]]

const test = require("@std/test")

const CoreTypes = require("../../src/core/types")
const backends = require("../../src/backends")

const NO_ENV: { [string]: string } = {}

const function resolved(id: CoreTypes.ManagerId, options: { [string]: any }?): CoreTypes.Resolved
	return { manager = id, publish = true, manifest = {}, options = options or {} }
end

test.suite("wally commands", function(suite)
	const wally = backends.get("wally")

	suite:case("publishes with the stored login", function(assert)
		assert.eq(wally.publishArgs(resolved("wally"), NO_ENV), { "publish" })
	end)

	suite:case("never passes a token, which 'wally publish' rejects", function(assert)
		assert.eq(wally.publishArgs(resolved("wally"), { WALLY_AUTH_TOKEN = "secret-token" }), { "publish" })
	end)

	suite:case("dry runs by listing packaged files", function(assert)
		assert.eq((wally.dryRunArgs :: any)(resolved("wally"), NO_ENV), { "package", "--list" })
	end)

	suite:case(
		"finds registry rejections in the output, since 'wally publish' still exits with code 0",
		function(assert)
			const outputError = wally.outputError :: any
			const rejected = table.concat({
				"Publishing nowoshire/pkgtool-test@0.1.1 to https://github.com/UpliftGames/wally-index",
				"Error: 409 Conflict",
				'{"message":"package already exists in index"}',
				"[INFO ] Updating package index https://github.com/UpliftGames/wally-index...",
			}, "\n")
			assert.eq(outputError(rejected, false), "the registry rejected the package (409 Conflict)")

			const published = "Publishing nowoshire/pkgtool-test@0.1.1 to https://github.com/UpliftGames/wally-index\n\z
			Package published successfully!"
			assert.eq(outputError(published, false), nil)

			-- Dry runs list file names, and report failures with their exit code
			assert.eq(outputError("Error: notes.md", true), nil)
		end
	)
end)

test.suite("pesde commands", function(suite)
	const pesde = backends.get("pesde")

	suite:case("publishes without prompting", function(assert)
		assert.eq(pesde.publishArgs(resolved("pesde"), NO_ENV), { "publish", "--yes" })
	end)

	suite:case("publishes to the configured index", function(assert)
		assert.eq(
			pesde.publishArgs(resolved("pesde", { index = "acme" }), NO_ENV),
			{ "publish", "--yes", "--index", "acme" }
		)
	end)

	suite:case("dry runs with pesde's own dry run and cleans up its tarball", function(assert)
		assert.eq(
			(pesde.dryRunArgs :: any)(resolved("pesde", { index = "acme" }), NO_ENV),
			{ "publish", "--yes", "--index", "acme", "--dry-run" }
		)
		assert.eq(pesde.dryRunArtifacts, { "package.tar.gz" })
	end)

	suite:case("finds publish errors in the output, since 'pesde publish' still exits with code 0", function(assert)
		const outputError = pesde.outputError :: any
		const failed = table.concat({
			"includes: src, README.md, pesde.toml",
			"error occurred publishing workspace root: package version already exists",
			"",
			"help: set RUST_BACKTRACE=1 for a backtrace",
		}, "\n")
		assert.eq(outputError(failed, false), "package version already exists")
		assert.eq(
			outputError("error occurred publishing workspace member: missing index nope", true),
			"missing index nope"
		)

		-- With colors on, the prefix is styled
		const styled =
			"\27[1;31merror occurred publishing workspace root\27[0m: unauthorized to publish under this scope"
		assert.eq(outputError(styled, false), "unauthorized to publish under this scope")

		assert.eq(outputError("published avurasoft/pkgtool_test@0.1.1 luau", false), nil)
		assert.eq(outputError("(dry run) package written to package.tar.gz", true), nil)
	end)
end)

test.suite("ember commands", function(suite)
	const ember = backends.get("ember")

	suite:case("publishes every target by default", function(assert)
		assert.eq(ember.publishArgs(resolved("ember"), NO_ENV), { "publish" })
	end)

	suite:case("publishes only the listed targets", function(assert)
		assert.eq(
			ember.publishArgs(resolved("ember", { targets = { "roblox", "lune" } }), NO_ENV),
			{ "publish", "--target", "roblox", "--target", "lune" }
		)
	end)

	suite:case("dry runs with Ember's own dry run", function(assert)
		assert.eq(
			(ember.dryRunArgs :: any)(resolved("ember", { targets = { "roblox" } }), NO_ENV),
			{ "publish", "--target", "roblox", "--dry-run" }
		)
	end)
end)

test.suite("forest commands", function(suite)
	const forest = backends.get("forest")

	suite:case("is found under its installer or Rokit name", function(assert)
		assert.eq(forest.executables, { "forest", "forest-cli" })
	end)

	suite:case("publishes without prompting and has no native dry run", function(assert)
		assert.eq(forest.publishArgs(resolved("forest"), NO_ENV), { "publish", "--yes" })
		assert.eq(forest.dryRunArgs, nil)
	end)

	suite:case("is judged by its exit code alone, like Ember", function(assert)
		assert.eq(forest.outputError, nil)
		assert.eq(backends.get("ember").outputError, nil)
	end)

	suite:case("refuses to publish while FOREST_TOKEN is set", function(assert)
		const preflight = forest.preflight :: any
		assert.eq(preflight(resolved("forest"), NO_ENV), {})

		const problems = preflight(resolved("forest"), { FOREST_TOKEN = "forest_abc" })
		assert.eq(#problems, 1)
		assert.strContains(problems[1], "FOREST_TOKEN is set")
	end)
end)
