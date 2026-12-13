--[[
	Forest backend: renders `forest.json` and publishes with `forest publish --yes`.
	https://docs.forest.dev/concepts/manifest

	* Installing runs `forest install` (`--frozen` installs exactly what `forest-lock.json` pins).
	* Forest has no dry run, so a dry run prints the rendered `forest.json` instead.
	* `forest publish` needs a stored `forest login` and refuses to run while `FOREST_TOKEN` is set (API tokens are
	  read-only), which `preflight` checks before anything is staged.
	* The tool is found as `forest` (Forest's installer) or `forest-cli` (Rokit's default alias).
	* `mounts`, `overrides` and `excludes` only affect installs in this project (Forest publishes only the default
	  mount), but are written as given.
]]

const Types = require("./types")
const orderedJson = require("../lib/orderedJson")

-- Constants --
const TOKEN_ENV = "FOREST_TOKEN"

const FIELDS = table.freeze({
	"author",
	"name",
	"version",
	"description",
	"platform",
	"license",
	"root",
	"packagesDir",
	"visibility",
	"dependencies",
	"mounts",
	"overrides",
	"excludes",
})

const DEPENDENCY_ORDER = { "version", "alias" }

const KEY_ORDER = table.freeze({
	[""] = FIELDS,
	["dependencies.*"] = DEPENDENCY_ORDER,
} :: { [string]: { string } })

-- Functions --

const function render(resolved: Types.Resolved, _context: Types.RenderContext): string
	const m = resolved.manifest

	-- Each mount's dependencies are ordered like the top-level ones (mount paths have no '.')
	local keyOrder = KEY_ORDER
	if m.mounts then
		keyOrder = table.clone(KEY_ORDER)
		for path in m.mounts do
			keyOrder[`mounts.{path}.dependencies.*`] = DEPENDENCY_ORDER
		end
	end

	return orderedJson.serialize(m, keyOrder)
end

const function publishArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "publish", "--yes" }
end

const function installArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "install" }
end

const function preflight(_resolved: Types.Resolved, env: Types.Env): { string }
	if env[TOKEN_ENV] ~= nil then
		return {
			`Forest refuses to publish while {TOKEN_ENV} is set (Forest tokens are read-only); unset it and log in \z
			with 'forest login'`,
		}
	end

	return {}
end

const backend: Types.Backend = {
	id = "forest",
	displayName = "Forest",
	executables = { "forest", "forest-cli" },
	installHint = "install the Forest CLI (e.g. 'rokit add Forest-Software-LLC/forest-cli')",
	loginHint = "log in with 'forest login'",
	manifestFile = "forest.json",
	render = render,
	publishArgs = publishArgs,
	installArgs = installArgs,
	lockedInstallFlag = "--frozen",
	preflight = preflight,
}

return table.freeze(backend)
