--[[
	Shared runtime types for the manifest pipeline (load -> validate -> resolve).
]]

-- Types --

--- A package manager pkgtool publishes to
export type ManagerId = "wally" | "pesde" | "ember" | "forest"

--- The table returned by a `.pkg.luau` file, before validation
export type RawManifest = { [string]: any }

--- Problems found while validating a manifest. Errors block publishing, warnings don't
export type Report = {
	errors: { string },
	warnings: { string },
}

--- The manifest for one package manager, after merging base fields into its section
export type Resolved = {
	manager: ManagerId,
	--- Whether this manager should be published to
	publish: boolean,
	--- Fields for the manager's own manifest file, using pkgtool field names
	manifest: { [string]: any },
	--- pkgtool-only options that are never written to the manifest file
	options: { [string]: any },
}

-- Constants --

--- Every supported manager, in publish order
const MANAGERS = table.freeze({ "wally", "pesde", "ember", "forest" } :: { ManagerId })

return table.freeze({
	MANAGERS = MANAGERS,
})
