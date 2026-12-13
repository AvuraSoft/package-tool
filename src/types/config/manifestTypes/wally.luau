--[[
	Wally manifest options, rendered to `wally.toml`.
	https://github.com/UpliftGames/wally

	Fields shared with the base manifest are mutually exclusive with it (define them in one place only).
	Annotate a field as `any` to deliberately override the base value.
]]

const validateTypes = require("../validateTypes")

export type Place = { shared_packages: string?, server_packages: string? }

-- stylua: ignore
export type Manifest<DefinedManifest> = {
	read name:
		| validateTypes.Exclusive<DefinedManifest, "wally.name", "name">
		| validateTypes.ValidateStringPattern<
			DefinedManifest, "wally.name", "^[%l%d%-]+/[%l%d%-]+$"?, "kebab-scope/kebab-name"
		>
		| validateTypes.LiteralString?,

	read description:
		| validateTypes.Exclusive<DefinedManifest, "wally.description", "description">
		| validateTypes.LiteralString?,

	read version:
		| validateTypes.Exclusive<DefinedManifest, "wally.version", "version">
		| validateTypes.ValidateVersion<DefinedManifest, "wally.version", true>
		| validateTypes.LiteralString?,

	read license:
		| validateTypes.Exclusive<DefinedManifest, "wally.license", "license">
		| validateTypes.ValidateBasic<DefinedManifest, "wally.license", validateTypes.License?>
		| validateTypes.License?,

	read authors:
		| validateTypes.Exclusive<DefinedManifest, "wally.authors", "authors">
		| validateTypes.ValidateBasic<DefinedManifest, "wally.authors", { string }?>
		| { string }?,

	read realm:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.realm", "server" | "shared" | "dev"?>
		| "server"
		| "shared"
		| "dev"?,

	read registry:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.registry", string?>
		| validateTypes.LiteralString?,

	read homepage:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.homepage", string?>
		| validateTypes.LiteralString?,

	read repository:
		| validateTypes.Exclusive<DefinedManifest, "wally.repository", "repository">
		| validateTypes.ValidateBasic<DefinedManifest, "wally.repository", string?>
		| validateTypes.LiteralString?,

	--- Globs of files always packaged, even when `exclude` matches them. Not a whitelist on its own: files it doesn't
	--- match are still packaged unless excluded, so pair it with `exclude = { "*" }` to package only these. `*`
	--- matches across '/' like `**`. Setting it stops Wally reading `.gitignore`. Requires `exclude`.
	read include:
		| validateTypes.RequiresProperty<
			DefinedManifest, "wally.include", "wally.exclude",
			"Wally still packages files include doesn't match; set exclude = { \"*\" } to package only these."
		>
		| validateTypes.ValidateBasic<DefinedManifest, "wally.include", { string }?>
		| { string }?,

	--- Globs of files left out of the package, unless `include` matches them. An excluded directory skips everything
	--- below it. pkgtool adds the `.pkg.luau` manifest, and keeps `wally.toml` packaged.
	read exclude: validateTypes.ValidateBasic<DefinedManifest, "wally.exclude", { string }?>
		| { string }?,

	--- Prevents publishing to Wally. Overrides the base `publish`.
	read private:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.private", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) Rewrite requires of `dependencies` for Wally's layout while publishing (needs a
	--- `default.project.json` whose tree `$path` is the source folder). Overrides the base `rewriteRequires`.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,

	--- Where the packages folders are in the DataModel, e.g. `game.ReplicatedStorage.Packages`. Only read in the root
	--- project. Written as `shared-packages` and `server-packages`.
	read place:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.place", Place?>
		| Place?,

	read dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.dependencies", { [string]: string }?>
		| { [string]: string }?,

	read server_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.server_dependencies", { [string]: string }?>
		| { [string]: string }?,

	read dev_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "wally.dev_dependencies", { [string]: string }?>
		| { [string]: string }?,
}

return nil
