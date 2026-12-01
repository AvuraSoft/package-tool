--[[
	`pkgtool version bump|drop|set`: changes the version in a `.pkg.luau` manifest, keeping its comments and formatting.

	* `bump [major|minor|patch]` (default `patch`) follows SemVer: lower components reset to 0, and a pre-release is
	  promoted to its release (`1.2.0-rc.1` bumps to `1.2.0`).
	* `bump <delta>` / `drop <delta>` (e.g. `0.1.0`) add or subtract component by component, without wrap-around
	  (see `src/lib/semvermath.luau`). `drop` defaults to `0.0.1`.
	* `bump` and `drop` change every version field: the base `version` and any manager section overrides, each from its
	  own current value. `set <version>` changes only the base `version`.
	* `--pre <id>` appends a pre-release identifier to a bumped version (`bump minor --pre rc.1` gives `1.3.0-rc.1`).
]]

const fs = require("@std/fs")

const output = require("../output")
const semver = require("../core/semver")
const semvermath = require("../lib/semvermath")
const versionFields = require("../core/versionFields")

-- Types --
export type Action = "bump" | "drop" | "set"

export type VersionOptions = {
	action: Action,
	--- Path to the `.pkg.luau` manifest
	manifest: string,
	--- `bump`/`drop`: a keyword or delta; `set`: the new version
	argument: string?,
	--- Pre-release identifier to append (`bump` only)
	pre: string?,
	--- Print the changes without writing the file
	dryRun: boolean?,
}

export type Deps = {
	out: output.Output,
}

-- Constants --
const KEYWORDS = table.freeze({ major = true, minor = true, patch = true } :: { [string]: true })

-- Functions --

--[[
	Increments `current` by a SemVer keyword (major, minor or patch), promoting a pre-release to its release.
]]
const function increment(current: string, keyword: string): (string?, string?)
	const v = semver.parse(current)
	if not v then
		return nil, `"{current}" is not a valid SemVer version`
	end

	const pre = v.prerelease ~= nil
	local major, minor, patch = v.major, v.minor, v.patch
	if keyword == "major" then
		if not (pre and minor == 0 and patch == 0) then
			major, minor, patch = major + 1, 0, 0
		end
	elseif keyword == "minor" then
		if not (pre and patch == 0) then
			minor, patch = minor + 1, 0
		end
	elseif not pre then
		patch += 1
	end

	return semver.format({ major = major, minor = minor, patch = patch }), nil
end

--[[
	Returns the version `action` produces from `current`, before any pre-release is appended.
]]
const function changedVersion(current: string, action: Action, argument: string?): (string?, string?)
	if action == "set" then
		return argument, if argument then nil else "no version given"
	elseif action == "bump" and (argument == nil or KEYWORDS[argument]) then
		return increment(current, argument or "patch")
	end

	const delta = argument or "0.0.1"
	if KEYWORDS[delta] then
		return nil, `'{action}' takes a version delta such as 0.0.1, not '{delta}'`
	end

	const ok, value = semvermath.apply(current, delta, if action == "bump" then "+" else "-")
	if not ok then
		return nil, value
	end

	return value, nil
end

--[[
	Computes the next version for one field.

	@return The new version, or nil and an error message.
]]
const function nextVersion(current: string, action: Action, argument: string?, pre: string?): (string?, string?)
	const changed, err = changedVersion(current, action, argument)
	if not changed then
		return nil, err
	end

	const result = if pre then `{changed}-{pre}` else changed
	const valid, errStack = semver.validate(result)
	if not valid then
		return nil, `"{result}" is not a valid SemVer version:\n{table.concat(errStack, "\n")}`
	end

	return result, nil
end

--[[
	Runs the subcommand.

	@return The process exit code: 0 on success, 1 on failure.
]]
const function run(options: VersionOptions, deps: Deps?): number
	const out = if deps then deps.out else output.console()
	const manifest = options.manifest

	if options.pre and options.action ~= "bump" then
		out.error("--pre can only be used with 'version bump'")
		return 1
	end

	if not fs.exists(manifest) then
		out.error(`Manifest not found: {manifest}`)
		return 1
	end

	const source = fs.readFileToString(manifest)
	const fieldErrors: { string } = {}
	const skippedOverrides: { string } = {}

	const newSource, changes, errors = versionFields.rewrite(source, function(field)
		if options.action == "set" and field.path ~= "version" then
			table.insert(skippedOverrides, field.path)
			return nil
		end

		const newVersion, err = nextVersion(field.value, options.action, options.argument, options.pre)
		if not newVersion then
			table.insert(fieldErrors, `Property "{field.path}": {err}`)
		end
		return newVersion
	end)

	table.move(fieldErrors, 1, #fieldErrors, #errors + 1, errors)
	if #errors > 0 then
		for _, message in errors do
			out.error(message)
		end
		out.error(`{manifest} was not changed`)
		return 1
	end

	for _, path in skippedOverrides do
		out.warn(`Property "{path}" overrides the version and was not changed`)
	end

	if #changes == 0 then
		out.info(`{manifest}: version unchanged`)
		return 0
	end

	for _, change in changes do
		out.success(`{change.path}: {change.from} -> {change.to}`)
	end

	if options.dryRun then
		out.info(`(dry run) {manifest} was not written`)
	else
		fs.writeStringToFile(manifest, newSource)
	end

	return 0
end

return table.freeze({
	nextVersion = nextVersion,
	run = run,
})
