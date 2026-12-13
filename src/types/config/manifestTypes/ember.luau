--[[
	Ember (formerly LPM) manifest options, rendered to `ember.toml`.
	https://emberpm.dev/docs/manifest

	Fields shared with the base manifest are mutually exclusive with it (define them in one place only).
	Annotate a field as `any` to deliberately override the base value.
]]

const validateTypes = require("../validateTypes")

--- `portable` is the current name of `luau` (embr 1.0.0-rc.6+)
export type Environment = "roblox" | "roblox_server" | "lune" | "lute" | "seal" | "zune" | "luau" | "portable"
export type Language = "luau" | "alloy" | "loom" | "luwu"

--- Version requirements for the runtime and language, e.g. `{ lune = ">=0.9.0" }`. A mismatch only warns.
export type Requires = {
	lune: string?,
	lute: string?,
	seal: string?,
	zune: string?,
	luau: string?,
	alloy: string?,
	loom: string?,
	luwu: string?,
}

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
	--- `.d.luau` paths, folders or globs. Defaults to every `.d.luau`, up to ten.
	definitions: { string }?,
	--- Runtime and language version requirements.
	requires: Requires?,
	--- Globs that make this a workspace root.
	workspace: { string }?,
}

-- Dependency specifiers. Every form also takes `target` (an `Environment`), `entry`, `features` and
-- `default_features` (written as `default-features`).
export type Specifier =
	-- Registry
	| {
		name: string,
		version: string,
		--- A channel to follow. Packages with channel dependencies can't be published.
		channel: string?,
		index: string?,
		--- Access key of an unlisted package (32 lowercase hex characters).
		key: string?,
		--- Skipped with a notice when it doesn't resolve.
		optional: boolean?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}
	-- Registry, following a channel
	| {
		name: string,
		channel: string,
		version: string?,
		index: string?,
		key: string?,
		optional: boolean?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}
	-- Workspace member
	| {
		workspace: string,
		version: string?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}
	-- Inherited from the workspace root's `workspace.dependencies`
	| {
		workspace: true,
		optional: boolean?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}
	-- Path
	| {
		path: string,
		name: string?,
		version: string?,
		index: string?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}
	-- Git (at most one of `rev`, `tag` and `branch`; none means the default branch)
	| {
		git: string,
		rev: string?,
		tag: string?,
		branch: string?,
		name: string?,
		version: string?,
		index: string?,
		target: string?,
		entry: string?,
		features: { string }?,
		default_features: boolean?,
	}

--[[
	Editor shape: every specifier form as one record. Dependency fields are typed `Validate<..., Dependencies> |
	DependenciesShape`: the validator checks against the precise union above, while the shape only guides inference
	and autocomplete. A union of record forms in the shape would be walked for every dependency, which makes a full
	manifest too complex to type check.
]]
type SpecifierShape = {
	name: string?,
	workspace: (string | true)?,
	path: string?,
	git: string?,
	rev: string?,
	tag: string?,
	branch: string?,
	version: string?,
	channel: string?,
	index: string?,
	key: string?,
	optional: boolean?,
	target: string?,
	entry: string?,
	features: { string }?,
	default_features: boolean?,
}
type DependenciesShape = { [string]: SpecifierShape }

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

	--- An http:// or https:// URL, at most 256 characters.
	read homepage:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.homepage", string?>
		| validateTypes.LiteralString?,

	--- Path to a `.png`, `.jpg`, `.webp` or `.gif` logo, at most 512 KiB.
	read logo: validateTypes.ValidateBasic<DefinedManifest, "ember.logo", string?> | validateTypes.LiteralString?,

	--- Set on first publish; afterwards it must match or be absent. Defaults to `public`.
	read visibility:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.visibility", "public" | "unlisted" | "private"?>
		| "public"
		| "unlisted"
		| "private"?,

	--- Prevents publishing to Ember. Overrides the base `publish`.
	read private:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.private", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) Rewrite requires of dependencies for Ember's layout while publishing. Overrides the base
	--- `rewriteRequires`.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,

	--- The package's runtime, language, entry point and publish file selection. A list (written as `[[target]]`)
	--- publishes several targets; the first is the project's own.
	read target:
		| validateTypes.ValidateRequired<DefinedManifest, "ember.target", Target | { Target }>
		| Target
		| { Target },

	--- Named indices. `default` overrides Ember's registry for dependencies that name no index.
	read indices:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.indices", { [string]: string }?>
		| { [string]: string }?,

	read dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.dependencies", Dependencies?>
		| DependenciesShape?,

	--- Installed only for this project. Written as `dev-dependencies`.
	read dev_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.dev_dependencies", Dependencies?>
		| DependenciesShape?,

	--- Never installed; linked to the consumer's copy. Written as `peer-dependencies`.
	read peer_dependencies:
		| validateTypes.ValidateBasic<DefinedManifest, "ember.peer_dependencies", Dependencies?>
		| DependenciesShape?,

	--- Feature names to lists of dependency aliases and other features to turn on, e.g.
	--- `{ default = { "Fmt" }, debug = {} }`. `default` is on by default.
	--- (Checked when publishing, not in the editor.)
	read features: any,

	--- File features, by feature name: `{ entry = "src/extras.luau", files = { "src/extras/**" } }`. Each needs a
	--- matching `features` entry. Written as `feature-files`.
	--- (Checked when publishing, not in the editor.)
	read feature_files: any,

	--- Replaces dependencies of dependencies: dependency paths (aliases joined by '.', several joined by ',') to a
	--- specifier, or the alias of a dependency whose specifier to use, e.g. `["Traits.Promise"] = "Promise"`. Root
	--- manifest only.
	--- (Checked when publishing, not in the editor.)
	read overrides: any,

	--- `scope/name@version` to a patch file, written by `embr patch commit`. Root manifest only.
	--- (Checked when publishing, not in the editor.)
	read patches: any,

	--- Also publish to other managers: `wally` and `pesde` take `true` or `{ name: string?, index: string? }`,
	--- `forest` takes `true`.
	--- (Checked when publishing, not in the editor.)
	read mirrors: any,

	--- Workspace root settings: `{ dependencies = { ... } }`, which members inherit with `{ workspace = true }`.
	--- (Checked when publishing, not in the editor.)
	read workspace: any,

	--- Tool alias to `owner/repo@version`, `ember:scope/name@version` or `npm:package@version`.
	--- (Checked when publishing, not in the editor.)
	read tools: any,

	--- Commands run with `embr run <name>`: a shell string, or a list run at once.
	--- (Checked when publishing, not in the editor.)
	read scripts: any,

	--- The place `embr studio open` opens: `universe` and `place` (positive integers) or `file` (`.rbxl`/`.rbxlx`).
	--- Also `sync` (`"azul"` or `"rojo"`), `sync_dir`, `roblox_packages` and `server_packages`.
	--- (Checked when publishing, not in the editor.)
	read studio: any,

	--- Install settings: `requires` (`"string"` or `"instance"`), `aliases`, `definition_files`, and
	--- `<environment>_packages_out` folders (e.g. `roblox_packages_out = "Packages"`).
	--- (Checked when publishing, not in the editor.)
	read config: any,

	--- Syntax highlighting rules for the package page: `{ rules = { { languages, type, words or match, before? } } }`.
	--- (Checked when publishing, not in the editor.)
	read highlight: any,

	--- (pkgtool) Only publish these targets, passed as `embr publish --target <id>`.
	read targets: validateTypes.ValidateBasic<DefinedManifest, "ember.targets", { string }?> | { string }?,
}

return nil
