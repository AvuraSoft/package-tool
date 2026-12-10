--[[
	pesde backend: renders `pesde.toml` and publishes with `pesde publish`.
	https://docs.pesde.dev/reference/manifest/

	* `indices.default` defaults to the public pesde index, and `wally_indices.default` to the public Wally index when
	  any dependency comes from Wally.
	* `pesde.index` (pkgtool option) selects the index to publish to (`--index`).
	* Installing runs `pesde install` (`--locked` fails on an outdated `pesde.lock`).
	* The dry run is pesde's own (`pesde publish --dry-run`), which writes `package.tar.gz`.
	* Only files matched by `includes` are published, so the `.pkg.luau` manifest needs no exclusion.
	* `overrides` and `patches` only affect installs in this project, but are written as given.
	* pesde refuses to publish with an outdated `pesde.lock`, so run `pesde install` after changing dependencies.
	* `pesde publish` (and its dry run) exits with code 0 when publishing fails, printing
	  `error occurred publishing workspace root: <reason>` instead, so its output is checked for that error.
]]

const Types = require("./types")
const shared = require("./shared")
const toml = require("../lib/toml")

-- Constants --
const DEFAULT_INDEX = "https://github.com/pesde-pkg/index"
const DEFAULT_WALLY_INDEX = "https://github.com/UpliftGames/wally-index"

-- Tables whose values are dependency specifiers (overrides may also hold alias strings)
const DEPENDENCY_TABLES = table.freeze({ "dependencies", "peer_dependencies", "dev_dependencies", "overrides" })
const SPECIFIER_ORDER = { "name", "wally", "repo", "workspace", "version", "rev", "path", "index", "target" }

const KEY_ORDER = table.freeze({
	[""] = {
		"name",
		"version",
		"description",
		"license",
		"authors",
		"repository",
		"includes",
		"workspace_members",
		"target",
		"indices",
		"wally_indices",
		"scripts",
		"engines",
		"place",
		"dependencies",
		"peer_dependencies",
		"dev_dependencies",
		"overrides",
		"patches",
	},
	target = { "environment", "lib", "bin", "build_files", "scripts" },
	["dependencies.*"] = SPECIFIER_ORDER,
	["peer_dependencies.*"] = SPECIFIER_ORDER,
	["dev_dependencies.*"] = SPECIFIER_ORDER,
	["overrides.*"] = SPECIFIER_ORDER,
} :: { [string]: { string } })

-- Functions --

--[[
	Returns whether any dependency table has a Wally specifier (`{ wally = ..., version = ... }`).
]]
const function usesWally(m: { [string]: any }): boolean
	for _, tableName in DEPENDENCY_TABLES do
		const dependencies = m[tableName]
		if not dependencies then
			continue
		end

		for _, specifier in dependencies do
			if type(specifier) == "table" and specifier.wally ~= nil then
				return true
			end
		end
	end

	return false
end

const function render(resolved: Types.Resolved, _context: Types.RenderContext): string
	const document = shared.pruneEmpty(resolved.manifest)
	document.indices = shared.withDefault(document.indices, "default", DEFAULT_INDEX)
	if usesWally(document) then
		document.wally_indices = shared.withDefault(document.wally_indices, "default", DEFAULT_WALLY_INDEX)
	end

	return shared.TOML_HEADER .. toml.serialize(document, { keyOrder = KEY_ORDER })
end

const function publishArgs(resolved: Types.Resolved, _env: Types.Env): { string }
	const args = { "publish", "--yes" }
	const index = resolved.options.index
	if index then
		table.insert(args, "--index")
		table.insert(args, index)
	end

	return args
end

const function installArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "install" }
end

const function dryRunArgs(resolved: Types.Resolved, env: Types.Env): { string }
	const args = publishArgs(resolved, env)
	table.insert(args, "--dry-run")
	return args
end

const function outputError(output: string, _dryRun: boolean): string?
	return shared.findLine(output, "error occurred publishing workspace %a+: ")
end

const backend: Types.Backend = {
	id = "pesde",
	displayName = "pesde",
	executables = { "pesde" },
	installHint = "install pesde (e.g. 'rokit add pesde-pkg/pesde')",
	loginHint = "log in with 'pesde auth login'",
	manifestFile = "pesde.toml",
	render = render,
	publishArgs = publishArgs,
	installArgs = installArgs,
	lockedInstallFlag = "--locked",
	dryRunArgs = dryRunArgs,
	dryRunArtifacts = { "package.tar.gz" },
	outputError = outputError,
}

return table.freeze(backend)
