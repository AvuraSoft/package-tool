--[[
	Runtime validation of a loaded `.pkg.luau` manifest.

	Runs the same checks as the type layer (structure, name patterns, SemVer, required section fields), because a
	manifest may be published without ever being type checked. Also reports problems the type layer can't see.

	Example:
	```luau
	const report = validate.validate(manifest)
	for _, message in report.errors do
		print(message)
	end
	```
]]

const Types = require("./types")
const licenses = require("./licenses")
const schema = require("./schema")
const schemas = require("./schemas")

-- Functions --

const function checkLicense(path: string, license: unknown, warnings: { string })
	if type(license) ~= "string" then
		return
	end

	const unknown = licenses.unknownIdentifiers(license)
	if #unknown > 0 then
		table.insert(
			warnings,
			`Property "{path}" uses unrecognised license identifier(s): {table.concat(unknown, ", ")} \z
			(check the spelling against https://spdx.org/licenses/)`
		)
	end
end

--[[
	Warns about manager sections that are valid but likely to fail or surprise at publish time.
]]
const function checkSections(manifest: Types.RawManifest, warnings: { string })
	for _, id in Types.MANAGERS do
		const section = manifest[id]
		if type(section) == "table" then
			checkLicense(`{id}.license`, section.license, warnings)
		end
	end

	-- Forest publishes non-interactively, which needs a visibility for new packages
	const forest = manifest.forest
	if type(forest) == "table" and forest.visibility == nil and forest.private ~= true then
		table.insert(
			warnings,
			`Property "forest.visibility" is not set; 'forest publish --yes' requires it when publishing a new package`
		)
	end

	-- Ember treats authors as GitHub usernames with publish access, free-form base authors don't fit
	const ember = manifest.ember
	if type(ember) == "table" and ember.authors == nil and type(manifest.authors) == "table" then
		for _, author in manifest.authors do
			if type(author) == "string" and not string.match(author, schemas.GITHUB_USERNAME_PATTERN) then
				table.insert(
					warnings,
					`Property "authors" entry "{author}" is not a GitHub username, but Ember inherits it as one; \z
					set "ember.authors" to override it`
				)
			end
		end
	end

	-- pesde expects authors as `name <email> (website)`, base authors are inherited unchanged
	const pesde = manifest.pesde
	if type(pesde) == "table" and pesde.authors == nil and type(manifest.authors) == "table" then
		for _, author in manifest.authors do
			if type(author) == "string" and not schemas.isPesdeAuthor(author) then
				table.insert(
					warnings,
					`Property "authors" entry "{author}" does not match pattern {schemas.PESDE_AUTHOR_PATTERN_NAME}, \z
					but pesde inherits it; set "pesde.authors" to override it`
				)
			end
		end
	end
end

--[[
	Validates a loaded manifest.

	@param manifest The value returned by the `.pkg.luau` file.
	@return The errors (which block publishing) and warnings found.
]]
const function validate(manifest: unknown): Types.Report
	const report: Types.Report = { errors = {}, warnings = {} }
	if type(manifest) ~= "table" then
		table.insert(report.errors, `The manifest must return a table, got {typeof(manifest)}`)
		return report
	end

	const raw = manifest :: Types.RawManifest
	schema.check("", raw, schemas.MANIFEST, report.errors)
	-- An unknown manager is already reported by the schema
	if table.find(Types.MANAGERS, raw.devManager) and raw[raw.devManager] == nil then
		table.insert(
			report.errors,
			`Property "devManager" is "{raw.devManager}", but the manifest has no {raw.devManager} section`
		)
	end
	checkLicense("license", raw.license, report.warnings)
	checkSections(raw, report.warnings)

	return report
end

return table.freeze({
	validate = validate,
})
