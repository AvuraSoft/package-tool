--[[
	Steps `publish` and `install` share: loading a `.pkg.luau` manifest the same way, and explaining leftover publish
	backups and a manager that can't be run in the same words.
]]

const BackendTypes = require("../backends/types")
const CoreTypes = require("../core/types")
const loader = require("../core/loader")
const output = require("../output")
const resolve = require("../core/resolve")
const staging = require("../lib/staging")
const validate = require("../core/validate")

-- Types --

export type Loaded = {
	--- The manifest as the `.pkg.luau` returned it
	raw: CoreTypes.RawManifest,
	--- One entry per manager section, in manager order
	resolved: { CoreTypes.Resolved },
}

-- Functions --

--[[
	Loads, validates and resolves a `.pkg.luau` manifest, printing its warnings and errors prefixed with its path.

	@return The loaded manifest, or nil plus a short reason for a summary.
]]
const function loadManifest(manifest: string, out: output.Output): (Loaded?, string?)
	const raw, loadError = loader.load(manifest)
	if not raw then
		out.error(loadError :: string)
		return nil, "could not be loaded"
	end

	const report = validate.validate(raw)
	for _, warning in report.warnings do
		out.warn(`{manifest}: {warning}`)
	end
	if #report.errors > 0 then
		for _, message in report.errors do
			out.error(`{manifest}: {message}`)
		end
		return nil, `{#report.errors} validation error(s)`
	end

	const resolved, resolveErrors = resolve.resolve(raw)
	if #resolveErrors > 0 then
		for _, message in resolveErrors do
			out.error(`{manifest}: {message}`)
		end
		return nil, resolveErrors[1]
	end

	return { raw = raw, resolved = resolved }, nil
end

--[[
	Explains the backups of manifest files `stale` (from `staging.findStaleBackups`) that a killed publish left for
	the project directory `dir`, and how to restore them.
]]
const function staleBackupsMessage(dir: string, stale: { string }): string
	return `a previous publish left backups of {table.concat(stale, ", ")} in {staging.backupDirectory(dir)}; \z
		run 'pkgtool publish --restore-backups' to restore them`
end

--[[
	Explains why none of a manager's executables could be run from `dir`.

	@param failure Why an installed executable failed (from `findExecutable`), or nil if none is installed.
	@param publishing Whether the tool is needed to publish, which adds the manager's login step to the install hint.
	@return The message, and a shorter one for a summary that leaves out the executable's own output.
]]
const function cannotRunMessage(
	backend: BackendTypes.Backend,
	dir: string,
	failure: string?,
	publishing: boolean
): (string, string)
	const tried = table.concat(backend.executables, "' or '")
	const short = `'{tried}' could not be run from {dir}`
	if failure then
		-- It's installed, but failed even to print its version
		return `{short}: {failure}`, short
	end

	const hint = if publishing and backend.loginHint
		then `{backend.installHint} and {backend.loginHint}`
		else backend.installHint
	const message = `{short}; {hint}`
	return message, message
end

return table.freeze({
	loadManifest = loadManifest,
	staleBackupsMessage = staleBackupsMessage,
	cannotRunMessage = cannotRunMessage,
})
