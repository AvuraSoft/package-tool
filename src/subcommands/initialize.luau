--[[
	`pkgtool init`: sets a project up for pkgtool.

	1. Writes `default.pkg.luau` from a template, unless it exists (`--force` overwrites it). The package name comes
	   from the directory name and the license from a `LICENSE` file, when recognised.
	2. Runs `pkgtool setup` (`src/subcommands/setup.luau`): installs the `defineConfig` type definitions to
	   `~/.pkgtool/typedefs/<version>/config/` and points the `pkgtool` alias in `.luaurc` or `.config.luau` at
	   `~/.pkgtool/typedefs/<version>`, so editors resolve `@pkgtool/config` and type check the manifest.
]]

const fs = require("@std/fs")
const path = require("@std/path")

const output = require("../output")
const setup = require("./setup")

-- Types --
export type InitOptions = {
	--- Project directory, defaults to the current directory
	dir: string?,
	--- Overwrite an existing manifest and `pkgtool` alias
	force: boolean?,
	--- Luau config to create when the project has none, see `setup.SetupOptions.config`
	config: setup.ConfigFile?,
	--- Where to install the type definitions, see `setup.SetupOptions.home`
	home: string?,
}

export type Deps = {
	out: output.Output,
}

-- Constants --
const MANIFEST_FILE = "default.pkg.luau"

--- First-line markers of common license texts, mapped to SPDX identifiers
const LICENSE_MARKERS: { { string } } = {
	{ "MIT License", "MIT" },
	{ "Apache License", "Apache-2.0" },
	{ "Mozilla Public License Version 2.0", "MPL-2.0" },
	{ "BSD 3-Clause License", "BSD-3-Clause" },
	{ "BSD 2-Clause License", "BSD-2-Clause" },
	{ "ISC License", "ISC" },
	{ "This is free and unencumbered software released into the public domain", "Unlicense" },
}

const TEMPLATE = [=[
-- `:: any` keeps the new type solver from rejecting the function itself; the annotation still checks the manifest
const defineConfig: typeof(require("@pkgtool/config")) = function(config)
	return config
end :: any

return defineConfig({
	name = "%s",
	version = "0.1.0",%s
	description = "",
	authors = {},
	publish = true,

	-- Add a section for each package manager to publish to, for example:
	--[[
	wally = {
		realm = "shared",
	},
	pesde = {
		target = { environment = "luau", lib = "src/init.luau" },
		includes = { "src", "LICENSE" },
	},
	ember = {
		target = { environment = "luau", main = "src/init.luau" },
	},
	forest = {
		platform = "roblox",
		root = "src/init.luau",
		visibility = "public",
	},
	]]
})
]=]

-- Functions --

const function join(...: string): string
	return path.format(path.join(...))
end

--[[
	Derives a valid package name (lowercase letters, digits and single hyphens) from a directory name.
]]
const function packageName(dirName: string): string
	local name = string.lower(dirName)
	name = string.gsub(name, "[^%l%d]+", "-")
	name = string.gsub(name, "^%-+", "")
	name = string.gsub(name, "%-+$", "")

	return if name == "" then "my-package" else name
end

const function detectLicense(dir: string): string?
	for _, fileName in { "LICENSE", "LICENSE.md", "LICENSE.txt" } do
		const filePath = join(dir, fileName)
		if not fs.exists(filePath) then
			continue
		end

		const text = fs.readFileToString(filePath)
		for _, marker in LICENSE_MARKERS do
			if string.find(text, marker[1], 1, true) then
				return marker[2]
			end
		end
	end

	return nil
end

const function writeManifest(dir: string, options: InitOptions, out: output.Output)
	const manifestPath = join(dir, MANIFEST_FILE)
	if fs.exists(manifestPath) and not options.force then
		out.info(`{MANIFEST_FILE} already exists, leaving it unchanged (use --force to overwrite)`)
		return
	end

	const absolute = path.format(path.resolve(dir))
	const name = `your-scope/{packageName(path.basename(absolute) or "")}`
	const license = detectLicense(dir)
	const licenseLine = if license then `\n\tlicense = "{license}",` else ""

	fs.writeStringToFile(manifestPath, string.format(TEMPLATE, name, licenseLine))
	out.success(`Wrote {MANIFEST_FILE}; set the scope in its name ("{name}")`)
end

--[[
	Runs the subcommand.

	@return The process exit code: 0 on success, 1 if the Luau config couldn't be updated.
]]
const function run(options: InitOptions, deps: Deps?): number
	const out = if deps then deps.out else output.console()
	const dir = options.dir or "."

	writeManifest(dir, options, out)
	return setup.run({ dir = dir, force = options.force, config = options.config, home = options.home }, { out = out })
end

return table.freeze({
	MANIFEST_FILE = MANIFEST_FILE,
	packageName = packageName,
	run = run,
})
