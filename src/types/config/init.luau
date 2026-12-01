--[[
	Provides the `defineConfig` type for `.pkg.luau` configuration files.
]]

-- Imports --
const manifestTypes = require("@self/manifestTypes")

--[[
	Makes every table property in `ty` read-write, recursing through unions and intersections. The manifest types use
	read-only properties (see `manifestTypes/init.luau`), which `defineConfig` undoes in its return type.
]]
type function readwrite(ty: type): type
	const cache: { [type]: type? } = {}
	const function processType(node: type): type
		local result = cache[node]
		if result then
			return result
		end

		const nodeTag = node.tag
		if nodeTag == "table" then
			for keyType, rwType in node:properties() do
				node:setproperty(keyType, processType((rwType.read or rwType.write) :: type))
			end

			result = node
		elseif nodeTag == "union" or nodeTag == "intersection" then
			const components = node:components()
			for i, component in components do
				components[i] = processType(component)
			end

			result = if nodeTag == "union"
				then types.unionof(table.unpack(components))
				else types.intersectionof(table.unpack(components))
		else
			result = node
		end

		cache[node] = result

		return result :: type
	end

	return processType(ty)
end

type defineConfig = <DefinedManifest>(
	DefinedManifest & manifestTypes.Manifest<DefinedManifest>
) -> readwrite<manifestTypes.Manifest<DefinedManifest>>

return (nil :: any) :: defineConfig
