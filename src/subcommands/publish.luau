--[[
	`pkgtool publish`: publishes packages described by `.pkg.luau` manifests to every configured package manager.

	For each manifest: load, validate (errors abort that manifest, warnings are shown), resolve each manager section,
	then for each manager in order (wally, pesde, ember, forest) that should be published:
	1. Check for problems the manager would hit (`preflight`).
	2. With `rewriteRequires`, rewrite the package's requires of its dependencies for the manager's install layout
	   (see `src/core/requires.luau`). Problems found there fail the manager before anything is staged; alias problems
	   that would only show in installed copies on Roblox are warnings.
	3. Write its manifest file next to the `.pkg.luau`, and the rewritten source files over the originals, only while
	   its command runs (see `src/lib/staging.luau`), and find its executable from the manifest's directory with those
	   files in place.
	4. Run its publish command, or its own dry run with `--dry-run` (managers without one print the manifest instead).
	   A command fails when it exits with a non-zero code, or when its output shows an error (`outputError`, for
	   managers that exit with code 0 on failure).

	A failure stops everything that follows unless `--continue` is given. A summary is printed at the end.

	Backups of existing manifest files left by a killed run block publishing until restored with `--restore-backups`.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")

const BackendTypes = require("../backends/types")
const CoreTypes = require("../core/types")
const backends = require("../backends")
const exec = require("../lib/exec")
const loader = require("../core/loader")
const output = require("../output")
const requires = require("../core/requires")
const resolve = require("../core/resolve")
const staging = require("../lib/staging")
const validate = require("../core/validate")

-- Types --
type ManagerId = CoreTypes.ManagerId

export type PublishOptions = {
	--- Paths to `.pkg.luau` manifests
	manifests: { string },
	dryRun: boolean?,
	--- Keep going after a failure
	continueOnError: boolean?,
	--- Only publish to these managers
	only: { ManagerId }?,
	--- Never publish to these managers
	skip: { ManagerId }?,
	--- Restore leftover backups of generated manifests instead of publishing
	restoreBackups: boolean?,
}

--- Everything that touches the outside world, replaceable in tests
export type Deps = {
	out: output.Output,
	env: { [string]: string },
	backends: { [ManagerId]: BackendTypes.Backend },
	--- Returns the executable, or nil plus why an installed candidate failed (nil if none is installed)
	findExecutable: (candidates: { string }, cwd: string?) -> (string?, string?),
	run: (args: { string }, options: exec.RunOptions?) -> exec.RunResult,
}

export type Status = "published" | "dry run" | "skipped" | "failed" | "restored"

export type Outcome = {
	manifest: string,
	--- nil for outcomes that concern the whole manifest
	manager: ManagerId?,
	status: Status,
	detail: string?,
}

type Context = {
	options: PublishOptions,
	deps: Deps,
	outcomes: { Outcome },
	--- Set after a failure without --continue, so nothing else runs
	stopped: boolean,
}

-- Functions --

const function defaultDeps(): Deps
	return {
		out = output.console(),
		env = process.env,
		backends = backends.BACKENDS,
		findExecutable = exec.findExecutable,
		run = exec.run,
	}
end

const function record(ctx: Context, manifest: string, manager: ManagerId?, status: Status, detail: string?)
	table.insert(ctx.outcomes, { manifest = manifest, manager = manager, status = status, detail = detail })
	if status == "failed" and not ctx.options.continueOnError then
		ctx.stopped = true
	end
end

const function isSelected(options: PublishOptions, id: ManagerId): (boolean, string?)
	if options.only and not table.find(options.only, id) then
		return false, "not selected with --only"
	elseif options.skip and table.find(options.skip, id) then
		return false, "excluded with --skip"
	end

	return true, nil
end

--[[
	Removes files a dry run created, keeping those that existed before.
]]
const function cleanArtifacts(dir: string, artifacts: { string }, existedBefore: { [string]: boolean })
	for _, name in artifacts do
		const filePath = path.format(path.join(dir, name))
		if not existedBefore[name] and fs.exists(filePath) then
			fs.remove(filePath)
		end
	end
end

--[[
	Returns the lines of `<dir>/.gitignore` as Wally reads them (line endings stripped, nothing else), or nil.
]]
const function readGitignore(dir: string): { string }?
	const filePath = path.format(path.join(dir, ".gitignore"))
	if not fs.exists(filePath) then
		return nil
	end

	const text = string.gsub(fs.readFileToString(filePath), "\r\n", "\n")
	const lines = string.split(text, "\n")
	-- A trailing newline doesn't start another line
	if lines[#lines] == "" then
		table.remove(lines)
	end

	return lines
end

--[[
	Publishes (or dry runs) one resolved manifest with its manager, recording the outcome.
]]
const function publishTarget(ctx: Context, manifest: string, dir: string, sourceFile: string, r: CoreTypes.Resolved)
	const deps, options, out = ctx.deps, ctx.options, ctx.deps.out
	const backend = deps.backends[r.manager]
	const label = backend.displayName

	-- Problems the manager would hit
	if backend.preflight then
		const problems = backend.preflight(r, deps.env)
		if #problems > 0 then
			for _, problem in problems do
				out.error(`{label}: {problem}`)
			end
			record(ctx, manifest, r.manager, "failed", problems[1])
			return
		end
	end

	-- Requires of dependencies, rewritten for this manager's install layout
	local sourceFiles: { staging.File } = {}
	if r.options.rewriteRequires then
		const plan = requires.plan(dir, r)
		for _, alias in plan.kept do
			out.verbose(`{label}: left {alias} requires as they are (not a dependency)`)
		end
		for _, warning in plan.warnings do
			out.warn(`{label}: {warning}`)
		end
		if #plan.errors > 0 then
			for _, problem in plan.errors do
				out.error(`{label}: {problem}`)
			end
			record(ctx, manifest, r.manager, "failed", plan.errors[1])
			return
		end

		for _, change in plan.changes do
			out.verbose(`{label}: {change.file}:{change.line}: "{change.from}" -> "{change.to}"`)
		end
		out.info(`{label}: rewrote {#plan.changes} require(s) in {#plan.files} file(s) for its install layout`)
		sourceFiles = plan.files
	end

	const contents = backend.render(r, { sourceFile = sourceFile, gitignore = readGitignore(dir) })
	const secrets = if backend.secrets then backend.secrets(r, deps.env) else {}

	-- Finds the executable, recording a failure when there is none
	const function locate(): string?
		const executable, failure = deps.findExecutable(backend.executables, dir)
		if executable then
			return executable
		end

		const tried = table.concat(backend.executables, "' or '")
		if failure then
			-- It's installed, but failed even to print its version
			out.error(`{label}: '{tried}' could not be run from {dir}: {failure}`)
			record(ctx, manifest, r.manager, "failed", `'{tried}' could not be run from {dir}`)
		else
			const message = `'{tried}' could not be run from {dir}; {backend.installHint}`
			out.error(`{label}: {message}`)
			record(ctx, manifest, r.manager, "failed", message)
		end
		return nil
	end

	-- Dry run without a native dry run: show what would be published
	if options.dryRun and not backend.dryRunArgs then
		const executable = locate()
		if not executable then
			return
		end

		out.info(`{label}: {backend.manifestFile} that would be published:`)
		out.plain(contents)
		const args = { executable, table.unpack(backend.publishArgs(r, deps.env)) }
		out.info(`{label}: would run '{exec.formatCommand(args, secrets)}' (no dry run available)`)
		record(ctx, manifest, r.manager, "dry run", "manifest printed")
		return
	end

	const commandArgs = if options.dryRun
		then (backend.dryRunArgs :: any)(r, deps.env)
		else backend.publishArgs(r, deps.env)

	-- Remember which dry-run artifacts already exist, so only new ones are removed
	const artifacts = (options.dryRun and backend.dryRunArtifacts) or {}
	const existedBefore: { [string]: boolean } = {}
	for _, name in artifacts do
		existedBefore[name] = fs.exists(path.format(path.join(dir, name)))
	end

	-- The executable is looked for with the generated manifest in place, since some managers read it even to print
	-- their version (pesde fails on an outdated or invalid `pesde.toml` the generated one replaces)
	const staged: { staging.File } = { { name = backend.manifestFile, contents = contents } }
	table.move(sourceFiles, 1, #sourceFiles, 2, staged)
	local command = ""
	const ok, result = pcall(staging.withFiles, dir, staged, function(): exec.RunResult?
		const executable = locate()
		if not executable then
			return nil
		end

		const args = { executable, table.unpack(commandArgs) }
		command = exec.formatCommand(args, secrets)
		out.info(`{label}: {command}`)
		return deps.run(args, { cwd = dir, secrets = secrets })
	end)
	cleanArtifacts(dir, artifacts, existedBefore)

	if not ok then
		const message = tostring(result)
		out.error(`{label}: {message}`)
		record(ctx, manifest, r.manager, "failed", message)
		return
	elseif result == nil then
		-- Not found, already recorded
		return
	end

	const runOutput = result.output or ""
	if runOutput ~= "" then
		out.plain(runOutput)
	end

	if not result.ok then
		const message = `'{command}' exited with code {result.exitcode}`
		out.error(`{label}: {message}`)
		record(ctx, manifest, r.manager, "failed", message)
		return
	end

	-- Some managers exit with code 0 even when publishing fails
	const reported = if backend.outputError then backend.outputError(runOutput, options.dryRun == true) else nil
	if reported then
		const message = `'{command}' failed: {reported}`
		out.error(`{label}: {message}`)
		record(ctx, manifest, r.manager, "failed", message)
		return
	end

	record(ctx, manifest, r.manager, if options.dryRun then "dry run" else "published", nil)
end

--[[
	Restores leftover backups with `--restore-backups`, otherwise reports them.

	@return Whether publishing may continue.
]]
const function checkBackups(ctx: Context, manifest: string, dir: string): boolean
	const out = ctx.deps.out
	const stale = staging.findStaleBackups(dir)

	if ctx.options.restoreBackups then
		for _, fileName in stale do
			staging.restoreStale(dir, fileName)
			out.success(`Restored {fileName} in {dir}`)
		end
		if #stale == 0 then
			out.info(`No backups to restore for {dir}`)
		end
		record(ctx, manifest, nil, "restored", `{#stale} file(s)`)
		return false
	end

	if #stale > 0 then
		const message =
			`a previous run left backups of {table.concat(stale, ", ")} in \z
			{staging.backupDirectory(dir)}; run 'pkgtool publish --restore-backups' to restore them`
		out.error(`{manifest}: {message}`)
		record(ctx, manifest, nil, "failed", message)
		return false
	end

	return true
end

const function publishManifest(ctx: Context, manifest: string)
	const out = ctx.deps.out
	const dir = path.format(path.dirname(manifest))
	const sourceFile = path.basename(manifest) or manifest

	if not checkBackups(ctx, manifest, dir) then
		return
	end

	const loaded, loadError = loader.load(manifest)
	if not loaded then
		out.error(loadError :: string)
		record(ctx, manifest, nil, "failed", "could not be loaded")
		return
	end

	const report = validate.validate(loaded)
	for _, warning in report.warnings do
		out.warn(`{manifest}: {warning}`)
	end
	if #report.errors > 0 then
		for _, message in report.errors do
			out.error(`{manifest}: {message}`)
		end
		record(ctx, manifest, nil, "failed", `{#report.errors} validation error(s)`)
		return
	end

	const resolved, resolveErrors = resolve.resolve(loaded)
	if #resolveErrors > 0 then
		for _, message in resolveErrors do
			out.error(`{manifest}: {message}`)
		end
		record(ctx, manifest, nil, "failed", resolveErrors[1])
		return
	end

	if #resolved == 0 then
		out.warn(`{manifest}: no package manager sections (wally, pesde, ember, forest), nothing to publish`)
		record(ctx, manifest, nil, "skipped", "no package manager sections")
		return
	end

	for _, r in resolved do
		-- Why a manager is skipped regardless of failures comes first, so the summary gives the real reason
		const selected, reason = isSelected(ctx.options, r.manager)
		if not selected then
			record(ctx, manifest, r.manager, "skipped", reason)
		elseif not r.publish then
			record(ctx, manifest, r.manager, "skipped", "private (publish = false)")
		elseif ctx.stopped then
			record(ctx, manifest, r.manager, "skipped", "not attempted after an earlier failure")
		else
			publishTarget(ctx, manifest, dir, sourceFile, r)
		end
	end
end

const function printSummary(ctx: Context)
	const out = ctx.deps.out
	out.plain("")
	out.info("Summary:")
	for _, outcome in ctx.outcomes do
		const target = if outcome.manager
			then `{outcome.manifest} -> {ctx.deps.backends[outcome.manager].displayName}`
			else outcome.manifest
		const line = `  {target}: {outcome.status}{if outcome.detail then ` ({outcome.detail})` else ""}`
		if outcome.status == "failed" then
			out.error(line)
		elseif outcome.status == "skipped" then
			out.verbose(line)
		else
			out.success(line)
		end
	end
end

--[[
	Runs the subcommand.

	@return The process exit code (0 when nothing failed, otherwise 1), and what happened per manifest and manager.
]]
const function run(options: PublishOptions, deps: Deps?): (number, { Outcome })
	const ctx: Context = {
		options = options,
		deps = deps or defaultDeps(),
		outcomes = {},
		stopped = false,
	}

	for _, manifest in options.manifests do
		if ctx.stopped then
			record(ctx, manifest, nil, "skipped", "not attempted after an earlier failure")
			continue
		end
		publishManifest(ctx, manifest)
	end

	printSummary(ctx)

	for _, outcome in ctx.outcomes do
		if outcome.status == "failed" then
			return 1, ctx.outcomes
		end
	end

	return 0, ctx.outcomes
end

return table.freeze({
	defaultDeps = defaultDeps,
	run = run,
})
