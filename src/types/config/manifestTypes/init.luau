--[[
	The base `.pkg.luau` manifest type, with one optional section per package manager.

	Notes:
	* LUAU FIXME: Properties are read-only to work around an issue where they won't subtype properly with function
	  generics. `defineConfig` returns `DefinedManifest`, so callers never see them.
	* string/boolean are literals to work around an issue where literal widening causes overly eager evaluation (which
	  triggered a cyclic type function guard), and to allow proper string checking.
	* Downstream manifests perform their own validation with `DefinedManifest`.
]]

const validateTypes = require("./validateTypes")
const wally = require("@self/wally")
const pesde = require("@self/pesde")
const ember = require("@self/ember")
const forest = require("@self/forest")

-- stylua: ignore
export type Manifest<DefinedManifest> = {
	--- The project name.
	--- Must be in the form scope/name, containing only lowercase characters, digits, and '-'.
	read name:
		| validateTypes.ValidateStringPattern<
			DefinedManifest, "name", "^[%l%d%-]+/[%l%d%-]+$", "kebab-scope/kebab-name"
		>
		| validateTypes.LiteralString,

	--- The release version.
	--- Must comply with SemVer 2.0.0.
	read version: validateTypes.ValidateVersion<DefinedManifest> | validateTypes.LiteralString,

	--- The project license, an SPDX License Identifier.
	--- Required for publishing on some managers.
	read license:
		| validateTypes.ValidateBasic<DefinedManifest, "license", validateTypes.License?>
		| validateTypes.License?,

	--- Whether to publish the package.
	--- Acts as the default value when not explicitly defined in an individual manager's manifest.
	read publish: validateTypes.ValidateBasic<DefinedManifest, "publish", boolean?> | validateTypes.LiteralBoolean?,

	--- (pkgtool) While publishing, rewrite the package's requires of its dependencies (`require("@dep")`) into
	--- relative paths to where each manager installs them, so the package works without aliases. Applies to every
	--- manager section that doesn't set its own. Defaults to false.
	read rewriteRequires:
		| validateTypes.ValidateBasic<DefinedManifest, "rewriteRequires", boolean?>
		| validateTypes.LiteralBoolean?,

	--- (pkgtool) The package manager `pkgtool install` uses without `--with`. Must have a section.
	--- Defaults to the only section when there's just one.
	read devManager:
		| validateTypes.ValidateBasic<DefinedManifest, "devManager", "wally" | "pesde" | "ember" | "forest"?>
		| "wally"
		| "pesde"
		| "ember"
		| "forest"?,

	--- The project description, displayed on manifest websites.
	read description:
		| validateTypes.ValidateBasic<DefinedManifest, "description", string?>
		| validateTypes.LiteralString?,

	--- The authors of this project.
	read authors: validateTypes.ValidateBasic<DefinedManifest, "authors", { string }?> | { string }?,

	--- The repository URL of this project.
	read repository:
		| validateTypes.ValidateBasic<DefinedManifest, "repository", string?>
		| validateTypes.LiteralString?,

	--- Wally-specific manifest options.
	read wally: wally.Manifest<DefinedManifest>? | validateTypes.Absent<DefinedManifest, "wally">,

	--- pesde-specific manifest options.
	read pesde: pesde.Manifest<DefinedManifest>? | validateTypes.Absent<DefinedManifest, "pesde">,

	--- Ember-specific manifest options (formerly LPM).
	read ember: ember.Manifest<DefinedManifest>? | validateTypes.Absent<DefinedManifest, "ember">,

	--- Forest-specific manifest options.
	read forest: forest.Manifest<DefinedManifest>? | validateTypes.Absent<DefinedManifest, "forest">,
}

return nil
