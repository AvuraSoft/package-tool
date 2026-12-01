--[[
	Loads a `.pkg.luau` manifest by running it.

	The manifest's `require("@pkgtool/config")` only appears inside `typeof(...)`, which is type-only and never runs, so
	manifests load without the type definitions being present.

	Example:
	```luau
	const manifest, err = loader.load("default.pkg.luau")
	if not manifest then
		print(err)
	end
	```
]]

const fs = require("@std/fs")
const luau = require("@std/luau")

const Types = require("./types")

-- Constants --
const MANIFEST_SUFFIX = ".pkg.luau"

-- Functions --

--[[
	Loads and runs the manifest at `filePath`.

	@return The table the manifest returned, or nil and an error message.
]]
const function load(filePath: string): (Types.RawManifest?, string?)
	if string.sub(filePath, -#MANIFEST_SUFFIX) ~= MANIFEST_SUFFIX then
		return nil, `Manifest files must have the {MANIFEST_SUFFIX} suffix: {filePath}`
	end

	if not fs.exists(filePath) then
		return nil, `Manifest not found: {filePath}`
	end

	const ok, result = pcall(luau.loadModule, filePath, nil)
	if not ok then
		return nil, `Failed to load manifest {filePath}:\n{result}`
	end

	if type(result) ~= "table" then
		return nil, `Manifest {filePath} must return a table (the result of defineConfig), got {typeof(result)}`
	end

	return result, nil
end

return table.freeze({
	MANIFEST_SUFFIX = MANIFEST_SUFFIX,
	load = load,
})
