--[[
	Ember (formerly LPM) manifest options, rendered to `ember.toml`.
	https://emberpm.dev/docs/manifest

	Fields shared with the base manifest are mutually exclusive with it (define them in one place only).
	Annotate a field as `any` to deliberately override the base value.
]]

const validateTypes = require("../validateTypes")

export type Environment = "roblox" | "roblox_server" | "lune" | "lute" | "seal" | "zune" | "luau"
export type Language = "luau" | "alloy" | "loom" | "luwu"

export type Target = {
	--- The runtime the package targets.
	environment: Environment,
	--- The source language. Defaults to `luau`.
	language: Language?,
	--- Entry point, e.g. `src/init.luau`.
	main: string?,
	--- Paths selected for publishing.
	includes: { string }?,
	--- Paths subtracted from the publish selection.
	excludes: { string }?,
	--- Globs that make this a workspace root.
	workspace: { string }?,
}

export type Specifier =
	-- Registry (`target` is an `Environment`)
	| { name: string, version: string, index: string?, target: string?, entry: string? }
	-- Workspace member
	| { workspace: string, version: string }

export type Dependencies = { [string]: Specifier }

-- stylua: ignore
export type Manifest<DefinedManifest> = {
	read name:
		| validateTypes.Exclusive<DefinedManifest, "ember.name", "name">
		| validateTypes.ValidateStringPattern<
			DefinedManifest, "ember.name", "^[%l%d_%-]+/[%l%d_%-]+$"?, "scope/name (lowercase)"
		>
		| validateTypes.LiteralString?,

	read version:
		| validateTypes.Exclusive<DefinedManifest, "ember.version", "version">
		| validateTypes.ValidateVersion<DefinedManifest, "ember.version", true>
		| validateTypes.LiteralString?,

	--- At most 200 characters.
	read description:
		| validateTypes.Exclusive<DefinedManifest, "ember.description", "description">
		| validateTypes.LiteralString?,

	read license:
		| validateTypes.Exclusive<DefinedManifest, "ember.license", "license">
		| validateTypes.ValidateBasic<DefinedManifest, "ember.license", validateTypes.License?>
		| validateTypes.License?,

	--- GitHub usernames. Listed authors gain publish access to the scope.
	read authors:
		| validateTypes.Exclusive<DefinedManifest, "ember.authors", "authors">
		| validateTypes.ValidateBasic<DefinedManifest, "ember.authors", { string }?>
		| validateTypes.ValidateStringPattern<DefinedManifest, "ember.authors", "^[%w%-]+$"?, "GitHub username">
		| { validateTypes.LiteralString }?,

	--- `owner/repo` or a GitHub URL.
	read repository:
		| validateTypes.Exclusive<DefinedManifest, "ember.repository", "repository">
		| validateTypes.ValidateBasic<DefinedManifest, "ember.repository", string?>
		| validateTypes.LiteralString?,

	--- Path to a `.png`, `.jpg`, `.webp` or `.gif` logo, at most 512 KiB.
	read logo: validateTypes.ValidateBasic<DefinedManifest, "ember.logo", string?> | validateTypes.LiteralString?,

	--- Prevents publishing to Ember. Overrides the base `publish`.
	read private:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.private", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) Rewrite requires of dependencies for Ember's layout while publishing. Overrides the base
	--- `rewriteRequires`.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,

	--- The package's runtime, language, entry point and publish file selection.
	read target: validateTypes.ValidateRequired<DefinedManifest, "ember.target", Target> | Target,

	--- Named indices. `default` overrides Ember's registry for dependencies that name no index.
	read indices:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.indices", { [string]: string }?>
		| { [string]: string }?,

	read dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.dependencies", Dependencies?>
		| Dependencies?,

	--- (pkgtool) Only publish these targets, passed as `embr publish --target <id>`.
	read targets: validateTypes.ValidateBasic<DefinedManifest, "ember.targets", { string }?> | { string }?,
}

return nil
