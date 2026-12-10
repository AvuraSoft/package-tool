--[[
	lute test tests/subcommands/publish.test.luau

	`pkgtool publish` (src/subcommands/publish.luau), with fake executables: manifests are staged only while commands
	run, dry runs, failures and --continue, errors reported with exit code 0, filters, private sections, missing and
	broken tools, preflight checks, validation errors, leftover backups, hidden secrets, and source files rewritten
	for each manager with `rewriteRequires`. Works in a scratch directory under the system temp directory.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const backends = require("../../src/backends")
const output = require("../../src/output")
const publish = require("../../src/subcommands/publish")
const staging = require("../../src/lib/staging")

const DIR = path.format(path.join(path.format(system.tmpdir()), `pkgtool-publish-test-{process.pid()}`))
const MANIFEST = path.format(path.join(DIR, "default.pkg.luau"))
const MANIFEST_FILES = { "wally.toml", "pesde.toml", "ember.toml", "forest.json" }

const SOURCE = [[
return {
	name = "averis/my-lib",
	version = "1.0.0",
	license = "MIT",
	authors = { "averlyst" },
	wally = { realm = "shared" },
	pesde = { target = { environment = "luau", lib = "src/init.luau" }, includes = { "src" } },
	ember = { target = { environment = "luau" } },
	forest = { platform = "roblox", visibility = "public" },
}
]]

type Call = {
	args: { string },
	cwd: string?,
	-- Manifest files present while the command ran
	staged: { [string]: string },
}

type FakeOptions = {
	env: { [string]: string }?,
	-- First executable candidates that are "not installed"
	missing: { string }?,
	-- Executables whose commands fail
	failing: { string }?,
	-- What each executable's command prints (exiting with code 0 unless it is `failing`)
	outputs: { [string]: string }?,
	-- First executable candidates that are installed but fail to print their version, with the failure
	brokenProbes: { [string]: string }?,
	onFind: ((candidates: { string }) -> ())?,
	onRun: ((args: { string }, cwd: string) -> ())?,
}

const function file(name: string): string
	return path.format(path.join(DIR, name))
end

const function read(name: string): string?
	return if fs.exists(file(name)) then fs.readFileToString(file(name)) else nil
end

const function fakeDeps(options: FakeOptions?): (publish.Deps, { Call }, { string })
	const opts: FakeOptions = options or {}
	const out, lines = output.capture()
	const calls: { Call } = {}

	const deps: publish.Deps = {
		out = out,
		env = opts.env or {},
		backends = backends.BACKENDS,
		findExecutable = function(candidates: { string }, _cwd: string?): (string?, string?)
			if opts.onFind then
				opts.onFind(candidates)
			end
			if opts.missing and table.find(opts.missing, candidates[1]) then
				return nil, nil
			end
			if opts.brokenProbes and opts.brokenProbes[candidates[1]] then
				return nil, opts.brokenProbes[candidates[1]]
			end
			-- The last candidate, so Forest resolves to its Rokit name
			return candidates[#candidates], nil
		end,
		run = function(args, runOptions)
			const cwd = (runOptions :: any).cwd
			const staged: { [string]: string } = {}
			for _, name in MANIFEST_FILES do
				staged[name] = read(name)
			end
			table.insert(calls, { args = args, cwd = cwd, staged = staged })

			if opts.onRun then
				opts.onRun(args, cwd)
			end

			const failed = opts.failing ~= nil and table.find(opts.failing, args[1]) ~= nil
			const printed = if opts.outputs then opts.outputs[args[1]] else nil
			return { ok = not failed, exitcode = if failed then 1 else 0, skipped = false, output = printed }
		end,
	}

	return deps, calls, lines
end

const function statuses(outcomes: { publish.Outcome }): { string }
	const result: { string } = {}
	for _, outcome in outcomes do
		table.insert(result, `{outcome.manager or "-"}:{outcome.status}`)
	end
	return result
end

const function clean()
	for _, dir in { DIR, staging.backupDirectory(DIR) } do
		if fs.exists(dir) then
			fs.removeDirectory(dir, { recursive = true })
		end
	end
end

test.suite("publish", function(suite)
	suite:beforeEach(function()
		clean()
		fs.createDirectory(DIR, { makeParents = true })
		fs.writeStringToFile(MANIFEST, SOURCE)
	end)

	suite:afterAll(clean)

	suite:case("publishes to every manager with its manifest staged only while it runs", function(assert)
		fs.writeStringToFile(file("wally.toml"), "original")
		const deps, calls = fakeDeps()

		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 0)
		assert.eq(statuses(outcomes), { "wally:published", "pesde:published", "ember:published", "forest:published" })

		assert.eq(calls[1].args, { "wally", "publish" })
		assert.eq(calls[2].args, { "pesde", "publish", "--yes" })
		assert.eq(calls[3].args, { "embr", "publish" })
		assert.eq(calls[4].args, { "forest-cli", "publish", "--yes" })
		assert.eq(calls[1].cwd, DIR)

		-- Each command saw only its own generated manifest
		assert.strContains(calls[1].staged["wally.toml"] :: string, 'name = "averis/my-lib"')
		assert.eq(calls[1].staged["pesde.toml"], nil)
		assert.strContains(calls[2].staged["pesde.toml"] :: string, 'name = "averis/my_lib"')
		assert.strContains(calls[4].staged["forest.json"] :: string, '"author": "averis"')

		-- The original wally.toml is back and nothing else was left behind
		assert.eq(read("wally.toml"), "original")
		for _, name in { "pesde.toml", "ember.toml", "forest.json" } do
			assert.eq(read(name), nil)
		end
	end)

	suite:case("dry runs use each manager's dry run or print the manifest", function(assert)
		fs.writeStringToFile(file("package.tar.gz"), "kept")
		local pesdeRuns = 0
		const deps, calls, lines = fakeDeps({
			onRun = function(args, _cwd)
				if args[1] == "pesde" then
					pesdeRuns += 1
					fs.writeStringToFile(file("package.tar.gz"), "dry run tarball")
				end
			end,
		})

		const code, outcomes = publish.run({ manifests = { MANIFEST }, dryRun = true }, deps)
		assert.eq(code, 0)
		assert.eq(statuses(outcomes), { "wally:dry run", "pesde:dry run", "ember:dry run", "forest:dry run" })
		assert.eq(#calls, 3)
		assert.eq(calls[1].args, { "wally", "package", "--list" })
		assert.eq(calls[2].args, { "pesde", "publish", "--yes", "--dry-run" })
		assert.eq(calls[3].args, { "embr", "publish", "--dry-run" })
		assert.eq(pesdeRuns, 1)

		-- An existing tarball is never removed (only newly created ones are)
		assert.eq(read("package.tar.gz"), "dry run tarball")

		const text = table.concat(lines, "\n")
		assert.strContains(text, 'plain: {\n  "author": "averis"')
		assert.strContains(text, "would run 'forest-cli publish --yes' (no dry run available)")
	end)

	suite:case("removes dry-run artifacts that did not exist before", function(assert)
		const deps = fakeDeps({
			onRun = function(args, _cwd)
				if args[1] == "pesde" then
					fs.writeStringToFile(file("package.tar.gz"), "dry run tarball")
				end
			end,
		})

		publish.run({ manifests = { MANIFEST }, dryRun = true, only = { "pesde" } }, deps)
		assert.eq(read("package.tar.gz"), nil)
	end)

	suite:case("stops after a failure", function(assert)
		const deps, calls = fakeDeps({ failing = { "pesde" } })
		const code, outcomes = publish.run({ manifests = { MANIFEST, MANIFEST } }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 2)
		assert.eq(
			statuses(outcomes),
			{ "wally:published", "pesde:failed", "ember:skipped", "forest:skipped", "-:skipped" }
		)
		assert.strContains(outcomes[2].detail :: string, "'pesde publish --yes' exited with code 1")
		assert.eq(outcomes[3].detail, "not attempted after an earlier failure")
	end)

	suite:case("keeps going after a failure with --continue", function(assert)
		const deps, calls = fakeDeps({ failing = { "pesde" } })
		const code, outcomes = publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 4)
		assert.eq(statuses(outcomes), { "wally:published", "pesde:failed", "ember:published", "forest:published" })
	end)

	suite:case("fails when a manager reports an error but exits with code 0", function(assert)
		const deps, calls, lines = fakeDeps({
			outputs = {
				wally = table.concat({
					"Publishing averis/my-lib@1.0.0 to https://github.com/UpliftGames/wally-index",
					"Error: 409 Conflict",
					'{"message":"package already exists in index"}',
				}, "\n"),
				-- pesde styles the prefix when colors are on
				pesde = table.concat({
					"\27[1;31merror occurred publishing workspace root\27[0m: package version already exists",
					"",
					"help: set RUST_BACKTRACE=1 for a backtrace",
				}, "\n"),
				embr = "Published averis/my-lib@1.0.0 (luau)",
			},
		})

		const code, outcomes = publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 4)
		assert.eq(statuses(outcomes), { "wally:failed", "pesde:failed", "ember:published", "forest:published" })
		assert.eq(outcomes[1].detail, "'wally publish' failed: the registry rejected the package (409 Conflict)")
		assert.eq(outcomes[2].detail, "'pesde publish --yes' failed: package version already exists")

		-- The manager's own output is still shown
		assert.strContains(table.concat(lines, "\n"), "package already exists in index")
	end)

	suite:case("checks dry-run output for reported errors too", function(assert)
		const deps = fakeDeps({
			outputs = {
				-- A packaged file's name: `wally package --list` reports failures with its exit code
				wally = "Error: notes.md",
				pesde = "error occurred publishing workspace member: missing index nope",
			},
		})

		const code, outcomes = publish.run({ manifests = { MANIFEST }, dryRun = true, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(statuses(outcomes), { "wally:dry run", "pesde:failed", "ember:dry run", "forest:dry run" })
		assert.eq(outcomes[2].detail, "'pesde publish --yes --dry-run' failed: missing index nope")
	end)

	suite:case("looks for each executable with its generated manifest in place", function(assert)
		-- pesde reads pesde.toml even for --version, and fails on an outdated one
		fs.writeStringToFile(file("pesde.toml"), "outdated")
		const seen: { [string]: string? } = {}
		const deps = fakeDeps({
			onFind = function(candidates)
				seen[candidates[1]] = read(if candidates[1] == "pesde" then "pesde.toml" else "forest.json")
			end,
		})

		publish.run({ manifests = { MANIFEST }, only = { "pesde" } }, deps)
		assert.strContains(seen.pesde :: string, 'name = "averis/my_lib"')
		assert.eq(read("pesde.toml"), "outdated")

		-- Forest's dry run only prints the manifest, so nothing is staged for it
		publish.run({ manifests = { MANIFEST }, dryRun = true, only = { "forest" } }, deps)
		assert.eq(seen.forest, nil)
	end)

	suite:case("explains why an installed tool could not be run instead of giving an install hint", function(assert)
		const failure = "'pesde --version' exited with code 1:\nerror: failed to find project root"
		const deps, calls, lines = fakeDeps({ brokenProbes = { pesde = failure } })

		const code, outcomes = publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 3)
		assert.eq(outcomes[2].status, "failed")
		assert.eq(outcomes[2].detail, `'pesde' could not be run from {DIR}`)

		const text = table.concat(lines, "\n")
		assert.strContains(text, failure)
		assert.strNotContains(text, "rokit add pesde-pkg/pesde")
		-- Nothing generated is left behind
		assert.eq(read("pesde.toml"), nil)
	end)

	suite:case("gives the real reason for managers skipped after a failure", function(assert)
		fs.writeStringToFile(
			MANIFEST,
			(string.gsub(SOURCE, 'platform = "roblox"', 'platform = "roblox", private = true'))
		)
		const deps = fakeDeps({ failing = { "wally" } })
		const _, outcomes = publish.run({ manifests = { MANIFEST }, skip = { "ember" } }, deps)
		assert.eq(statuses(outcomes), { "wally:failed", "pesde:skipped", "ember:skipped", "forest:skipped" })
		assert.eq(outcomes[2].detail, "not attempted after an earlier failure")
		assert.eq(outcomes[3].detail, "excluded with --skip")
		assert.eq(outcomes[4].detail, "private (publish = false)")
	end)

	suite:case("filters managers with --only and --skip", function(assert)
		const deps, calls = fakeDeps()
		const _, outcomes =
			publish.run({ manifests = { MANIFEST }, only = { "wally", "forest" }, skip = { "forest" } }, deps)
		assert.eq(#calls, 1)
		assert.eq(statuses(outcomes), { "wally:published", "pesde:skipped", "ember:skipped", "forest:skipped" })
		assert.eq(outcomes[2].detail, "not selected with --only")
		assert.eq(outcomes[4].detail, "excluded with --skip")
	end)

	suite:case("skips private sections", function(assert)
		fs.writeStringToFile(MANIFEST, (string.gsub(SOURCE, 'realm = "shared"', 'realm = "shared", private = true')))
		const deps, calls = fakeDeps()
		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 0)
		assert.eq(#calls, 3)
		assert.eq(outcomes[1].status, "skipped")
		assert.eq(outcomes[1].detail, "private (publish = false)")
	end)

	suite:case("fails with an install hint when a tool is missing", function(assert)
		const deps, calls, lines = fakeDeps({ missing = { "embr" } })
		const code, outcomes = publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 3)
		assert.eq(outcomes[3].status, "failed")
		assert.strContains(table.concat(lines, "\n"), "'embr' could not be run from")
		assert.strContains(table.concat(lines, "\n"), "emberpm.dev/docs/installation")
	end)

	suite:case("adds the login step to the install hint", function(assert)
		const deps, _, lines = fakeDeps({ missing = { "pesde" } })
		publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.strContains(
			table.concat(lines, "\n"),
			"install pesde (e.g. 'rokit add pesde-pkg/pesde') and log in with 'pesde auth login'"
		)
	end)

	suite:case("runs preflight checks before staging", function(assert)
		const deps, calls = fakeDeps({ env = { FOREST_TOKEN = "forest_abc" } })
		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 3)
		assert.eq(outcomes[4].status, "failed")
		assert.strContains(outcomes[4].detail :: string, "FOREST_TOKEN is set")
	end)

	suite:case("does not publish invalid manifests", function(assert)
		fs.writeStringToFile(MANIFEST, (string.gsub(SOURCE, '"1%.0%.0"', '"1.0"')))
		const deps, calls, lines = fakeDeps()
		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 0)
		assert.eq(statuses(outcomes), { "-:failed" })
		assert.strContains(table.concat(lines, "\n"), 'Property "version" is not a valid SemVer 2.0.0 version')
	end)

	suite:case("shows warnings and still publishes", function(assert)
		fs.writeStringToFile(MANIFEST, (string.gsub(SOURCE, 'license = "MIT"', 'license = "MTI"')))
		const deps, calls, lines = fakeDeps()
		const code = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 0)
		assert.eq(#calls, 4)
		assert.strContains(table.concat(lines, "\n"), "warn: " .. MANIFEST .. ': Property "license"')
	end)

	suite:case("reports manifests that cannot be loaded", function(assert)
		const deps, calls, lines = fakeDeps()
		const code, outcomes = publish.run({ manifests = { file("missing.pkg.luau") } }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 0)
		assert.eq(outcomes[1].detail, "could not be loaded")
		assert.strContains(table.concat(lines, "\n"), "Manifest not found")
	end)

	suite:case("refuses to publish over leftover backups, and restores them on request", function(assert)
		fs.writeStringToFile(file("wally.toml"), "generated by a killed run")
		const backupDir = staging.backupDirectory(DIR)
		fs.createDirectory(backupDir, { makeParents = true })
		fs.writeStringToFile(path.format(path.join(backupDir, "wally.toml")), "original")

		const deps, calls = fakeDeps()
		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 0)
		assert.strContains(outcomes[1].detail :: string, "pkgtool publish --restore-backups")

		const restoreDeps, restoreCalls = fakeDeps()
		const restoreCode, restoreOutcomes =
			publish.run({ manifests = { MANIFEST }, restoreBackups = true }, restoreDeps)
		assert.eq(restoreCode, 0)
		assert.eq(#restoreCalls, 0)
		assert.eq(statuses(restoreOutcomes), { "-:restored" })
		assert.eq(read("wally.toml"), "original")
	end)

	suite:case("hides secrets in printed commands", function(assert)
		const deps, calls, lines = fakeDeps()

		-- No built-in backend passes a secret on the command line, so fake one
		const wally = table.clone(backends.get("wally")) :: any
		wally.publishArgs = function()
			return { "publish", "--token", "super-secret" }
		end
		wally.secrets = function()
			return { "super-secret" }
		end
		const withSecret = table.clone(deps.backends)
		withSecret.wally = wally
		deps.backends = withSecret

		publish.run({ manifests = { MANIFEST }, only = { "wally" } }, deps)
		assert.eq(calls[1].args, { "wally", "publish", "--token", "super-secret" })

		const text = table.concat(lines, "\n")
		assert.strContains(text, "wally publish --token ***")
		assert.strNotContains(text, "super-secret")
	end)
end)

test.suite("publish with rewriteRequires", function(suite)
	const REWRITE_SOURCE = [[
return {
	name = "averis/my-lib",
	version = "1.0.0",
	license = "MIT",
	authors = { "averlyst" },
	rewriteRequires = true,
	wally = { realm = "shared", dependencies = { weavm = "averis/weavm@0.1.0" } },
	pesde = {
		target = { environment = "luau", lib = "src/init.luau" },
		includes = { "src" },
		dependencies = { weavm = { name = "averis/weavm", version = "^0.1.0" } },
	},
	ember = {
		target = { environment = "luau", main = "src/init.luau" },
		dependencies = { weavm = { name = "averis/weavm", version = "^0.1.0" } },
	},
	forest = { platform = "roblox", visibility = "public", rewriteRequires = false },
}
]]
	const INIT = 'const weavm = require("@weavm")\nreturn require("@self/parallel")\n'
	const PARALLEL = 'return require("@weavm") -- pools\n'

	-- The two source files as each command saw them, in call order
	const function seenSources(): ({ { string } }, (args: { string }, cwd: string) -> ())
		const seen: { { string } } = {}
		return seen,
			function(_args, _cwd)
				table.insert(seen, { read("src/init.luau") :: string, read("src/parallel/init.luau") :: string })
			end
	end

	suite:beforeEach(function()
		clean()
		fs.createDirectory(file("src/parallel"), { makeParents = true })
		fs.writeStringToFile(MANIFEST, REWRITE_SOURCE)
		fs.writeStringToFile(file("default.project.json"), '{ "name": "my-lib", "tree": { "$path": "src" } }')
		fs.writeStringToFile(file("src/init.luau"), INIT)
		fs.writeStringToFile(file("src/parallel/init.luau"), PARALLEL)
	end)

	suite:afterAll(clean)

	suite:case("stages each manager's rewritten source only while its command runs", function(assert)
		const seen, onRun = seenSources()
		const deps, _calls, lines = fakeDeps({ onRun = onRun })

		const code, outcomes = publish.run({ manifests = { MANIFEST } }, deps)
		assert.eq(code, 0)
		assert.eq(statuses(outcomes), { "wally:published", "pesde:published", "ember:published", "forest:published" })

		assert.eq(seen[1], {
			'const weavm = require("./weavm")\nreturn require("@self/parallel")\n',
			'return require("../weavm") -- pools\n',
		})
		assert.eq(seen[2][1], 'const weavm = require("./luau_packages/weavm")\nreturn require("@self/parallel")\n')
		assert.eq(seen[2][2], 'return require("../luau_packages/weavm") -- pools\n')
		assert.eq(seen[3][1], 'const weavm = require("./packages/luau/weavm")\nreturn require("@self/parallel")\n')
		-- forest.rewriteRequires = false: the source as it is
		assert.eq(seen[4], { INIT, PARALLEL })

		-- The originals are back, and no backups are left
		assert.eq(read("src/init.luau"), INIT)
		assert.eq(read("src/parallel/init.luau"), PARALLEL)
		assert.eq(fs.exists(staging.backupDirectory(DIR)), false)

		const text = table.concat(lines, "\n")
		assert.strContains(text, "info: pesde: rewrote 2 require(s) in 2 file(s) for its install layout")
		assert.strContains(text, 'verbose: Ember: src/parallel/init.luau:1: "@weavm" -> "../packages/luau/weavm"')
	end)

	suite:case("fails a manager whose requires can't be rewritten, before staging anything", function(assert)
		fs.writeStringToFile(MANIFEST, (string.gsub(REWRITE_SOURCE, ", rewriteRequires = false", "")))
		fs.writeStringToFile(file("src/parallel/init.luau"), 'return require("@weavm/lute")\n')
		const deps, calls, lines = fakeDeps()

		const code, outcomes = publish.run({ manifests = { MANIFEST }, continueOnError = true }, deps)
		assert.eq(code, 1)
		assert.eq(#calls, 0)
		assert.eq(statuses(outcomes), { "wally:failed", "pesde:failed", "ember:failed", "forest:failed" })
		assert.strContains(outcomes[1].detail :: string, 'require("@weavm/lute") reaches inside dependency "weavm"')
		assert.strContains(outcomes[4].detail :: string, "isn't supported for Forest")
		assert.strContains(table.concat(lines, "\n"), "error: pesde: src/parallel/init.luau:1:")
		assert.eq(read("src/parallel/init.luau"), 'return require("@weavm/lute")\n')
	end)
end)
