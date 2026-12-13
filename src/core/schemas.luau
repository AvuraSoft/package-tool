--[[
	Runtime schemas for `.pkg.luau` manifests.

	Mirrors `src/types/config/manifestTypes/`. Keep both in sync when adding or changing a field.

	Differences from the type layer:
	* Fields shared with the base manifest are not mutually exclusive here. At runtime a section value simply
	  overrides the base value (the type layer warns about duplicates at edit time, and `:: any` is invisible at
	  runtime).
	* Dependency `target` values are checked against the environment list, which the type layer can't do reliably.
	* Ember dependency specifiers, and pesde's Git and path specifiers, are told apart here. The type layer merges them
	  into looser records, since a union of every form makes a full manifest too complex to type check.
	* Rules spanning several fields (e.g. at most one of `rev`, `tag` and `branch`) are checked in `validate.luau`.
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
	realm = schema.enum({ "server", "shared", "dev" }),
	registry = STRING,
	homepage = STRING,
	repository = STRING,
	include = STRING_ARRAY,
	exclude = STRING_ARRAY,
	private = BOOLEAN,
	rewriteRequires = BOOLEAN,
	place = schema.record({ shared_packages = STRING, server_packages = STRING }),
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
	schema.record({ path = schema.required(STRING) }),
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
	workspace_members = STRING_ARRAY,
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

const EMBER_NAME = schema.string({ pattern = "^[%l%d_%-]+/[%l%d_%-]+$", patternName = "scope/name (lowercase)" })

--- `portable` is the current name of `luau` (embr 1.0.0-rc.6+), both are accepted
const EMBER_ENVIRONMENT = schema.enum({ "roblox", "roblox_server", "lune", "lute", "seal", "zune", "luau", "portable" })

const EMBER_LANGUAGE = schema.enum({ "luau", "alloy", "loom", "luwu" })

--[[
	Feature names: 1-64 ASCII letters, digits, '_' or '-', starting with a letter or digit.
]]
const function checkFeatureName(name: string): string?
	if #name <= 64 and string.match(name, "^[%w][%w_%-]*$") then
		return nil
	end

	return `expected to be a feature name (1-64 letters, digits, '_' or '-', starting with a letter or digit)`
end

const function checkFileFeatureName(name: string): string?
	if name == "default" then
		return `cannot be "default", which only [features] may define`
	end

	return checkFeatureName(name)
end

const FEATURE_NAME = schema.string({ check = checkFeatureName })

const function checkGitUrl(url: string): string?
	if
		string.match(url, "^https://%S+$")
		or string.match(url, "^ssh://%S+$")
		or string.match(url, "^[^@/:%s]+@[^/:%s]+:%S+$")
	then
		return nil
	end

	return `expected to be an https://, ssh:// or user@host:path Git URL, got "{url}"`
end

const function checkUnlistedKey(key: string): string?
	if #key == 32 and string.match(key, "^[%da-f]+$") then
		return nil
	end

	return `expected to be 32 lowercase hexadecimal characters, got "{key}"`
end

--- Keys every Ember dependency form takes
const function emberSpecifier(fields: { [string]: schema.Schema }): schema.Schema
	const out: { [string]: schema.Schema } = {
		target = EMBER_ENVIRONMENT,
		entry = STRING,
		features = schema.array(FEATURE_NAME),
		default_features = BOOLEAN,
	}
	for key, field in fields do
		out[key] = field
	end

	return schema.record(out)
end

const EMBER_SPECIFIER = schema.union("Ember dependency specifier", {
	-- Registry
	emberSpecifier({
		name = schema.required(EMBER_NAME),
		version = schema.required(STRING),
		channel = STRING,
		index = STRING,
		key = schema.string({ check = checkUnlistedKey }),
		optional = BOOLEAN,
	}),
	-- Registry, following a channel (the version is optional)
	emberSpecifier({
		name = schema.required(EMBER_NAME),
		channel = schema.required(STRING),
		version = STRING,
		index = STRING,
		key = schema.string({ check = checkUnlistedKey }),
		optional = BOOLEAN,
	}),
	-- Workspace member
	emberSpecifier({ workspace = schema.required(EMBER_NAME), version = STRING }),
	-- Inherited from the workspace root's `workspace.dependencies`
	emberSpecifier({ workspace = schema.required(schema.literal(true)), optional = BOOLEAN }),
	-- Path
	emberSpecifier({ path = schema.required(STRING), name = EMBER_NAME, version = STRING, index = STRING }),
	-- Git (at most one of rev, tag and branch, checked in validate.luau)
	emberSpecifier({
		git = schema.required(schema.string({ check = checkGitUrl })),
		rev = STRING,
		tag = STRING,
		branch = STRING,
		name = EMBER_NAME,
		version = STRING,
		index = STRING,
	}),
})

const EMBER_DEPENDENCIES = schema.map(EMBER_SPECIFIER)

--[[
	Override keys: dependency paths of at least two aliases joined by '.', several paths joined by ','.
]]
const function checkEmberOverridePath(key: string): string?
	for _, path in string.split(key, ",") do
		const trimmed = string.match(path, "^%s*(.-)%s*$") :: string
		const aliases = string.split(trimmed, ".")
		local valid = #aliases >= 2
		for _, alias in aliases do
			if alias == "" or string.find(alias, "%s") then
				valid = false
			end
		end

		if not valid then
			return `expected to be a dependency path such as "Traits.Promise" (several joined by ','), got "{key}"`
		end
	end

	return nil
end

--[[
	Patch keys: an exact `scope/name@version`.
]]
const function checkEmberPatchKey(key: string): string?
	const name, version = string.match(key, "^([%l%d_%-]+/[%l%d_%-]+)@(.+)$")
	if name and semver.validate(version :: string) then
		return nil
	end

	return `expected to be scope/name@version, got "{key}"`
end

--[[
	Tool aliases `embr` and `embx` are reserved by Ember.
]]
const function checkEmberToolAlias(alias: string): string?
	if alias == "embr" or alias == "embx" then
		return `is reserved by Ember`
	end

	return nil
end

const function checkEmberTool(value: string): string?
	if
		string.match(value, "^[^/@:]+/[^/@]+@[^@]+$")
		or string.match(value, "^ember:[^/@:]+/[^/@]+@[^@]+$")
		or string.match(value, "^npm:[^/@]+@[^@]+$")
		or string.match(value, "^npm:@[^/@]+/[^/@]+@[^@]+$")
	then
		return nil
	end

	return `expected to be owner/repo@version, ember:scope/name@version or npm:package@version, got "{value}"`
end

const function checkHomepage(url: string): string?
	return if string.match(url, "^https?://") then nil else `expected to be an http:// or https:// URL, got "{url}"`
end

const function checkLogo(file: string): string?
	const lower = string.lower(file)
	for _, extension in { ".png", ".jpg", ".jpeg", ".webp", ".gif" } do
		if string.sub(lower, -#extension) == extension then
			return nil
		end
	end

	return `expected to be a .png, .jpg, .jpeg, .webp or .gif file, got "{file}"`
end

const function checkPlaceFile(file: string): string?
	return if string.match(string.lower(file), "%.rbxlx?$")
		then nil
		else `expected to be a .rbxl or .rbxlx file, got "{file}"`
end

--- Printable ASCII, not starting or ending with a space
const function checkHighlightWord(word: string): string?
	if string.match(word, "^[!-~]$") or string.match(word, "^[!-~][ -~]*[!-~]$") then
		return nil
	end

	return `expected to be printable ASCII without leading or trailing spaces, got "{word}"`
end

const function checkHighlightPattern(pattern: string): string?
	return if string.match(pattern, "^[ -~]+$") then nil else `expected to be printable ASCII, got "{pattern}"`
end

const EMBER_TARGET = schema.record({
	environment = schema.required(EMBER_ENVIRONMENT),
	language = EMBER_LANGUAGE,
	main = STRING,
	includes = STRING_ARRAY,
	excludes = STRING_ARRAY,
	definitions = STRING_ARRAY,
	requires = schema.record({
		lune = STRING,
		lute = STRING,
		seal = STRING,
		zune = STRING,
		luau = STRING,
		alloy = STRING,
		loom = STRING,
		luwu = STRING,
	}),
	workspace = STRING_ARRAY,
}, "Ember target")

const EMBER_MIRROR = schema.union("boolean | { name: string?, index: string? }", {
	BOOLEAN,
	schema.record({ name = EMBER_NAME, index = STRING }),
})

const EMBER_HIGHLIGHT_RULE = schema.record({
	languages = schema.required(schema.array(schema.enum({ "luau", "aly", "alx", "loom", "luwu" }), { minItems = 1 })),
	type = schema.required(schema.enum({
		"namespace",
		"type",
		"class",
		"enum",
		"interface",
		"struct",
		"typeParameter",
		"parameter",
		"variable",
		"property",
		"enumMember",
		"event",
		"function",
		"method",
		"macro",
		"keyword",
		"modifier",
		"comment",
		"string",
		"number",
		"regexp",
		"operator",
		"decorator",
	})),
	words = schema.array(
		schema.string({ maxLength = 64, check = checkHighlightWord }),
		{ minItems = 1, maxItems = 64 }
	),
	match = schema.string({ maxLength = 256, check = checkHighlightPattern }),
	before = schema.string({ maxLength = 256, check = checkHighlightPattern }),
}, "Ember highlight rule")

const EMBER = schema.record({
	-- [package]
	name = EMBER_NAME,
	version = VERSION,
	description = schema.string({ maxLength = 200 }),
	license = STRING,
	authors = schema.array(schema.string({ pattern = GITHUB_USERNAME_PATTERN, patternName = "GitHub username" })),
	repository = STRING,
	homepage = schema.string({ maxLength = 256, check = checkHomepage }),
	logo = schema.string({ check = checkLogo }),
	visibility = schema.enum({ "public", "unlisted", "private" }),
	private = BOOLEAN,

	target = schema.required(schema.union("Ember target, or a list of them", {
		EMBER_TARGET,
		schema.array(EMBER_TARGET, { minItems = 1 }),
	})),
	indices = STRING_MAP,
	dependencies = EMBER_DEPENDENCIES,
	dev_dependencies = EMBER_DEPENDENCIES,
	peer_dependencies = EMBER_DEPENDENCIES,
	features = schema.map(schema.array(STRING), { keyCheck = checkFeatureName }),
	feature_files = schema.map(
		schema.record({
			entry = schema.required(STRING),
			files = schema.required(schema.array(STRING, { minItems = 1 })),
		}),
		{ keyCheck = checkFileFeatureName }
	),
	overrides = schema.map(
		schema.union("Ember override (specifier or dependency alias)", { STRING, EMBER_SPECIFIER }),
		{ keyCheck = checkEmberOverridePath }
	),
	patches = schema.map(STRING, { keyCheck = checkEmberPatchKey }),
	mirrors = schema.record({ wally = EMBER_MIRROR, pesde = EMBER_MIRROR, forest = BOOLEAN }),
	tools = schema.map(schema.string({ check = checkEmberTool }), { keyCheck = checkEmberToolAlias }),
	scripts = schema.map(schema.union("string | { string }", { STRING, schema.array(STRING, { minItems = 1 }) })),
	studio = schema.record({
		universe = schema.number({ integer = true, min = 1 }),
		place = schema.number({ integer = true, min = 1 }),
		file = schema.string({ check = checkPlaceFile }),
		sync = schema.enum({ "azul", "rojo" }),
		sync_dir = STRING,
		roblox_packages = STRING,
		server_packages = STRING,
	}),
	config = schema.record({
		requires = schema.enum({ "string", "instance" }),
		roblox_packages_out = STRING,
		server_packages_out = STRING,
		lune_packages_out = STRING,
		luau_packages_out = STRING,
		lute_packages_out = STRING,
		seal_packages_out = STRING,
		zune_packages_out = STRING,
		aliases = BOOLEAN,
		definition_files = BOOLEAN,
	}),
	highlight = schema.record({
		rules = schema.required(schema.array(EMBER_HIGHLIGHT_RULE, { minItems = 1, maxItems = 32 })),
	}),
	workspace = schema.record({ dependencies = EMBER_DEPENDENCIES }),

	-- pkgtool options
	targets = STRING_ARRAY,
	rewriteRequires = BOOLEAN,
}, "ember section")

-- Forest --

const FOREST_DEPENDENCY = schema.union("Forest dependency", {
	STRING,
	schema.record({ version = schema.required(STRING), alias = STRING }),
})

const FOREST_DEPENDENCIES = schema.map(FOREST_DEPENDENCY, { keyPattern = NAME_PATTERN, keyPatternName = "scope/name" })

--- Folder names: a letter, then letters, digits, '_' or '-', at most 64 characters
const FOREST_FOLDER_PATTERN = "^%a[%w_%-]*$"

const function checkForestMountPath(path: string): string?
	const folders = string.split(path, "/")
	for _, folder in folders do
		if not string.match(folder, "^[%w_%-]+$") then
			return `expected to be a relative folder path inside the project (no '.', '..' or empty parts)`
		end
	end

	const last = folders[#folders]
	if #last > 64 or not string.match(last, FOREST_FOLDER_PATTERN) then
		return `expected its last folder to start with a letter and be at most 64 characters`
	end

	return nil
end

const FOREST = schema.record({
	author = schema.string({ pattern = "^[%l%d%-]+$", patternName = "kebab-scope" }),
	name = schema.string({ pattern = "^[%l%d%-]+$", patternName = "kebab-name" }),
	version = VERSION,
	description = STRING,
	license = STRING,
	platform = schema.required(schema.enum({ "roblox", "uefn" })),
	root = STRING,
	packagesDir = schema.string({
		pattern = FOREST_FOLDER_PATTERN,
		patternName = "a letter followed by letters, digits, '_' or '-'",
		maxLength = 64,
	}),
	visibility = schema.enum({ "public", "private" }),
	dependencies = FOREST_DEPENDENCIES,
	mounts = schema.map(
		schema.record({ dependencies = FOREST_DEPENDENCIES }, "Forest mount"),
		{ keyCheck = checkForestMountPath }
	),
	overrides = schema.map(STRING, { keyPattern = NAME_PATTERN, keyPatternName = "scope/name" }),
	excludes = schema.map(STRING, { keyPattern = NAME_PATTERN, keyPatternName = "scope/name" }),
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
