--[[
	lute test tests/lib/exec.test.luau

	Running package manager commands (src/lib/exec.luau): command formatting, availability checks, dry runs and exit
	codes. Run from the repository root (uses `lute` itself as the child process).
]]

const test = require("@std/test")

const exec = require("../../src/lib/exec")

test.suite("exec", function(suite)
	suite:case("formats commands with quoting and hidden secrets", function(assert)
		assert.eq(exec.formatCommand({ "wally", "publish" }), "wally publish")
		assert.eq(exec.formatCommand({ "tool", "a b", 'say "hi"', "" }), 'tool "a b" "say \\"hi\\"" ""')
		assert.eq(
			exec.formatCommand({ "wally", "publish", "--token", "abc123" }, { "abc123" }),
			"wally publish --token ***"
		)
	end)

	suite:case("detects available executables", function(assert)
		assert.eq(exec.isAvailable("lute"), true)
		assert.eq(exec.isAvailable("pkgtool-definitely-missing-executable"), false)
	end)

	suite:case("finds the first available executable", function(assert)
		assert.eq(exec.findExecutable({ "pkgtool-definitely-missing-executable", "lute" }), "lute")

		-- Nothing could be started, so there is no failure to describe
		const found, failure = exec.findExecutable({ "pkgtool-definitely-missing-executable" })
		assert.eq(found, nil)
		assert.eq(failure, nil)
	end)

	suite:case("dry runs do not run the command", function(assert)
		const result = exec.run({ "pkgtool-definitely-missing-executable" }, { dryRun = true })
		assert.eq(result, { ok = true, exitcode = 0, skipped = true })
	end)

	suite:case("reports exit codes", function(assert)
		const result = exec.run({ "lute", "run", "tests/fixtures/exitCode.luau" })
		assert.eq(result, { ok = false, exitcode = 3, skipped = false, output = "about to exit" })
	end)
end)
