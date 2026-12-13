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
	Calls `visit` for every table-valued specifier in the named dependency tables of `section`, with its dot path.
	Table names may be dot paths, e.g. "workspace.dependencies".
]]
const function eachSpecifier(
	section: Types.RawManifest,
	id: string,
	tableNames: { string },
	visit: (path: string, specifier: { [string]: any }) -> ()
)
	for _, tableName in tableNames do
		local dependencies: any = section
		for _, key in string.split(tableName, ".") do
			dependencies = if type(dependencies) == "table" then dependencies[key] else nil
		end

		if type(dependencies) ~= "table" then
			continue
		end

		for alias, specifier in dependencies do
			if type(alias) == "string" and type(specifier) == "table" then
				visit(`{id}.{tableName}.{alias}`, specifier)
			end
		end
	end
end

--- Ember tables holding dependency specifiers
const EMBER_SPECIFIER_TABLES =
	table.freeze({ "dependencies", "dev_dependencies", "peer_dependencies", "overrides", "workspace.dependencies" })

--[[
	Whether the manifest publishes to a manager: the section's `private` wins, then the base `publish`.
]]
const function publishes(manifest: Types.RawManifest, section: Types.RawManifest): boolean
	if section.private ~= nil then
		return section.private ~= true
	end

	return manifest.publish ~= false
end

--[[
	Reports Ember rules that span several fields, which the schema checks one field at a time.
]]
const function checkEmber(manifest: Types.RawManifest, ember: Types.RawManifest, report: Types.Report)
	eachSpecifier(ember, "ember", EMBER_SPECIFIER_TABLES, function(path, specifier)
		if specifier.git == nil then
			return
		end

		local refs = 0
		for _, key in { "rev", "tag", "branch" } do
			if specifier[key] ~= nil then
				refs += 1
			end
		end
		if refs > 1 then
			table.insert(report.errors, `Property "{path}" may set only one of rev, tag and branch`)
		end
	end)

	-- Targets are identified by environment, plus language when it isn't Luau
	const targets = ember.target
	if type(targets) == "table" and targets[1] ~= nil then
		const seen: { [string]: boolean } = {}
		for i, target in targets do
			const language = target.language
			const id = if language == nil or language == "luau"
				then target.environment
				else `{target.environment}-{language}`
			if seen[id] then
				table.insert(report.errors, `Property "ember.target[{i}]" repeats the target "{id}"`)
			end
			seen[id] = true
		end
	end

	const features = ember.features or {}
	for name in ember.feature_files or {} do
		if features[name] == nil then
			table.insert(
				report.errors,
				`Property "ember.feature_files.{name}" needs a matching "ember.features.{name}" entry`
			)
		end
	end

	const studio = ember.studio
	if studio then
		if (studio.universe == nil) ~= (studio.place == nil) then
			table.insert(report.errors, `Property "ember.studio" must set universe and place together`)
		end
		if studio.file ~= nil and (studio.universe ~= nil or studio.place ~= nil) then
			table.insert(report.errors, `Property "ember.studio" sets file, which excludes universe and place`)
		end
	end

	const highlight = ember.highlight
	if highlight then
		for i, rule in highlight.rules do
			if (rule.words == nil) == (rule.match == nil) then
				table.insert(
					report.errors,
					`Property "ember.highlight.rules[{i}]" must set exactly one of words and match`
				)
			end
		end
	end

	if not publishes(manifest, ember) then
		return
	end

	-- Ember refuses to publish these, see https://emberpm.dev/docs/manifest-dependencies
	eachSpecifier(ember, "ember", { "dependencies", "peer_dependencies" }, function(path, specifier)
		if (specifier.path ~= nil or specifier.git ~= nil) and specifier.version == nil then
			table.insert(
				report.warnings,
				`Property "{path}" is a path or Git dependency without a version; Ember refuses to publish it`
			)
		end
		if specifier.channel ~= nil then
			table.insert(
				report.warnings,
				`Property "{path}" follows a channel; Ember refuses to publish packages with channel dependencies`
			)
		end
	end)
end

--[[
	Warns about manager sections that are valid but likely to fail or surprise at publish time, and reports rules
	that span several fields.
]]
const function checkSections(manifest: Types.RawManifest, report: Types.Report)
	const warnings = report.warnings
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

	if type(forest) == "table" and forest.platform == "uefn" and forest.mounts ~= nil then
		table.insert(report.errors, `Property "forest.mounts" is Roblox only; Forest rejects it on UEFN`)
	end

	-- Its rules assume every field has the right type
	const ember = manifest.ember
	if type(ember) == "table" and #report.errors == 0 then
		checkEmber(manifest, ember, report)
	end

	-- Ember treats authors as GitHub usernames with publish access, free-form base authors don't fit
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
	if type(pesde) == "table" and publishes(manifest, pesde) then
		const tables = { "dependencies", "peer_dependencies", "dev_dependencies" }
		eachSpecifier(pesde, "pesde", tables, function(path, specifier)
			if specifier.path ~= nil then
				table.insert(warnings, `Property "{path}" is a path dependency; pesde refuses to publish it`)
			end
		end)
	end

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
	checkSections(raw, report)

	return report
end

return table.freeze({
	validate = validate,
})
