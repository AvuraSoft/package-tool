--[[
	Rewrites a package's requires of its dependencies for each manager's install layout (`rewriteRequires`).

	Source code requires dependencies by alias (`require("@weavm")`), which resolves only where an alias config
	defines it: Lute reads the root project's `.luaurc` or `.config.luau`, and Roblox reads the `.config` ModuleScript
	closest to the requiring script (the `.config.luau` format), both belonging to whoever runs the code, not to the
	package. Every manager installs a link to each of a package's dependencies at a fixed place relative to the
	package, named after the dependency's key in the manifest. So while publishing, each alias require of a dependency
	becomes a relative require of that link, and the published package finds its dependencies wherever it's installed,
	with no setup by the consumer.

	Roblox targets (Wally, and pesde or Ember with a `roblox` or `roblox_server` environment) also get warnings,
	since Roblox reads alias configs that ship inside the package:
	* A `.config.luau` or `.config.lua` in the source folder applies in every installed copy, so an alias in it that
	  points outside the package (e.g. at the author's own `Packages` folder) is broken there. Aliases pointing inside
	  the source folder, or at a dependency's link, are fine.
	* An alias require left as it is that no shipped config in or above its file defines resolves only if the
	  consumer's game happens to define the same alias.

	Where each manager puts the link to dependency `dep` (checked with wally 0.3.2, pesde 0.7.4 and Ember by
	installing real packages; in a Wally-shaped tree in Roblox Studio for Wally):
	* Wally: beside the package's Instance, which is the `$path` of the package's `default.project.json`. With
	  `"$path": "src"`, the link is where `src/../dep` would be. Wally installs are Roblox only.
	* pesde: `<package root>/<environment>_packages/dep` (`luau_packages`, `roblox_packages`, ...).
	* Ember: `<package root>/packages/<environment>/dep`, the environment being the dependency's `target` when it has
	  one, otherwise the package's (its first target, for a target list). Per Ember's `[config]` docs, `roblox_server`
	  installs to `packages/server`, `portable` (formerly `luau`) to `packages/luau` (`packages/luwu` in a Luwu
	  project), and `config.<environment>_packages_out` moves a folder.
	* Forest: not checked, so not supported.

	A relative require counts from the requiring file: `./` is the file's own folder, except in an `init.luau`, where
	it's the folder's parent (the module is the folder). Lute and Roblox (through Rojo) agree on this, so one rewritten
	copy works on both. Only runtime dependencies are rewritten: Wally's `dependencies`, pesde's `dependencies` and
	`peer_dependencies`, and Ember's `dependencies` and `peer_dependencies`. Other aliases (`@self`, `@game`, `@lute/...`, dev dependencies)
	are left alone. A require of a path inside a dependency (`@weavm/lute`) is an error: links exist only for a
	package's entry.

	Files rewritten: every `.luau` and `.lua` file in the folder holding the package's entry module (pesde's
	`target.lib`, Ember's `target.main`, Wally's project `$path`), which must not be the project root.

	Example:
	```luau
	const plan = requires.plan(".", resolved)
	for _, change in plan.changes do
		print(`{change.file}:{change.line}: {change.from} -> {change.to}`)
	end
	```
]]

const fs = require("@std/fs")
const json = require("@std/json")
const path = require("@std/path")
const printer = require("@std/syntax/printer")
const query = require("@std/syntax/query")
const syntax = require("@std/syntax")
const SyntaxTypes = require("@std/syntax/types")
const utils = require("@std/syntax/utils")

const CoreTypes = require("./types")
const configLuau = require("../lib/configLuau")

-- Types --
type Resolved = CoreTypes.Resolved

--- A dependency's link, as the package's source sees it
export type Link = {
	--- The dependency's key in the manifest, as written
	name: string,
	--- Where the link is, relative to the project directory and without its extension, e.g. "packages/luau/weavm"
	path: string,
}

export type Layout = {
	--- Folder whose files are rewritten, relative to the project directory ('/'-separated)
	sourceRoot: string,
	--- Links by lowercase dependency key (aliases are case-insensitive)
	links: { [string]: Link },
}

export type Change = {
	--- File path relative to the project directory ('/'-separated)
	file: string,
	line: number,
	from: string,
	to: string,
}

export type FileResult = {
	--- The new source, or the old one when nothing changed or there were errors
	source: string,
	changes: { Change },
	errors: { string },
	--- Aliases left as they are because they aren't dependencies, e.g. "@lute"
	kept: { string },
}

export type Plan = {
	--- Rewritten files, for `staging.withFiles`
	files: { { name: string, contents: string } },
	changes: { Change },
	errors: { string },
	--- Alias problems that only show in installed copies on Roblox, see the top of this file
	warnings: { string },
	--- Aliases left as they are in any file, sorted
	kept: { string },
}

-- Constants --

--- Dependency tables whose packages are installed for consumers
const RUNTIME_DEPENDENCIES = table.freeze({
	wally = { "dependencies" },
	pesde = { "dependencies", "peer_dependencies" },
	ember = { "dependencies", "peer_dependencies" },
	forest = {},
} :: { [CoreTypes.ManagerId]: { string } })

--- Aliases that resolve without an alias config: the module's own folder, and Roblox's DataModel
const BUILTIN_ALIASES = table.freeze({ self = true, game = true } :: { [string]: boolean })

--- Environments whose packages run on Roblox
const ROBLOX_ENVIRONMENTS = table.freeze({ roblox = true, roblox_server = true } :: { [string]: boolean })

--- Ember's install folder for each environment: the `config` key that moves it, and its default
const EMBER_PACKAGE_FOLDERS = table.freeze({
	roblox = { "roblox_packages_out", "packages/roblox" },
	roblox_server = { "server_packages_out", "packages/server" },
	lune = { "lune_packages_out", "packages/lune" },
	luau = { "luau_packages_out", "packages/luau" },
	portable = { "luau_packages_out", "packages/luau" },
	lute = { "lute_packages_out", "packages/lute" },
	seal = { "seal_packages_out", "packages/seal" },
	zune = { "zune_packages_out", "packages/zune" },
} :: { [string]: { string } })

--- File names Rojo syncs as the `.config` ModuleScript Roblox reads aliases from
const CONFIG_FILES = table.freeze({ [".config.luau"] = true, [".config.lua"] = true } :: { [string]: boolean })

-- Functions --

--[[
	Splits a relative path into its segments, dropping `.` and empty segments and accepting `\` as a separator.
]]
const function segments(relativePath: string): { string }
	const out: { string } = {}
	for segment in string.gmatch(string.gsub(relativePath, "\\", "/"), "[^/]+") do
		if segment ~= "." then
			table.insert(out, segment)
		end
	end

	return out
end

--[[
	Returns the folder part of a relative path ("" for a path with no folder), normalized to '/' separators.
]]
const function dirname(relativePath: string): string
	const parts = segments(relativePath)
	table.remove(parts)
	return table.concat(parts, "/")
end

const function isLuauFile(name: string): boolean
	return string.match(name, "%.luau$") ~= nil or string.match(name, "%.lua$") ~= nil
end

const function isConfigFile(relativePath: string): boolean
	const parts = segments(relativePath)
	return CONFIG_FILES[parts[#parts]] == true
end

--[[
	The package's own target: Ember's `target` may be a list, whose first entry is the project's.
]]
const function primaryTarget(m: { [string]: any }): { [string]: any }?
	const target = m.target
	if type(target) ~= "table" then
		return nil
	end

	return if target[1] ~= nil then target[1] else target
end

--[[
	Whether the package runs on Roblox, where alias configs shipped in the package take effect.
]]
const function runsOnRoblox(r: Resolved): boolean
	if r.manager == "wally" then
		return true
	end

	const target = primaryTarget(r.manifest)
	return target ~= nil and ROBLOX_ENVIRONMENTS[target.environment] == true
end

--[[
	The folder, relative to the package root, where Ember installs dependencies for `environment`.
]]
const function emberPackageFolder(m: { [string]: any }, environment: string, language: string?): string
	const folder = EMBER_PACKAGE_FOLDERS[environment]
	if folder == nil then
		return `packages/{environment}`
	end

	const config: { [string]: string }? = m.config
	const configured = if config then config[folder[1]] else nil
	if configured then
		return table.concat(segments(configured), "/")
	end

	if folder[1] == "luau_packages_out" and language == "luwu" then
		return "packages/luwu"
	end

	return folder[2]
end

--[[
	Joins a relative path onto a folder, both relative to the project directory.

	@return The joined path ('/'-separated), or nil when it climbs above the project directory.
]]
const function joinPath(folder: string, relativePath: string): string?
	const parts = segments(folder)
	for _, segment in segments(relativePath) do
		if segment == ".." then
			if #parts == 0 then
				return nil
			end
			table.remove(parts)
		else
			table.insert(parts, segment)
		end
	end

	return table.concat(parts, "/")
end

const function isInside(target: string, folder: string): boolean
	return target == folder or string.sub(target, 1, #folder + 1) == `{folder}/`
end

--[[
	Checks the aliases of a `.config.luau` shipped in the source folder, which apply in every installed copy on Roblox.

	@param configFile The config's path relative to the project directory.
	@param defined Collects the aliases that resolve in installed copies, by lowercase name.
	@return Warnings for aliases that don't.
]]
const function checkConfig(source: string, configFile: string, l: Layout, defined: { [string]: boolean }): { string }
	const warnings: { string } = {}
	const aliases, err = configLuau.listAliases(source)
	if not aliases then
		return { `{configFile} {err}, so its aliases can't be checked; Roblox reads it in installed copies` }
	end

	const linkPaths: { [string]: boolean } = {}
	for _, link in l.links do
		linkPaths[link.path] = true
	end

	const folder = dirname(configFile)
	const names: { string } = {}
	for name in aliases do
		table.insert(names, name)
	end
	table.sort(names)

	for _, name in names do
		const lookup = aliases[name]
		const value = lookup.current :: string
		if not lookup.literal then
			table.insert(
				warnings,
				`{configFile}: alias "{name}" isn't a string literal, so pkgtool can't check that it resolves in \z
				installed copies; Roblox reads this config there`
			)
			continue
		end

		-- Home-relative and absolute paths only exist on the author's machine
		const isRelative = not string.find(value, "^[~/\\]") and not string.find(value, "^%a:")
		const target = if isRelative then joinPath(folder, value) else nil
		if target and (isInside(target, l.sourceRoot) or linkPaths[target]) then
			defined[string.lower(name)] = true
			continue
		end

		table.insert(
			warnings,
			`{configFile}: alias "{name}" points to "{value}", outside the package's source folder \z
			{l.sourceRoot}; Roblox reads this config in installed copies, where that path won't exist`
		)
	end

	return warnings
end

--[[
	The relative require that reaches `target` from the file `fromFile`, both relative to the project directory.

	@return The require path (`./x` or `../x`), or nil and why it can't be written.
]]
const function requirePath(fromFile: string, target: string): (string?, string?)
	const base = segments(fromFile)
	const fileName = table.remove(base) :: string
	-- An init module is its folder, so its `./` is the folder's parent
	if string.match(fileName, "^init%.luau?$") then
		if #base == 0 then
			return nil, `{fromFile} is an init module at the project root, so no relative require can leave it`
		end
		table.remove(base)
	end

	const goal = segments(target)
	local common = 0
	while common < #base and common < #goal and base[common + 1] == goal[common + 1] do
		common += 1
	end

	const rest = table.concat(goal, "/", common + 1)
	const ups = #base - common
	return if ups == 0 then `./{rest}` else `{string.rep("../", ups)}{rest}`, nil
end

--[[
	Returns the manager's install layout for the package.

	@param projectTree The `$path` of the project's `default.project.json` tree, for Wally.
	@return The layout, or nil and why requires can't be rewritten for this manager.
]]
const function layout(r: Resolved, projectTree: string?): (Layout?, string?)
	const m = r.manifest
	if r.manager == "forest" then
		return nil,
			"rewriteRequires isn't supported for Forest yet (its install layout hasn't been checked); \z
			set forest.rewriteRequires = false to publish without rewriting"
	end

	-- Where links live relative to the package's source, for a dependency with this specifier
	local linkFolder: (specifier: any) -> string
	local entry: string?
	local entryField: string
	if r.manager == "wally" then
		entryField = `the "$path" of the tree in default.project.json`
		entry = projectTree
		-- The package's Instance is the tree's `$path`, and links are its siblings
		const linkDir = if projectTree then dirname(projectTree) else ""
		linkFolder = function(_specifier: any): string
			return linkDir
		end
	elseif r.manager == "pesde" then
		entryField = "pesde.target.lib"
		entry = m.target and m.target.lib
		const folder = `{m.target.environment}_packages`
		linkFolder = function(_specifier: any): string
			return folder
		end
	else
		const target = primaryTarget(m) :: { [string]: any }
		entryField = if m.target[1] ~= nil then "ember.target[1].main" else "ember.target.main"
		entry = target.main
		linkFolder = function(specifier: any): string
			const environment = if type(specifier) == "table" and specifier.target
				then specifier.target
				else target.environment
			return emberPackageFolder(m, environment, target.language)
		end
	end

	if entry == nil then
		return nil, `rewriteRequires needs {entryField}, to know which files are the package's source`
	end
	if r.manager == "wally" and isLuauFile(entry) then
		return nil, `rewriteRequires needs {entryField} to be a folder (e.g. "src"), found the file "{entry}"`
	end

	-- Wally's `$path` is the source folder itself; the others name the entry module inside it
	const sourceRoot = if r.manager == "wally" then table.concat(segments(entry), "/") else dirname(entry)
	if sourceRoot == "" then
		return nil,
			`rewriteRequires needs the package's entry module in a folder (e.g. src/init.luau), found {entryField} \z
			= "{entry}" at the project root`
	end

	const links: { [string]: Link } = {}
	for _, tableName in RUNTIME_DEPENDENCIES[r.manager] do
		const dependencies = m[tableName]
		if type(dependencies) ~= "table" then
			continue
		end

		for key, specifier in dependencies do
			const folder = linkFolder(specifier)
			links[string.lower(key)] = {
				name = key,
				path = if folder == "" then key else `{folder}/{key}`,
			}
		end
	end

	return { sourceRoot = sourceRoot, links = links }, nil
end

--[[
	Rewrites the requires of dependencies in one file's source.

	@param fromFile The file's path relative to the project directory, which relative requires count from.
]]
const function rewrite(source: string, fromFile: string, l: Layout): FileResult
	const result: FileResult = { source = source, changes = {}, errors = {}, kept = {} }

	const ok, parsed = pcall(syntax.parse, source)
	if not ok then
		table.insert(result.errors, `{fromFile} could not be parsed: {parsed}`)
		return result
	end

	const parseResult = parsed :: syntax.CstParseResult
	const replacements: SyntaxTypes.Replacements = {}
	const changes: { Change } = {}
	const kept: { [string]: boolean } = {}

	for _, call in query.findAllFromRoot(parseResult, utils.isRequireCall).nodes do
		const argument = call.arguments[1]
		const literal = if argument then utils.isExprConstantString(argument) else nil
		if not literal then
			continue
		end

		const target = literal.value.text
		const alias, slash = string.match(target, "^@([^/]+)(/?)")
		if not alias then
			continue
		end

		const lowered = string.lower(alias)
		const link = l.links[lowered]
		if not link then
			if not BUILTIN_ALIASES[lowered] then
				kept[`@{alias}`] = true
			end
			continue
		end

		const line = literal.location.beginLine
		if slash ~= "" then
			table.insert(
				result.errors,
				`{fromFile}:{line}: require("{target}") reaches inside dependency "{link.name}", but installed \z
				packages expose only their entry; require "@{alias}" and index the module instead`
			)
			continue
		end

		const newPath, pathError = requirePath(fromFile, link.path)
		if not newPath then
			table.insert(result.errors, `{fromFile}:{line}: {pathError}`)
			continue
		end

		const quote = if literal.quoteStyle == "single" then "'" elseif literal.quoteStyle == "interp" then "`" else '"'
		replacements[literal] = { content = `{quote}{newPath}{quote}`, preserveTrivia = true }
		table.insert(changes, { file = fromFile, line = line, from = target, to = newPath })
	end

	for alias in kept do
		table.insert(result.kept, alias)
	end
	table.sort(result.kept)

	if #result.errors > 0 or #changes == 0 then
		return result
	end

	result.source = printer.printFile(parseResult, replacements)
	result.changes = changes
	return result
end

--[[
	Returns the `$path` of the tree in `<dir>/default.project.json`, or nil and why there is none.
]]
const function readProjectTree(dir: string): (string?, string?)
	const filePath = path.format(path.join(dir, "default.project.json"))
	if not fs.exists(filePath) then
		return nil, "rewriteRequires for Wally needs a default.project.json, whose tree is the package's Instance"
	end

	const ok, decoded = pcall(json.deserialize, fs.readFileToString(filePath))
	const tree: any = if ok and type(decoded) == "table" then (decoded :: any).tree else nil
	const treePath: any = if type(tree) == "table" then tree["$path"] else nil
	if type(treePath) ~= "string" then
		return nil,
			`default.project.json needs a tree with a "$path" (the folder Wally packages as the package's \z
			Instance) for rewriteRequires`
	end

	return treePath, nil
end

--[[
	Appends the `.luau` and `.lua` files under `<dir>/<relative>` to `out`, as paths relative to `dir`, sorted.
]]
const function listSourceFiles(dir: string, relative: string, out: { string }): { string }
	const entries: { fs.DirectoryEntry } = fs.listDirectory(path.format(path.join(dir, relative)))
	table.sort(entries, function(a: fs.DirectoryEntry, b: fs.DirectoryEntry): boolean
		return a.name < b.name
	end)

	for _, entry in entries do
		const child = `{relative}/{entry.name}`
		if entry.type == "dir" then
			listSourceFiles(dir, child, out)
		elseif entry.type == "file" and isLuauFile(entry.name) then
			table.insert(out, child)
		end
	end

	return out
end

--[[
	Plans the rewrite of a package's source for one manager, reading files from the project directory `dir`.
]]
const function plan(dir: string, r: Resolved): Plan
	const result: Plan = { files = {}, changes = {}, errors = {}, warnings = {}, kept = {} }

	local projectTree: string? = nil
	if r.manager == "wally" then
		const treePath, treeError = readProjectTree(dir)
		if not treePath then
			table.insert(result.errors, treeError :: string)
			return result
		end
		projectTree = treePath
	end

	const l, layoutError = layout(r, projectTree)
	if not l then
		table.insert(result.errors, layoutError :: string)
		return result
	end

	const rootPath = path.format(path.join(dir, l.sourceRoot))
	if not fs.exists(rootPath) or fs.type(rootPath) ~= "dir" then
		table.insert(result.errors, `rewriteRequires: the source folder {l.sourceRoot} doesn't exist`)
		return result
	end

	const files = listSourceFiles(dir, l.sourceRoot, {})
	const onRoblox = runsOnRoblox(r)

	-- Aliases that shipped configs resolve in installed copies, by the config's folder
	const definedIn: { [string]: { [string]: boolean } } = {}
	if onRoblox then
		for _, file in files do
			if isConfigFile(file) then
				const defined: { [string]: boolean } = {}
				const source = fs.readFileToString(path.format(path.join(dir, file)))
				const warnings = checkConfig(source, file, l, defined)
				table.move(warnings, 1, #warnings, #result.warnings + 1, result.warnings)
				definedIn[dirname(file)] = defined
			end
		end
	end

	-- Whether a shipped config in the file's folder or one above it (within the source folder) defines the alias
	const function isDefinedFor(file: string, alias: string): boolean
		local folder = dirname(file)
		while isInside(folder, l.sourceRoot) do
			const defined = definedIn[folder]
			if defined and defined[alias] then
				return true
			end
			folder = dirname(folder)
		end
		return false
	end

	const kept: { [string]: boolean } = {}
	for _, file in files do
		if isConfigFile(file) then
			continue
		end

		const source = fs.readFileToString(path.format(path.join(dir, file)))
		const fileResult = rewrite(source, file, l)
		table.move(fileResult.errors, 1, #fileResult.errors, #result.errors + 1, result.errors)
		table.move(fileResult.changes, 1, #fileResult.changes, #result.changes + 1, result.changes)
		for _, alias in fileResult.kept do
			kept[alias] = true
			if onRoblox and not isDefinedFor(file, string.lower(string.sub(alias, 2))) then
				table.insert(
					result.warnings,
					`{file}: requires of {alias} are left as they are, and no config shipped in the package defines \z
					it, so on Roblox they resolve only if the consumer's game defines {alias}`
				)
			end
		end
		if fileResult.source ~= source then
			table.insert(result.files, { name = file, contents = fileResult.source })
		end
	end

	for alias in kept do
		table.insert(result.kept, alias)
	end
	table.sort(result.kept)

	return result
end

return table.freeze({
	requirePath = requirePath,
	layout = layout,
	rewrite = rewrite,
	plan = plan,
})
