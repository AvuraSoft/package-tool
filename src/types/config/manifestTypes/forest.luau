--[[
	Forest manifest options, rendered to `forest.json`.
	https://docs.forest.dev/concepts/manifest

	Forest splits the package identifier into `author` (the scope) and `name`; by default both are derived from the
	base `scope/name`.

	Fields shared with the base manifest are mutually exclusive with it (define them in one place only).
	Annotate a field as `any` to deliberately override the base value.
]]

const validateTypes = require("../validateTypes")

export type Platform = "roblox" | "uefn"
export type Visibility = "public" | "private"

export type Dependency = string | { version: string, alias: string? }
export type Dependencies = { [string]: Dependency }

--- An extra dependency folder, e.g. `DevPackages`. Only the default folder is published.
export type Mount = { dependencies: Dependencies? }

-- stylua: ignore
export type Manifest<DefinedManifest> = {
	--- The publishing scope (a username or organization). Defaults to the scope of the base `name`.
	read author:
		| validateTypes.Exclusive<DefinedManifest, "forest.author", "name">
		| validateTypes.ValidateStringPattern<DefinedManifest, "forest.author", "^[%l%d%-]+$"?, "kebab-scope">
		| validateTypes.LiteralString?,

	--- The package name, without scope. Defaults to the name part of the base `name`.
	read name:
		| validateTypes.Exclusive<DefinedManifest, "forest.name", "name">
		| validateTypes.ValidateStringPattern<DefinedManifest, "forest.name", "^[%l%d%-]+$"?, "kebab-name">
		| validateTypes.LiteralString?,

	read version:
		| validateTypes.Exclusive<DefinedManifest, "forest.version", "version">
		| validateTypes.ValidateVersion<DefinedManifest, "forest.version", true>
		| validateTypes.LiteralString?,

	read description:
		| validateTypes.Exclusive<DefinedManifest, "forest.description", "description">
		| validateTypes.LiteralString?,

	--- An SPDX identifier, or `SEE LICENSE IN <file>`.
	read license:
		| validateTypes.Exclusive<DefinedManifest, "forest.license", "license">
		| validateTypes.ValidateBasic<DefinedManifest, "forest.license", validateTypes.License?>
		| validateTypes.License?,

	--- Controls layout and import behaviour.
	read platform: validateTypes.ValidateRequired<DefinedManifest, "forest.platform", Platform> | Platform,

	--- Relative path to the entry module, e.g. `src/init.luau`. (Roblox only)
	read root: validateTypes.ValidateBasic<DefinedManifest, "forest.root", string?> | validateTypes.LiteralString?,

	--- Name of the dependency folder. Defaults to `Packages`. (Roblox only)
	read packagesDir:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.packagesDir", string?>
		| validateTypes.LiteralString?,

	--- Required to publish a new package non-interactively. Must match the visibility of existing packages.
	read visibility: validateTypes.ValidateBasic<DefinedManifest, "forest.visibility", Visibility?> | Visibility?,

	read dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.dependencies", Dependencies?>
		| Dependencies?,

	--- Extra dependency folders by path relative to `forest.json`, e.g. `ServerPackages`. (Roblox only)
	read mounts:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.mounts", { [string]: Mount }?>
		| { [string]: Mount }?,

	--- `scope/name` to a version range forced onto transitive dependencies. Not published.
	read overrides:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.overrides", { [string]: string }?>
		| { [string]: string }?,

	--- `scope/name` to a range of versions banned from resolution. Not published.
	read excludes:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.excludes", { [string]: string }?>
		| { [string]: string }?,

	--- (pkgtool) Skip publishing to Forest. Overrides the base `publish`. Not written to `forest.json`.
	read private:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.private", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) Not supported for Forest yet: set it to false when the base `rewriteRequires` is true.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "forest.rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,
}

return nil
