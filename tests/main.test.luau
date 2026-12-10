--[[
	lute test tests/main.test.luau

	The command-line entry (src/main.luau): help, version, usage errors and exit codes, and that arguments reach the
	subcommands. Publishing and installing run with fake executables.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const backends = require("../src/backends")
const main = require("../src/main")
const output = require("../src/output")

type Case = { args: { string }, expect: string }

const function runMain(args: { string }, publishDeps: any?, installDeps: any?): (number, string)
	const out, lines = output.capture()
	const code = main.run(args, { out = out, publishDeps = publishDeps, installDeps = installDeps })
	return code, table.concat(lines, "\n")
end

test.suite("main", function(suite)
	suite:case("prints help with no arguments or --help", function(assert)
		for _, args in { {}, { "--help" }, { "-h" } } do
			const code, text = runMain(args)
			assert.eq(code, 0)
			assert.strContains(text, "Usage: pkgtool <command> [options]")
			assert.strContains(text, "publish - Publish packages")
			assert.strContains(text, "setup - Install the defineConfig type definitions")
		end
	end)

	suite:case("prints the version", function(assert)
		const code, text = runMain({ "--version" })
		assert.eq(code, 0)
		assert.eq(text, `plain: {main.TOOL_VERSION}`)
	end)

	suite:case("prints help for each command", function(assert)
		const cases: { Case } = {
			{ args = { "publish", "--help" }, expect = "Usage: pkgtool publish" },
			{ args = { "install", "--help" }, expect = "Usage: pkgtool install [options]" },
			{ args = { "i", "-h" }, expect = "Arguments after '--' are passed on" },
			{ args = { "version", "--help" }, expect = "Usage: pkgtool version" },
			{ args = { "version", "bump", "-h" }, expect = "Usage: pkgtool version bump" },
			{ args = { "version", "upgrade", "-h" }, expect = "Usage: pkgtool version bump" },
			{ args = { "init", "--help" }, expect = "Usage: pkgtool init" },
			{ args = { "setup", "--help" }, expect = "Usage: pkgtool setup" },
		}
		for _, case in cases do
			const code, text = runMain(case.args)
			assert.eq(code, 0)
			assert.strContains(text, case.expect)
		end
	end)

	suite:case("reports usage errors with exit code 2", function(assert)
		const cases: { Case } = {
			{ args = { "bogus" }, expect = "error: Unknown command: bogus" },
			{ args = { "publish", "--nope" }, expect = "error: Unknown argument: nope" },
			{ args = { "publish", "--only", "npm" }, expect = "Unknown package manager 'npm' in --only" },
			{ args = { "install", "--with", "npm" }, expect = "error: Unknown package manager 'npm' in --with" },
			{ args = { "install", "-w", "pesde,wally" }, expect = "installs with one package manager at a time" },
			{ args = { "install", "pesde" }, expect = "use 'pkgtool install --with pesde'" },
			{
				args = { "install", "foo", "--", "bar" },
				expect = "Unexpected argument 'foo'; pass arguments for the manager after '--'",
			},
			{ args = { "version" }, expect = "Usage: pkgtool version" },
			{ args = { "version", "set" }, expect = "'version set' needs the new version" },
			{ args = { "setup", "--config", "luau.json" }, expect = "Unknown config file 'luau.json' in --config" },
			{
				args = { "init", "--config", ".luaurc.json" },
				expect = "Unknown config file '.luaurc.json' in --config",
			},
		}
		for _, case in cases do
			const code, text = runMain(case.args)
			assert.eq(code, 2, table.concat(case.args, " "))
			assert.strContains(text, case.expect)
		end
	end)

	suite:case("passes publish options through", function(assert)
		const out = output.capture()
		const calls: { { string } } = {}
		const publishDeps = {
			out = out,
			env = {},
			backends = backends.BACKENDS,
			findExecutable = function(candidates: { string }): string?
				return candidates[1]
			end,
			run = function(args: { string }): any
				table.insert(calls, args)
				return { ok = true, exitcode = 0, skipped = false }
			end,
		}

		const code =
			runMain({ "publish", "tests/fixtures/validAll.pkg.luau", "-d", "--only", "wally, ember" }, publishDeps)
		assert.eq(code, 0)
		assert.eq(calls, { { "wally", "package", "--list" }, { "embr", "publish", "--target", "roblox", "--dry-run" } })
	end)

	suite:case("passes install options through", function(assert)
		const root = path.format(path.join(path.format(system.tmpdir()), `pkgtool-main-install-{process.pid()}`))
		const manifest = path.format(path.join(root, "default.pkg.luau"))
		fs.createDirectory(root, { makeParents = true })
		fs.writeStringToFile(manifest, fs.readFileToString("tests/fixtures/validAll.pkg.luau"))

		const calls: { { string } } = {}
		const installDeps = {
			out = output.capture(),
			env = {},
			backends = backends.BACKENDS,
			home = path.format(path.join(root, "home")),
			findExecutable = function(candidates: { string }): string?
				return candidates[1]
			end,
			run = function(args: { string }): any
				table.insert(calls, args)
				return { ok = true, exitcode = 0, skipped = false }
			end,
		}

		const code = runMain(
			{ "install", "--with", "pesde", "-m", manifest, "--locked", "--", "--prod", "pesde" },
			nil,
			installDeps
		)
		fs.removeDirectory(root, { recursive = true })
		assert.eq(code, 0)
		assert.eq(calls, { { "pesde", "install", "--locked", "--prod", "pesde" } })
	end)
end)
