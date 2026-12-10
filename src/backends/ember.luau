--[[
	Ember (formerly LPM) backend: renders `ember.toml` and publishes with `embr publish`.
	https://emberpm.dev/docs/manifest

	* `ember.targets` (pkgtool option) limits publishing to those targets (`--target`, repeated).
	* Auth is Ember's own: `EMBER_TOKEN`, GitHub Actions OIDC, or the stored `embr auth login`.
	* Installing runs `embr install` (`--locked` installs exactly what `ember.lock` records).
	* The dry run is Ember's own (`embr publish --dry-run`).
	* The tool must be on PATH as `embr`, not `ember`. The binary picks its mode from its own file name, and under any
	  other name (toolchain managers store it as `ember.exe`) it runs as Ember's tool runner instead of the CLI.
	* The `.pkg.luau` manifest is added to Ember's `target.excludes`, since it is input for pkgtool rather than
	  package content.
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
	"license",
	"logo",
})

const KEY_ORDER = table.freeze({
	[""] = { "package", "target", "indices", "dependencies" },
	package = PACKAGE_FIELDS,
	target = { "environment", "language", "main", "includes", "excludes", "workspace" },
	["dependencies.*"] = { "name", "workspace", "version", "index", "target", "entry" },
} :: { [string]: { string } })

-- Functions --

const function render(resolved: Types.Resolved, context: Types.RenderContext): string
	const m = resolved.manifest
	const target = table.clone(m.target)
	target.excludes = shared.appendUnique(target.excludes, context.sourceFile)

	const document = shared.pruneEmpty({
		package = shared.pick(m, PACKAGE_FIELDS),
		target = target,
		indices = m.indices,
		dependencies = m.dependencies,
	})

	return shared.TOML_HEADER .. toml.serialize(document, { keyOrder = KEY_ORDER })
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
