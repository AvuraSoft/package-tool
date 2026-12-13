--[[
	Ember (formerly LPM) backend: renders `ember.toml` and publishes with `embr publish`.
	https://emberpm.dev/docs/manifest

	* `ember.targets` (pkgtool option) limits publishing to those targets (`--target`, repeated).
	* Auth is Ember's own: `EMBER_TOKEN`, GitHub Actions OIDC, or the stored `embr auth login`.
	* Installing runs `embr install` (`--locked` installs exactly what `ember.lock` records).
	* The dry run is Ember's own (`embr publish --dry-run`).
	* The tool must be on PATH as `embr`, not `ember`. The binary picks its mode from its own file name, and under any
	  other name (toolchain managers store it as `ember.exe`) it runs as Ember's tool runner instead of the CLI.
	* The `.pkg.luau` manifest is added to Ember's `target.excludes` (every target's, for a target list), since it
	  is input for pkgtool rather than package content.
	* Field names use '_' where Ember's keys use '-' (`dev_dependencies` is written as `dev-dependencies`, and so on
	  for `peer_dependencies`, `feature_files`, `default_features`, and the `studio` and `config` keys).
	* A `target` list is written as a TOML array of tables, one `target` table per element.
]]

const Types = require("./types")
const shared = require("./shared")
const toml = require("../lib/toml")

-- Constants --
const PACKAGE_FIELDS = table.freeze({
	"name",
	"version",
	"description",
	"authors",
	"repository",
	"homepage",
	"license",
	"logo",
	"visibility",
})

--- Tables of dependency specifiers, by their pkgtool name (`overrides` values may also be alias strings)
const SPECIFIER_TABLES = table.freeze({
	dependencies = "dependencies",
	dev_dependencies = "dev-dependencies",
	peer_dependencies = "peer-dependencies",
	overrides = "overrides",
} :: { [string]: string })

--- Other top-level tables written as given, by their pkgtool name
const PLAIN_TABLES = table.freeze({
	indices = "indices",
	feature_files = "feature-files",
	patches = "patches",
	mirrors = "mirrors",
	tools = "tools",
	scripts = "scripts",
	highlight = "highlight",
} :: { [string]: string })

--- pkgtool field names use '_' where Ember's keys use '-'
const SPECIFIER_KEYS = table.freeze({ default_features = "default-features" } :: { [string]: string })
const STUDIO_KEYS = table.freeze({
	sync_dir = "sync-dir",
	roblox_packages = "roblox-packages",
	server_packages = "server-packages",
} :: { [string]: string })
const CONFIG_KEYS = table.freeze({
	roblox_packages_out = "roblox-packages-out",
	server_packages_out = "server-packages-out",
	lune_packages_out = "lune-packages-out",
	luau_packages_out = "luau-packages-out",
	lute_packages_out = "lute-packages-out",
	seal_packages_out = "seal-packages-out",
	zune_packages_out = "zune-packages-out",
	definition_files = "definition-files",
} :: { [string]: string })

const SPECIFIER_ORDER = {
	"name",
	"workspace",
	"path",
	"git",
	"rev",
	"tag",
	"branch",
	"version",
	"channel",
	"index",
	"key",
	"target",
	"entry",
	"optional",
	"features",
	"default-features",
}

const KEY_ORDER = table.freeze({
	[""] = {
		"package",
		"target",
		"indices",
		"dependencies",
		"dev-dependencies",
		"peer-dependencies",
		"features",
		"feature-files",
		"overrides",
		"patches",
		"mirrors",
		"workspace",
		"tools",
		"scripts",
		"studio",
		"config",
		"highlight",
	},
	package = PACKAGE_FIELDS,
	-- A [[target]] list orders each element by this path too
	target = {
		"environment",
		"language",
		"main",
		"includes",
		"excludes",
		"definitions",
		"requires",
		"workspace",
	},
	["dependencies.*"] = SPECIFIER_ORDER,
	["dev-dependencies.*"] = SPECIFIER_ORDER,
	["peer-dependencies.*"] = SPECIFIER_ORDER,
	["overrides.*"] = SPECIFIER_ORDER,
	["workspace.dependencies.*"] = SPECIFIER_ORDER,
	["feature-files.*"] = { "entry", "files" },
	mirrors = { "wally", "pesde", "forest" },
	["mirrors.*"] = { "name", "index" },
	studio = { "universe", "place", "file", "sync", "sync-dir", "roblox-packages", "server-packages" },
	config = {
		"requires",
		"roblox-packages-out",
		"server-packages-out",
		"lune-packages-out",
		"luau-packages-out",
		"lute-packages-out",
		"seal-packages-out",
		"zune-packages-out",
		"aliases",
		"definition-files",
	},
} :: { [string]: { string } })

-- Functions --

--[[
	Returns the specifiers in `dependencies` with their keys renamed to Ember's. Alias strings (overrides) are kept.
]]
const function renameSpecifiers(dependencies: { [string]: any }?): { [string]: any }?
	if dependencies == nil then
		return nil
	end

	const out: { [string]: any } = {}
	for alias, specifier in dependencies do
		out[alias] = if type(specifier) == "table" then shared.renameKeys(specifier, SPECIFIER_KEYS) else specifier
	end

	return out
end

--[[
	Returns the target (or each target of a list) with the source manifest added to its excludes.
]]
const function withExcludes(target: { [any]: any }, sourceFile: string): { [any]: any }
	if target[1] == nil then
		const out = table.clone(target)
		out.excludes = shared.appendUnique(out.excludes, sourceFile)
		return out
	end

	const out = {}
	for i, element in target do
		out[i] = withExcludes(element, sourceFile)
	end

	return out
end

const function render(resolved: Types.Resolved, context: Types.RenderContext): string
	const m = resolved.manifest
	const document: { [string]: any } = {
		package = shared.pick(m, PACKAGE_FIELDS),
		target = withExcludes(m.target, context.sourceFile),
	}

	for field, key in SPECIFIER_TABLES do
		document[key] = renameSpecifiers(m[field])
	end
	for field, key in PLAIN_TABLES do
		document[key] = m[field]
	end
	if m.workspace then
		document.workspace = { dependencies = renameSpecifiers(m.workspace.dependencies) }
	end
	if m.studio then
		document.studio = shared.renameKeys(m.studio, STUDIO_KEYS)
	end
	if m.config then
		document.config = shared.renameKeys(m.config, CONFIG_KEYS)
	end

	const pruned = shared.pruneEmpty(document)
	-- A feature may turn on nothing (e.g. one that only gates `feature-files`), so empty lists are kept
	if m.features and next(m.features) then
		pruned.features = m.features
	end

	return shared.TOML_HEADER .. toml.serialize(pruned, { keyOrder = KEY_ORDER })
end

const function publishArgs(resolved: Types.Resolved, _env: Types.Env): { string }
	const args = { "publish" }
	for _, target in resolved.options.targets or {} do
		table.insert(args, "--target")
		table.insert(args, target)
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

const backend: Types.Backend = {
	id = "ember",
	displayName = "Ember",
	executables = { "embr" },
	installHint = "install Ember with its installer (https://emberpm.dev/docs/installation) so 'embr' is on PATH; \z
		a toolchain-managed install does not work, since the binary only acts as the CLI when it is named 'embr'",
	manifestFile = "ember.toml",
	render = render,
	publishArgs = publishArgs,
	installArgs = installArgs,
	lockedInstallFlag = "--locked",
	dryRunArgs = dryRunArgs,
}

return table.freeze(backend)
