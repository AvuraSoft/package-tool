--[[
	Provides the `defineConfig` type for `.pkg.luau` configuration files.
]]

-- Imports --
const manifestTypes = require("@self/manifestTypes")

type defineConfig = <DefinedManifest>(DefinedManifest & manifestTypes.Manifest<DefinedManifest>) -> DefinedManifest

return (nil :: any) :: defineConfig
