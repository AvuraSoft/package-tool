--[[
	`pkgtool setup`: installs the `defineConfig` type definitions once per machine and points a project at them.

	1. Writes the type definitions embedded in pkgtool (`src/generated/typedefs.luau`) to
	   `~/.pkgtool/typedefs/<version>/config/`, replacing an older copy of the same version. `PKGTOOL_HOME`
	   moves `~/.pkgtool` elsewhere.
	2. Sets the `pkgtool` alias in the project's Luau config to `~/.pkgtool/typedefs/<version>`, so manifests
	   require the definitions as `@pkgtool/config`. The alias is written as `~/...` when it is
	   inside the home directory so the same config works for everyone. The config is the project's `.luaurc` or
	   `.config.luau`, whichever exists. With neither, a `.luaurc` is created, or a `.config.luau` when
	   `config = ".config.luau"`. Luau rejects a directory with both, so setup does too.

	Each pkgtool version installs its own directory, so projects pinned to different versions (e.g. through Rokit)
	each type check against the definitions of their version. After upgrading, re-running `setup` moves the alias to
	the new version. An alias that points somewhere else is only replaced with `--force`.

	Example:
	```luau
	const code = setup.run({ dir = "my-project" })
	```
]]

const fs = require("@std/fs")
const json = require("@std/json")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

const configLuau = require("../lib/configLuau")
const meta = require("../meta")
const orderedJson = require("../lib/orderedJson")
const output = require("../output")
const typedefs = require("../generated/typedefs")

-- Types --
--- A Luau config file name
export type ConfigFile = ".luaurc" | ".config.luau"

export type SetupOptions = {
	--- Project directory whose Luau config is updated, defaults to the current directory
	dir: string?,
	--- Config file to create when the project has neither, defaults to `.luaurc`
	config: ConfigFile?,
	--- Replace a `pkgtool` alias that doesn't point to pkgtool's type definitions
	force: boolean?,
	--- Directory to install into instead of `PKGTOOL_HOME` or `~/.pkgtool`
	home: string?,
}

export type Deps = {
	out: output.Output,
}

-- Constants --
const ALIAS_NAME = "pkgtool"
--- The module manifests require through the alias, as `@pkgtool/config`
const MODULE_NAME = "config"
const LUAURC: ConfigFile = ".luaurc"
const CONFIG_LUAU: ConfigFile = ".config.luau"
const LANGUAGE_MODE = "strict"

-- Functions --

const function join(...: string): string
	return path.format(path.join(...))
end

--[[
	Returns the absolute path with forward slashes, as written to the Luau config.
]]
const function normalise(dir: string): string
	return (string.gsub(path.format(path.resolve(dir)), "\\", "/"))
end

--[[
	Returns `PKGTOOL_HOME`, or `.pkgtool` in the home directory.
]]
const function defaultHome(): string
	const fromEnv = process.env.PKGTOOL_HOME
	if fromEnv and fromEnv ~= "" then
		return fromEnv
	end

	return join(path.format(process.homedir()), ".pkgtool")
end

--[[
	The directory the alias points at for this version. The type definitions are installed to its `config` folder.
]]
const function typesDirectory(home: string?): string
	return join(home or defaultHome(), "typedefs", meta.TOOL_VERSION)
end

--[[
	The alias value for a directory: `~/...` inside the home directory, otherwise the absolute path.
]]
const function aliasFor(dir: string): string
	const absolute = normalise(dir)
	const home = normalise(path.format(process.homedir()))

	-- Windows paths are case-insensitive
	const compare = if system.win32
		then string.lower
		else function(s: string): string
			return s
		end
	const prefix = `{home}/`
	if compare(string.sub(absolute, 1, #prefix)) == compare(prefix) then
		return `~/{string.sub(absolute, #prefix + 1)}`
	end

	return absolute
end

--[[
	Returns whether an alias was written by pkgtool (any version).
]]
const function isManagedAlias(value: string): boolean
	const slashes = string.gsub(value, "\\", "/")
	return string.find(slashes, "/typedefs/[^/]+/?$") ~= nil
end

--[[
	Copies decoded JSON without the userdata key `@std/json` tags objects with, keeping only string and number keys.
]]
const function plain(value: any): any
	if type(value) ~= "table" then
		return value
	end

	const out = {}
	for key, child in value do
		if type(key) == "string" or type(key) == "number" then
			out[key] = plain(child)
		end
	end
	return out
end

--[[
	Writes the type definitions to `dir`'s `config` folder, replacing everything in `dir`.

	@return The number of files written.
]]
const function installTypes(dir: string): number
	if fs.exists(dir) then
		fs.removeDirectory(dir, { recursive = true })
	end

	local count = 0
	for relative, contents in typedefs do
		const filePath = join(dir, MODULE_NAME, relative)
		fs.createDirectory(path.format(path.dirname(filePath)), { makeParents = true })
		fs.writeStringToFile(filePath, contents)
		count += 1
	end

	return count
end

--[[
	Reads the `pkgtool` alias from a `.luaurc` (nil source when the file doesn't exist).

	@return The alias's current value, or nil and an error.
]]
const function readLuaurcAlias(source: string?): (configLuau.Lookup?, string?)
	if source == nil then
		return { current = nil, literal = false }, nil
	end

	const ok, decoded = pcall(json.deserialize, source)
	if not ok or type(decoded) ~= "table" then
		return nil, "could not be parsed as JSON"
	end

	const config = plain(decoded)
	const value: any = if type(config.aliases) == "table" then config.aliases[ALIAS_NAME] else nil
	if value == nil or type(value) == "string" then
		return { current = value, literal = value ~= nil }, nil
	end

	-- A non-string value is shown as JSON
	return { current = json.serialize(value), literal = false }, nil
end

--[[
	Returns `.luaurc` contents with the `pkgtool` alias set to `alias`. The source must have been read with
	`readLuaurcAlias` first.
]]
const function writeLuaurcAlias(source: string?, alias: string): (string?, string?)
	const config: { [string]: any } = if source
		then plain(json.deserialize(source))
		else { languageMode = LANGUAGE_MODE }
	const aliases: { [string]: any } = if type(config.aliases) == "table" then config.aliases :: any else {}
	aliases[ALIAS_NAME] = alias
	config.aliases = aliases

	return orderedJson.serialize(config, { [""] = { "languageMode", "aliases" } }), nil
end

const function readConfigLuauAlias(source: string?): (configLuau.Lookup?, string?)
	if source == nil then
		return { current = nil, literal = false }, nil
	end

	return configLuau.findAlias(source, ALIAS_NAME)
end

const function writeConfigLuauAlias(source: string?, alias: string): (string?, string?)
	if source == nil then
		return configLuau.create({ languagemode = LANGUAGE_MODE, aliases = { [ALIAS_NAME] = alias } }), nil
	end

	return configLuau.setAlias(source, ALIAS_NAME, alias)
end

--[[
	The alias entry to add by hand, in the config file's syntax.
]]
const function manualHint(fileName: ConfigFile, alias: string): string
	if fileName == CONFIG_LUAU then
		return `add {ALIAS_NAME} = "{alias}" to luau.aliases yourself`
	end

	return `add "{ALIAS_NAME}": "{alias}" to its "aliases" yourself`
end

--[[
	Picks the config file to update: the one the project has, otherwise `preferred`.

	@return The file name, or nil when the project has both.
]]
const function chooseConfig(projectDir: string, preferred: ConfigFile?, out: output.Output): ConfigFile?
	const hasLuaurc = fs.exists(join(projectDir, LUAURC))
	const hasConfigLuau = fs.exists(join(projectDir, CONFIG_LUAU))

	if hasLuaurc and hasConfigLuau then
		out.error(
			`Both {LUAURC} and {CONFIG_LUAU} exist; Luau rejects a directory with both, so remove one and run setup again`
		)
		return nil
	end

	const existing = if hasLuaurc then LUAURC elseif hasConfigLuau then CONFIG_LUAU else nil
	if existing and preferred and existing ~= preferred then
		out.info(`Using the existing {existing} instead of creating {preferred}`)
	end

	return existing or preferred or LUAURC
end

--[[
	Points the `pkgtool` alias in the project's Luau config at `alias`.

	@return False when the config couldn't be updated.
]]
const function writeAlias(projectDir: string, alias: string, options: SetupOptions, out: output.Output): boolean
	const fileName = chooseConfig(projectDir, options.config, out)
	if not fileName then
		return false
	end

	const filePath = join(projectDir, fileName)
	const source = if fs.exists(filePath) then fs.readFileToString(filePath) else nil
	const read = if fileName == CONFIG_LUAU then readConfigLuauAlias else readLuaurcAlias
	const write = if fileName == CONFIG_LUAU then writeConfigLuauAlias else writeLuaurcAlias

	const lookup, readError = read(source)
	if not lookup then
		out.error(`{fileName} {readError}; {manualHint(fileName, alias)}`)
		return false
	end

	const current = lookup.current
	if current == alias then
		out.info(`{fileName} already points "{ALIAS_NAME}" to {alias}`)
		return true
	elseif current ~= nil and not options.force and not (lookup.literal and isManagedAlias(current)) then
		const shown = if lookup.literal then `"{current}"` else current
		out.warn(`{fileName} already maps "{ALIAS_NAME}" to {shown}, leaving it unchanged (use --force to replace it)`)
		return true
	end

	const updated, writeError = write(source, alias)
	if not updated then
		out.error(`{fileName} {writeError}; {manualHint(fileName, alias)}`)
		return false
	end

	fs.writeStringToFile(filePath, updated)
	if current then
		out.success(`Changed the "{ALIAS_NAME}" alias in {fileName} from {current} to {alias}`)
	elseif source then
		out.success(`Added the "{ALIAS_NAME}" alias to {fileName} ({alias})`)
	else
		out.success(`Created {fileName} with the "{ALIAS_NAME}" alias ({alias})`)
	end
	return true
end

--[[
	Runs the subcommand.

	@return The process exit code: 0 on success, 1 if the Luau config couldn't be updated.
]]
const function run(options: SetupOptions, deps: Deps?): number
	const out = if deps then deps.out else output.console()
	const typesDir = typesDirectory(options.home)

	const count = installTypes(typesDir)
	out.success(`Installed {count} type definition files to {join(typesDir, MODULE_NAME)}`)

	return if writeAlias(options.dir or ".", aliasFor(typesDir), options, out) then 0 else 1
end

return table.freeze({
	ALIAS_NAME = ALIAS_NAME,
	MODULE_NAME = MODULE_NAME,
	LUAURC = LUAURC,
	CONFIG_LUAU = CONFIG_LUAU,
	typesDirectory = typesDirectory,
	aliasFor = aliasFor,
	isManagedAlias = isManagedAlias,
	installTypes = installTypes,
	run = run,
})
