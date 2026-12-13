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
	-- Local path (not allowed in published packages)
	| { path: string }

export type Dependencies = { [string]: Specifier }

--[[
	Editor shape: every specifier form as one record. Dependency fields are typed `Validate<..., Dependencies> |
	DependenciesShape`: the validator checks against the precise union above, while the shape only guides inference
	and autocomplete. A union of record forms in the shape would be walked for every dependency, which makes a full
	manifest too complex to type check.
]]
type SpecifierShape = {
	name: string?,
	wally: string?,
	repo: string?,
	rev: string?,
	path: string?,
	workspace: string?,
	version: string?,
	index: string?,
	target: string?,
}
type DependenciesShape = { [string]: SpecifierShape }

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

	--- Globs of the workspace's member packages.
	read workspace_members:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.workspace_members", { string }?>
		| { string }?,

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
		| DependenciesShape?,

	read dev_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.dev_dependencies", Dependencies?>
		| DependenciesShape?,

	read peer_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "pesde.peer_dependencies", Dependencies?>
		| DependenciesShape?,

	--- Replaces dependencies of dependencies: comma-separated dependency paths (aliases joined by '>') to a specifier,
	--- or the alias of a dependency whose specifier to use, e.g. `["foo>bar"] = { name = "acme/bar", version = "2.0.0" }`.
	--- (Checked when publishing, not in the editor.)
	read overrides: any,

	--- Patch files applied to dependencies, generated with `pesde patch`: package name to `"<version> <target>"` to a
	--- patch file, e.g. `["acme/foo"] = { ["1.0.0 luau"] = "patches/acme+foo-1.0.0+luau.patch" }`.
	--- (Checked when publishing, not in the editor.)
	read patches: any,

	--- (pkgtool) The index to publish to, passed as `pesde publish --index`. Defaults to `default`.
	read index: validateTypes.ValidateBasic<DefinedManifest, "pesde.index", string?> | validateTypes.LiteralString?,
}

return nil
