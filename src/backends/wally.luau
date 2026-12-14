--[[
	Wally backend: renders `wally.toml` and publishes with `wally publish`.
	https://github.com/UpliftGames/wally

	* `realm` defaults to "shared" and `registry` to the public Wally index, since Wally requires both.
	* Publishing uses the login stored by `wally login`. Wally 0.3.2 has no token flag for `publish`, so CI should run
	  `wally login --api https://api.wally.run/ --token <token>` first. Without `--api`, `wally login` reads
	  `./wally.toml` to find the registry, which fails since `wally.toml` only exists while pkgtool publishes. The API
	  URL must match the registry's `api` exactly (trailing slash included), since `publish` looks the token up by it.
	* Installing runs `wally install`, which has no flag to install only what `wally.lock` records.
	* The dry run lists the files that would be packaged (`wally package --list`).
	* The `.pkg.luau` manifest and the other managers' manifests and lockfiles (an existing `pesde.toml`, `ember.lock`,
	  ...) are added to Wally's `exclude`, since they aren't package content. Wally packages every file it isn't told
	  to leave out, unlike the other managers, which package only what they include.
	* `wally publish` exits with code 0 when the registry rejects the package (e.g. `Error: 409 Conflict` for a version
	  that already exists), so its output is checked for that error.

	How Wally picks files: a file matching `include` is always packaged; any other file is packaged unless it matches
	`exclude`, `.gitignore` (only read while `include` is empty) or Wally's built-in excludes (`.*`, `wally.lock`,
	`Packages`, ...). An excluded directory skips everything below it. Globs follow `src/lib/glob.luau`, so `*` matches
	`/` like `**` does. `include` is therefore not a whitelist on its own; pair it with `exclude = { "*" }` for one.

	The registry rejects packages without `wally.toml`, so when `exclude` or `.gitignore` would drop it, it is added to
	`include`. Setting `include` stops Wally reading `.gitignore`, so its lines are moved into `exclude` in that case,
	keeping the packaged files the same.
]]

const Types = require("./types")
const glob = require("../lib/glob")
const shared = require("./shared")
const toml = require("../lib/toml")

-- Constants --
const DEFAULT_REGISTRY = "https://github.com/UpliftGames/wally-index"
const DEFAULT_REALM = "shared"
const MANIFEST_FILE = "wally.toml"

--- Files of the other managers, never package content (Wally already leaves out `wally.lock`)
const OTHER_MANAGER_FILES = table.freeze({
	"pesde.toml",
	"pesde.lock",
	"ember.toml",
	"ember.lock",
	"forest.json",
	"forest-lock.json",
})

const PACKAGE_FIELDS = table.freeze({
	"name",
	"description",
	"version",
	"license",
	"authors",
	"realm",
	"registry",
	"homepage",
	"repository",
	"include",
	"exclude",
})

--- pkgtool field names use '_' where Wally's keys use '-'
const PLACE_KEYS =
	table.freeze({ shared_packages = "shared-packages", server_packages = "server-packages" } :: { [string]: string })

const KEY_ORDER = table.freeze({
	[""] = { "package", "place", "dependencies", "server-dependencies", "dev-dependencies" },
	package = PACKAGE_FIELDS,
	place = { "shared-packages", "server-packages" },
} :: { [string]: { string } })

-- Functions --

--[[
	Returns the `include` and `exclude` lists to write: the source manifest and other managers' files excluded, and
	`wally.toml` kept.
]]
const function fileLists(m: { [string]: any }, context: Types.RenderContext): ({ string }?, { string })
	const given: { string }? = m.include
	local include: { string }? = if given and #given > 0 then table.clone(given) else nil
	local exclude = shared.appendUnique(m.exclude, context.sourceFile)
	for _, name in OTHER_MANAGER_FILES do
		exclude = shared.appendUnique(exclude, name)
	end

	-- Wally only reads .gitignore while include is empty
	const gitignore = if include then {} else context.gitignore or {}
	const dropped = glob.matchesAny(exclude, MANIFEST_FILE) or glob.matchesAny(gitignore, MANIFEST_FILE)
	if dropped and not glob.matchesAny(include, MANIFEST_FILE) then
		for _, line in gitignore do
			-- An empty glob matches nothing, so blank lines can go
			if line ~= "" then
				exclude = shared.appendUnique(exclude, line)
			end
		end
		include = shared.appendUnique(include, MANIFEST_FILE)
	end

	return include, exclude
end

const function render(resolved: Types.Resolved, context: Types.RenderContext): string
	const m = resolved.manifest
	const package = shared.pick(m, PACKAGE_FIELDS)
	package.realm = package.realm or DEFAULT_REALM
	package.registry = package.registry or DEFAULT_REGISTRY
	package.include, package.exclude = fileLists(m, context)

	-- pkgtool field names use '_', Wally's tables use '-'
	const document = shared.pruneEmpty({
		package = package,
		place = if m.place then shared.renameKeys(m.place :: { [string]: any }, PLACE_KEYS) else nil,
		dependencies = m.dependencies,
		["server-dependencies"] = m.server_dependencies,
		["dev-dependencies"] = m.dev_dependencies,
	})

	return shared.TOML_HEADER .. toml.serialize(document, { keyOrder = KEY_ORDER })
end

const function publishArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "publish" }
end

const function installArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "install" }
end

const function dryRunArgs(_resolved: Types.Resolved, _env: Types.Env): { string }
	return { "package", "--list" }
end

const function outputError(output: string, dryRun: boolean): string?
	-- `wally package --list` doesn't talk to the registry, and exits with a non-zero code when it fails
	if dryRun then
		return nil
	end

	const status = shared.findLine(output, "Error: ")
	return if status then `the registry rejected the package ({status})` else nil
end

const backend: Types.Backend = {
	id = "wally",
	displayName = "Wally",
	executables = { "wally" },
	installHint = "install Wally (e.g. 'rokit add UpliftGames/wally')",
	loginHint = "log in with 'wally login'",
	manifestFile = MANIFEST_FILE,
	render = render,
	publishArgs = publishArgs,
	installArgs = installArgs,
	dryRunArgs = dryRunArgs,
	outputError = outputError,
}

return table.freeze(backend)
