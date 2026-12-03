--[[
	Merges the base manifest into each manager section, producing one `Resolved` manifest per manager.

	* A section value overrides the base value for the fields that manager shares with the base manifest.
	* Names are converted to each manager's rules: pesde uses '_' instead of '-', Forest splits `scope/name` into
	  `author` and `name`.
	* `publish` comes from the section's `private` if set, then the base `publish`, and defaults to true.
	* pkgtool-only fields (`pesde.index`, `ember.targets`, `rewriteRequires`) move to `options`, `private` is dropped
	  from the output. `rewriteRequires` comes from the section if set, then the base manifest, and defaults to false.

	Expects a manifest that passed `validate`.

	Example:
	```luau
	const resolved, errors = resolve.resolve(manifest)
	for _, r in resolved do
		print(r.manager, r.publish, r.manifest.name)
	end
	```
]]

const Types = require("./types")

type ManagerId = Types.ManagerId
type RawManifest = Types.RawManifest
type Resolved = Types.Resolved

-- Constants --

--- Base fields each manager inherits (Forest's name is derived separately)
const SHARED_FIELDS = table.freeze({
	wally = { "name", "version", "description", "license", "authors", "repository" },
	pesde = { "version", "description", "license", "authors", "repository" },
	ember = { "name", "version", "description", "license", "authors", "repository" },
	forest = { "version", "description", "license" },
} :: { [ManagerId]: { string } })

--- Section fields that configure pkgtool rather than the manager's manifest
const OPTION_FIELDS = table.freeze({
	wally = { "rewriteRequires" },
	pesde = { "index", "rewriteRequires" },
	ember = { "targets", "rewriteRequires" },
	forest = { "rewriteRequires" },
} :: { [ManagerId]: { string } })

const PESDE_NAME_PATTERN = "^[%l%d_]+/[%l%d_]+$"

-- Functions --

--[[
	Returns whether to publish: the section's `private` wins, then the base `publish`, then true.
]]
const function resolvePublish(manifest: RawManifest, section: RawManifest): boolean
	if section.private ~= nil then
		return not section.private
	elseif manifest.publish ~= nil then
		return manifest.publish == true
	end

	return true
end

--[[
	Applies the manager's naming rules to `out`, returning an error message when the derived name is invalid.
]]
const function resolveName(id: ManagerId, manifest: RawManifest, section: RawManifest, out: RawManifest): string?
	const baseName = manifest.name :: string

	if id == "pesde" then
		if section.name ~= nil then
			out.name = section.name
			return nil
		end

		const derived = string.gsub(baseName, "-", "_")
		if not string.match(derived, PESDE_NAME_PATTERN) then
			return `pesde: derived name "{derived}" is invalid; set "pesde.name" explicitly`
		end
		out.name = derived
	elseif id == "forest" then
		const scope, name = string.match(baseName, "^([^/]+)/(.+)$")
		out.author = if section.author ~= nil then section.author else scope
		out.name = if section.name ~= nil then section.name else name
	end

	return nil
end

--[[
	Resolves the manifest for a single manager.

	@return The resolved manifest, or nil if the manifest has no section for `id`, plus any errors.
]]
const function resolveManager(manifest: RawManifest, id: ManagerId): (Resolved?, { string })
	const section = manifest[id]
	if type(section) ~= "table" then
		return nil, {}
	end

	const errors: { string } = {}
	const out: RawManifest = table.clone(section)
	const options: RawManifest = {}

	-- Inherit shared base fields the section doesn't set
	for _, field in SHARED_FIELDS[id] do
		if out[field] == nil then
			out[field] = manifest[field]
		end
	end

	const nameError = resolveName(id, manifest, section, out)
	if nameError then
		table.insert(errors, nameError)
	end

	-- Move pkgtool-only fields out of the manifest file
	for _, field in OPTION_FIELDS[id] do
		options[field] = out[field]
		out[field] = nil
	end
	out.private = nil
	-- The base manifest's `rewriteRequires` applies to sections that don't set their own
	options.rewriteRequires = if options.rewriteRequires ~= nil
		then options.rewriteRequires
		else manifest.rewriteRequires == true

	-- stylua: ignore
	return {
		manager = id,
		publish = resolvePublish(manifest, section),
		manifest = out,
		options = options,
	}, errors
end

--[[
	Resolves every manager section in the manifest, in publish order.

	@return The resolved manifests (only managers with a section), plus any errors.
]]
const function resolve(manifest: RawManifest): ({ Resolved }, { string })
	const resolved: { Resolved } = {}
	const errors: { string } = {}

	for _, id in Types.MANAGERS do
		const r, managerErrors = resolveManager(manifest, id)
		if r then
			table.insert(resolved, r)
		end
		table.move(managerErrors, 1, #managerErrors, #errors + 1, errors)
	end

	return resolved, errors
end

return table.freeze({
	SHARED_FIELDS = SHARED_FIELDS,
	OPTION_FIELDS = OPTION_FIELDS,
	resolveManager = resolveManager,
	resolve = resolve,
})
