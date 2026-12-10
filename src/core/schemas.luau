--[[
	Runtime schemas for `.pkg.luau` manifests.

	Mirrors `src/types/config/manifestTypes/`. Keep both in sync when adding or changing a field.

	Differences from the type layer:
	* Fields shared with the base manifest are not mutually exclusive here. At runtime a section value simply
	  overrides the base value (the type layer warns about duplicates at edit time, and `:: any` is invisible at
	  runtime).
	* Dependency `target` values are checked against the environment list, which the type layer can't do reliably.
]]

const schema = require("./schema")
const semver = require("./semver")

-- Shared pieces --

const NAME_PATTERN = "^[%l%d%-]+/[%l%d%-]+$"

--- Ember authors are GitHub usernames: alphanumerics and hyphens
const GITHUB_USERNAME_PATTERN = "^[%w%-]+$"

--- pesde authors: a name, optionally followed by `<email>` and/or `(website)`, in that order
const PESDE_AUTHOR_PATTERNS = table.freeze({
	"^[^<>()%s][^<>()]-$",
	"^[^<>()%s][^<>()]-%s+<[^<>%s]+>$",
	"^[^<>()%s][^<>()]-%s+%([^()%s]+%)$",
	"^[^<>()%s][^<>()]-%s+<[^<>%s]+>%s+%([^()%s]+%)$",
})
const PESDE_AUTHOR_PATTERN_NAME = "name <email> (website)"

--[[
	Whether `author` is in a form pesde accepts.
]]
const function isPesdeAuthor(author: string): boolean
	for _, pattern in PESDE_AUTHOR_PATTERNS do
		if string.match(author, pattern) then
			return true
		end
	end

	return false
end

const function checkPesdeAuthor(value: string): string?
	if isPesdeAuthor(value) then
		return nil
	end

	return `expected to match pattern {PESDE_AUTHOR_PATTERN_NAME}, got "{value}"`
end

const function checkVersion(value: string): string?
	const ok, errStack = semver.validate(value)
	if ok then
		return nil
	end

	return `is not a valid SemVer 2.0.0 version ("{value}"):\n{table.concat(errStack, "\n")}`
end

const STRING = schema.string()
const BOOLEAN = schema.boolean()
const STRING_ARRAY = schema.array(STRING)
const STRING_MAP = schema.map(STRING)
const VERSION = schema.string({ check = checkVersion })

-- Wally --

const WALLY = schema.record({
	name = schema.string({ pattern = NAME_PATTERN, patternName = "kebab-scope/kebab-name" }),
	description = STRING,
	version = VERSION,
	license = STRING,
	authors = STRING_ARRAY,
	realm = schema.enum({ "server", "shared" }),
	registry = STRING,
	homepage = STRING,
	repository = STRING,
	include = STRING_ARRAY,
	exclude = STRING_ARRAY,
	private = BOOLEAN,
	rewriteRequires = BOOLEAN,
	dependencies = STRING_MAP,
	server_dependencies = STRING_MAP,
	dev_dependencies = STRING_MAP,
}, "wally section")

-- pesde --

const PESDE_ENVIRONMENT = schema.enum({ "luau", "lune", "roblox", "roblox_server" })

const PESDE_SPECIFIER = schema.union("pesde dependency specifier", {
	schema.record({
		name = schema.required(STRING),
		version = schema.required(STRING),
		index = STRING,
		target = PESDE_ENVIRONMENT,
	}),
	schema.record({ wally = schema.required(STRING), version = schema.required(STRING), index = STRING }),
	schema.record({ repo = schema.required(STRING), rev = schema.required(STRING), path = STRING }),
	schema.record({ workspace = schema.required(STRING), version = schema.required(STRING) }),
})

const PESDE_DEPENDENCIES = schema.map(PESDE_SPECIFIER)

-- An override is a specifier, or the alias of a dependency whose specifier to use
const PESDE_OVERRIDES = schema.map(schema.union("pesde override (specifier or dependency alias)", {
	STRING,
	PESDE_SPECIFIER,
}))

-- Package name -> "<version> <target>" -> patch file
const PESDE_PATCHES = schema.map(STRING_MAP)

const PESDE = schema.record({
	name = schema.string({ pattern = "^[%l%d_]+/[%l%d_]+$", patternName = "snake_scope/snake_name" }),
	version = VERSION,
	description = STRING,
	license = STRING,
	authors = schema.array(schema.string({ check = checkPesdeAuthor })),
	repository = STRING,
	private = BOOLEAN,
	includes = STRING_ARRAY,
	target = schema.required(schema.record({
		environment = schema.required(PESDE_ENVIRONMENT),
		lib = STRING,
		bin = STRING,
		build_files = STRING_ARRAY,
		scripts = STRING_MAP,
	})),
	indices = STRING_MAP,
	wally_indices = STRING_MAP,
	scripts = STRING_MAP,
	engines = schema.record({ pesde = STRING, lune = STRING }),
	place = schema.record({ shared = STRING, server = STRING }),
	dependencies = PESDE_DEPENDENCIES,
	dev_dependencies = PESDE_DEPENDENCIES,
	peer_dependencies = PESDE_DEPENDENCIES,
	overrides = PESDE_OVERRIDES,
	patches = PESDE_PATCHES,
	index = STRING,
	rewriteRequires = BOOLEAN,
}, "pesde section")

-- Ember --

const EMBER_ENVIRONMENT = schema.enum({ "roblox", "roblox_server", "lune", "lute", "seal", "zune", "luau" })

const EMBER_SPECIFIER = schema.union("Ember dependency specifier", {
	schema.record({
		name = schema.required(STRING),
		version = schema.required(STRING),
		index = STRING,
		target = EMBER_ENVIRONMENT,
		entry = STRING,
	}),
	schema.record({ workspace = schema.required(STRING), version = schema.required(STRING) }),
})

const EMBER = schema.record({
	name = schema.string({ pattern = "^[%l%d_%-]+/[%l%d_%-]+$", patternName = "scope/name (lowercase)" }),
	version = VERSION,
	description = schema.string({ maxLength = 200 }),
	license = STRING,
	authors = schema.array(schema.string({ pattern = GITHUB_USERNAME_PATTERN, patternName = "GitHub username" })),
	repository = STRING,
	logo = STRING,
	private = BOOLEAN,
	target = schema.required(schema.record({
		environment = schema.required(EMBER_ENVIRONMENT),
		language = schema.enum({ "luau", "alloy", "loom", "luwu" }),
		main = STRING,
		includes = STRING_ARRAY,
		excludes = STRING_ARRAY,
		workspace = STRING_ARRAY,
	})),
	indices = STRING_MAP,
	dependencies = schema.map(EMBER_SPECIFIER),
	targets = STRING_ARRAY,
	rewriteRequires = BOOLEAN,
}, "ember section")

-- Forest --

const FOREST_DEPENDENCY = schema.union("Forest dependency", {
	STRING,
	schema.record({ version = schema.required(STRING), alias = STRING }),
})

const FOREST = schema.record({
	author = schema.string({ pattern = "^[%l%d%-]+$", patternName = "kebab-scope" }),
	name = schema.string({ pattern = "^[%l%d%-]+$", patternName = "kebab-name" }),
	version = VERSION,
	description = STRING,
	license = STRING,
	platform = schema.required(schema.enum({ "roblox", "uefn" })),
	root = STRING,
	packagesDir = schema.string({
		pattern = "^%a[%w_%-]*$",
		patternName = "a letter followed by letters, digits, '_' or '-'",
		maxLength = 64,
	}),
	visibility = schema.enum({ "public", "private" }),
	dependencies = schema.map(FOREST_DEPENDENCY, NAME_PATTERN, "scope/name"),
	private = BOOLEAN,
	rewriteRequires = BOOLEAN,
}, "forest section")

-- Base manifest --

const MANIFEST = schema.record({
	name = schema.required(schema.string({ pattern = NAME_PATTERN, patternName = "kebab-scope/kebab-name" })),
	version = schema.required(VERSION),
	license = STRING,
	publish = BOOLEAN,
	rewriteRequires = BOOLEAN,
	devManager = schema.enum({ "wally", "pesde", "ember", "forest" }),
	description = STRING,
	authors = STRING_ARRAY,
	repository = STRING,
	wally = WALLY,
	pesde = PESDE,
	ember = EMBER,
	forest = FOREST,
}, "manifest")

return table.freeze({
	NAME_PATTERN = NAME_PATTERN,
	GITHUB_USERNAME_PATTERN = GITHUB_USERNAME_PATTERN,
	PESDE_AUTHOR_PATTERN_NAME = PESDE_AUTHOR_PATTERN_NAME,
	isPesdeAuthor = isPesdeAuthor,
	MANIFEST = MANIFEST,
	WALLY = WALLY,
	PESDE = PESDE,
	EMBER = EMBER,
	FOREST = FOREST,
})
