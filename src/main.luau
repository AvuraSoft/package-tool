--[[
	pkgtool's command-line entry: parses arguments and dispatches to a subcommand.

	`run` returns an exit code instead of exiting, so tests can drive the whole CLI. Exit codes: 0 success, 1 failure,
	2 usage error.
]]

const CoreTypes = require("./core/types")
const ansiFormat = require("./lib/ansiFormat")
const cli = require("./lib/cli")
const commands = require("./commands")
const initialize = require("./subcommands/initialize")
const install = require("./subcommands/install")
const meta = require("./meta")
const output = require("./output")
const publish = require("./subcommands/publish")
const setup = require("./subcommands/setup")
const version = require("./subcommands/version")

-- Types --
export type Deps = {
	out: output.Output,
	--- Overrides for the publish subcommand's dependencies, for tests
	publishDeps: publish.Deps?,
	--- Overrides for the install subcommand's dependencies, for tests
	installDeps: install.Deps?,
}

-- Constants --
const TOOL_VERSION = meta.TOOL_VERSION
const USAGE_ERROR = 2

-- Functions --

const function banner(): string
	return `{ansiFormat.colorForeground("AvuraSoft Package Tool", "Bright Green")} ({TOOL_VERSION})\n\z
		Publishes Luau packages to Wally, pesde, Ember and Forest from one .pkg.luau manifest.`
end

const function help(parser: cli.Parser, usageName: string, description: string?): string
	const parts = { banner(), "" }
	if description then
		table.insert(parts, description)
		table.insert(parts, "")
	end
	table.insert(parts, parser:usage(usageName))
	table.insert(parts, "")
	table.insert(parts, parser:help())

	return table.concat(parts, "\n")
end

--[[
	Parses a comma-separated manager list, returning nil and an error for unknown ids.
]]
const function parseManagers(value: string?, flag: string): ({ CoreTypes.ManagerId }?, string?)
	if value == nil then
		return nil, nil
	end

	const ids: { CoreTypes.ManagerId } = {}
	for id in string.gmatch(value, "[^,%s]+") do
		if not table.find(CoreTypes.MANAGERS, id :: any) then
			return nil, `Unknown package manager '{id}' in --{flag} (expected {table.concat(CoreTypes.MANAGERS, ", ")})`
		end
		table.insert(ids, id :: CoreTypes.ManagerId)
	end

	return ids, nil
end

--[[
	Parses `--config`, accepting the file name with or without its leading dot.
]]
const function parseConfigFile(value: string?): (setup.ConfigFile?, string?)
	if value == nil then
		return nil, nil
	end

	const name = if string.sub(value, 1, 1) == "." then value else `.{value}`
	if name == setup.LUAURC or name == setup.CONFIG_LUAU then
		return name :: setup.ConfigFile, nil
	end

	return nil, `Unknown config file '{value}' in --config (expected {setup.LUAURC} or {setup.CONFIG_LUAU})`
end

const function runPublish(parsers: commands.Parsers, deps: Deps): number
	const p = parsers.publish
	if p:has("help") then
		deps.out.plain(help(p, "pkgtool publish"))
		return 0
	end

	const only, onlyError = parseManagers(p:get("only"), "only")
	const skip, skipError = parseManagers(p:get("skip"), "skip")
	if onlyError or skipError then
		deps.out.error((onlyError or skipError) :: string)
		return USAGE_ERROR
	end

	const manifests = table.clone(p:variadics())
	if #manifests == 0 then
		manifests[1] = commands.DEFAULT_MANIFEST
	end

	const code = publish.run({
		manifests = manifests,
		dryRun = p:has("dry-run"),
		continueOnError = p:has("continue"),
		only = only,
		skip = skip,
		restoreBackups = p:has("restore-backups"),
	}, deps.publishDeps)

	return code
end

const function runInstall(parsers: commands.Parsers, deps: Deps): number
	const p = parsers.install
	if p:has("help") then
		deps.out.plain(
			help(p, "pkgtool install", "Arguments after '--' are passed on to the manager's install command.")
		)
		return 0
	end

	-- The parser forwards stray words as well as those after `--`, which come last; only the latter go to the manager
	const extraArgs = p:passthrough()
	const forwarded = p:forwarded() or {}
	if #forwarded > #extraArgs then
		const word = forwarded[1]
		const hint = if table.find(CoreTypes.MANAGERS, word :: any)
			then `; to install with {word}, use 'pkgtool install --with {word}'`
			else "; pass arguments for the manager after '--'"
		deps.out.error(`Unexpected argument '{word}'{hint}`)
		return USAGE_ERROR
	end

	const managers, managerError = parseManagers(p:get("with"), "with")
	if managerError then
		deps.out.error(managerError)
		return USAGE_ERROR
	elseif managers and #managers ~= 1 then
		deps.out.error("'pkgtool install' installs with one package manager at a time")
		return USAGE_ERROR
	end

	return install.run({
		manifest = p:get("manifest") or commands.DEFAULT_MANIFEST,
		manager = if managers then managers[1] else nil,
		locked = p:has("locked"),
		force = p:has("force"),
		extraArgs = extraArgs,
	}, deps.installDeps)
end

const function runVersion(parsers: commands.Parsers, deps: Deps): number
	const name, sub = parsers.version:selected()
	if not name or not sub or parsers.version:has("help") then
		deps.out.plain(help(parsers.version, "pkgtool version", "Change the version in a manifest."))
		return if parsers.version:has("help") then 0 else USAGE_ERROR
	end

	if sub:has("help") then
		deps.out.plain(help(sub, `pkgtool version {name}`))
		return 0
	end

	const action = name :: version.Action
	const argument = if action == "set" then sub:get("version") else sub:get("change")
	if action == "set" and argument == nil then
		deps.out.error("'version set' needs the new version, e.g. 'pkgtool version set 2.0.0'")
		return USAGE_ERROR
	end

	return version.run({
		action = action,
		manifest = sub:get("manifest") or commands.DEFAULT_MANIFEST,
		argument = argument,
		pre = if action == "bump" then sub:get("pre") else nil,
		dryRun = sub:has("dry-run"),
	}, { out = deps.out })
end

const function runInit(parsers: commands.Parsers, deps: Deps): number
	if parsers.init:has("help") then
		deps.out.plain(help(parsers.init, "pkgtool init"))
		return 0
	end

	const config, configError = parseConfigFile(parsers.init:get("config"))
	if configError then
		deps.out.error(configError)
		return USAGE_ERROR
	end

	return initialize.run({ force = parsers.init:has("force"), config = config }, { out = deps.out })
end

const function runSetup(parsers: commands.Parsers, deps: Deps): number
	if parsers.setup:has("help") then
		deps.out.plain(help(parsers.setup, "pkgtool setup"))
		return 0
	end

	const config, configError = parseConfigFile(parsers.setup:get("config"))
	if configError then
		deps.out.error(configError)
		return USAGE_ERROR
	end

	return setup.run({ force = parsers.setup:has("force"), config = config }, { out = deps.out })
end

--[[
	Runs pkgtool with the given arguments (without the program name).

	@return The process exit code.
]]
const function run(args: { string }, deps: Deps?): number
	const d: Deps = deps or { out = output.console() }
	const parsers = commands.build()

	const ok, err = pcall(parsers.root.parse, parsers.root, args)
	if not ok then
		-- Drop the `file:line:` prefix the parser's assertions add
		d.out.error((string.gsub(tostring(err), "^[^\n]-:%d+: ", "")))
		d.out.plain("Run 'pkgtool --help' for usage.")
		return USAGE_ERROR
	end

	const root = parsers.root
	if root:has("version") then
		d.out.plain(TOOL_VERSION)
		return 0
	end

	const name = root:selected()
	if name == "publish" then
		return runPublish(parsers, d)
	elseif name == "install" then
		return runInstall(parsers, d)
	elseif name == "version" then
		return runVersion(parsers, d)
	elseif name == "init" then
		return runInit(parsers, d)
	elseif name == "setup" then
		return runSetup(parsers, d)
	end

	d.out.plain(help(root, "pkgtool"))
	return if root:has("help") or #args == 0 then 0 else USAGE_ERROR
end

return table.freeze({
	TOOL_VERSION = TOOL_VERSION,
	run = run,
})
