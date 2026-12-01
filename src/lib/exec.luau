--[[
	Runs package manager commands.

	Output is captured and returned rather than passed through, because some managers exit with code 0 when publishing
	fails and the failure can only be found in what they printed (see `outputError` in the backends). Commands
	therefore can't prompt for input; pkgtool passes each manager's non-interactive flags. In dry-run mode the command
	is returned without being run.

	Example:
	```luau
	if not exec.isAvailable("wally") then
		print("wally is not installed or not on PATH")
	end

	const result = exec.run({ "wally", "publish" }, { cwd = "packages/foo" })
	print(result.output, result.ok, result.exitcode)
	```
]]

const process = require("@std/process")

-- Types --
export type RunOptions = {
	--- Working directory for the command, defaults to the current directory
	cwd: string?,
	--- Don't run the command
	dryRun: boolean?,
	--- Values to hide when printing the command, e.g. tokens
	secrets: { string }?,
}

export type RunResult = {
	ok: boolean,
	exitcode: number,
	--- Whether the command was not run (dry run)
	skipped: boolean,
	--- What the command wrote to stdout followed by stderr, without trailing newlines; nil when it wasn't run
	output: string?,
}

-- Functions --

--[[
	Quotes an argument for display when it contains spaces or quotes.
]]
const function quote(arg: string): string
	if arg ~= "" and not string.find(arg, "[%s\"']") then
		return arg
	end

	const escaped = string.gsub(arg, '"', '\\"')
	return `"{escaped}"`
end

--[[
	Formats a command for display, replacing any `secrets` with `***`.
]]
const function formatCommand(args: { string }, secrets: { string }?): string
	const parts: { string } = {}
	for i, arg in args do
		const hidden = secrets ~= nil and table.find(secrets, arg) ~= nil
		parts[i] = if hidden then "***" else quote(arg)
	end

	return table.concat(parts, " ")
end

--[[
	Joins captured streams, dropping empty ones and trailing whitespace.
]]
const function joinOutput(stdout: string, stderr: string): string
	const parts: { string } = {}
	for _, text in { stdout, stderr } do
		const trimmed = string.gsub(text, "%s+$", "")
		if trimmed ~= "" then
			table.insert(parts, trimmed)
		end
	end

	return table.concat(parts, "\n")
end

--[[
	Runs `executable --version` from `cwd`.

	The exit code matters as well as whether the process starts: toolchain shims (e.g. Rokit) start fine but fail when
	the tool isn't configured for the directory, so check from the directory the command will run in. Some tools fail
	even then (pesde reads `pesde.toml` from its directory for every command), so the failure is described.

	@return Whether it ran successfully, and if it started but failed, a description of the failure.
]]
const function probe(executable: string, cwd: string?): (boolean, string?)
	const options: process.ProcessRunOptions = { cwd = cwd }
	const ok, result = pcall(process.run, { executable, "--version" }, options)
	if not ok then
		return false, nil
	elseif result.ok then
		return true, nil
	end

	const captured = joinOutput(result.stdout, result.stderr)
	const detail = `'{executable} --version' exited with code {result.exitcode}`
	return false, if captured ~= "" then `{detail}:\n{captured}` else detail
end

--[[
	Returns whether `executable --version` runs successfully from `cwd` (see `probe`).
]]
const function isAvailable(executable: string, cwd: string?): boolean
	return (probe(executable, cwd))
end

--[[
	Returns the first of `candidates` that `isAvailable` from `cwd`, or nil if none is.

	@return The executable, or nil plus a description of why the first candidate that started failed (nil when none
	could be started at all, meaning none is installed).
]]
const function findExecutable(candidates: { string }, cwd: string?): (string?, string?)
	local firstFailure: string? = nil
	for _, candidate in candidates do
		const ok, failure = probe(candidate, cwd)
		if ok then
			return candidate, nil
		end
		firstFailure = firstFailure or failure
	end

	return nil, firstFailure
end

--[[
	Runs a command and captures its output.

	Errors if the executable can't be started; check with `isAvailable` first for a friendlier message.
]]
const function run(args: { string }, options: RunOptions?): RunResult
	const opts: RunOptions = options or {}
	if opts.dryRun then
		return { ok = true, exitcode = 0, skipped = true }
	end

	const result = process.run(args, { cwd = opts.cwd })
	return {
		ok = result.ok,
		exitcode = result.exitcode,
		skipped = false,
		output = joinOutput(result.stdout, result.stderr),
	}
end

return table.freeze({
	formatCommand = formatCommand,
	isAvailable = isAvailable,
	findExecutable = findExecutable,
	run = run,
})
