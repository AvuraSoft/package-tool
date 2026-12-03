--[[
	pesde manifest options, rendered to `pesde.toml`.
	https://docs.pesde.dev/reference/manifest/

	Fields shared with the base manifest are mutually exclusive with it (define them in one place only).
	Annotate a field as `any` to deliberately override the base value.
]]

const validateTypes = require("../validateTypes")

export type Environment = "luau" | "lune" | "roblox" | "roblox_server"

export type Target = {
	--- The target environment of the package.
	environment: Environment,
	--- Entry point loaded when the package is required.
	lib: string?,
	--- Entry point run when the package is executed as a binary. (`luau` and `lune` only)
	bin: string?,
	--- Files synced to Roblox on install. (`roblox` and `roblox_server` only)
	build_files: { string }?,
	--- Script name to path, linked to the dependant's `.pesde` directory. (`luau` and `lune` only)
	scripts: { [string]: string }?,
}

export type Specifier =
	-- pesde (`target` is an `Environment`)
	| { name: string, version: string, index: string?, target: string? }
	-- Wally
	| { wally: string, version: string, index: string? }
	-- Git
	| { repo: string, rev: string, path: string? }
	-- Workspace member
	| { workspace: string, version: string }

export type Dependencies = { [string]: Specifier }

--- A replacement specifier, or the alias of a dependency whose specifier to use
export type Override = string | Specifier

--- Comma-separated dependency paths (aliases joined by '>', e.g. "foo>bar,baz>bar") to their override
export type Overrides = { [string]: Override }

--- Package name (e.g. "acme/foo") to "<version> <target>" (e.g. "1.0.0 luau") to a patch file
export type Patches = { [string]: { [string]: string } }

-- stylua: ignore
export type Manifest<DefinedManifest> = {
	--- Defaults to the base `name` with '-' replaced by '_' (pesde names use underscores).
	read name:
		| validateTypes.Exclusive<DefinedManifest, "pesde.name", "name">
		| validateTypes.ValidateStringPattern<
			DefinedManifest, "pesde.name", "^[%l%d_]+/[%l%d_]+$"?, "snake_scope/snake_name"
		>
		| validateTypes.LiteralString?,

	read version:
		| validateTypes.Exclusive<DefinedManifest, "pesde.version", "version">
		| validateTypes.ValidateVersion<DefinedManifest, "pesde.version", true>
		| validateTypes.LiteralString?,

	read description:
		| validateTypes.Exclusive<DefinedManifest, "pesde.description", "description">
		| validateTypes.LiteralString?,

	read license:
		| validateTypes.Exclusive<DefinedManifest, "pesde.license", "license">
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.license", validateTypes.License?>
		| validateTypes.License?,

	--- In the form `name`, optionally followed by `<email>` and/or `(website)`, e.g. `Jane <jane@example.com>`.
	read authors:
		| validateTypes.Exclusive<DefinedManifest, "pesde.authors", "authors">
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.authors", { string }?>
		| validateTypes.ValidateStringPattern<
			DefinedManifest, "pesde.authors",
			| "^[^<>()%s][^<>()]-$"
			| "^[^<>()%s][^<>()]-%s+<[^<>%s]+>$"
			| "^[^<>()%s][^<>()]-%s+%([^()%s]+%)$"
			| "^[^<>()%s][^<>()]-%s+<[^<>%s]+>%s+%([^()%s]+%)$"
			| nil,
			"name <email> (website)"
		>
		| { validateTypes.LiteralString }?,

	read repository:
		| validateTypes.Exclusive<DefinedManifest, "pesde.repository", "repository">
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.repository", string?>
		| validateTypes.LiteralString?,

	--- Prevents publishing to pesde. Overrides the base `publish`.
	read private:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.private", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) Rewrite requires of dependencies for pesde's layout while publishing. Overrides the base
	--- `rewriteRequires`.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,

	--- Globs of files to publish. Unmatched files are not published.
	read includes: validateTypes.ValidateBasic<DefinedManifest, "pesde.includes", { string }?> | { string }?,

	--- The package's target environment and entry points.
	read target: validateTypes.ValidateRequired<DefinedManifest, "pesde.target", Target> | Target,

	--- pesde indices by name. `default` is used when a dependency names no index.
	read indices:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.indices", { [string]: string }?>
		| { [string]: string }?,

	--- Wally indices by name, referenced by Wally dependencies.
	read wally_indices:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.wally_indices", { [string]: string }?>
		| { [string]: string }?,

	--- Scripts run with `pesde run` (Lune).
	read scripts:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.scripts", { [string]: string }?>
		| { [string]: string }?,

	--- Engine version ranges, e.g. `lune = "^0.8.9"`.
	read engines:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.engines", { pesde: string?, lune: string? }?>
		| { pesde: string?, lune: string? }?,

	--- Datamodel locations for packages. (Roblox only)
	read place:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.place", { shared: string?, server: string? }?>
		| { shared: string?, server: string? }?,

	read dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.dependencies", Dependencies?>
		| Dependencies?,

	read dev_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.dev_dependencies", Dependencies?>
		| Dependencies?,

	read peer_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.peer_dependencies", Dependencies?>
		| Dependencies?,

	--- Replaces dependencies of dependencies, e.g. `["foo>bar"] = { name = "acme/bar", version = "2.0.0" }`.
	read overrides: validateTypes.ValidateBasic<DefinedManifest, "pesde.overrides", Overrides?> | Overrides?,

	--- Patch files applied to dependencies, generated with `pesde patch`.
	read patches: validateTypes.ValidateBasic<DefinedManifest, "pesde.patches", Patches?> | Patches?,

	--- (pkgtool) The index to publish to, passed as `pesde publish --index`. Defaults to `default`.
	read index: validateTypes.ValidateBasic<DefinedManifest, "pesde.index", string?> | validateTypes.LiteralString?,
}

return nil
