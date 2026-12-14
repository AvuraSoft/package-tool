--[[
	Required fields of a defined section, and the `any` opt-out. Every `-- expect:` line must appear in the type checker
	output.
]]

const defineConfig: typeof(require("@pkgtool/config")) = function(a)
	return a
end :: any

return defineConfig({
	name = "averis/my-lib",
	version = "1.0.0",

	-- expect: Property "forest.platform" expected to be '"roblox" | "uefn"', got 'nil' instead
	forest = {},

	-- expect: Property "ember.target" expected to be
	ember = { private = true },

	-- `any` silences the exclusivity and pattern checks, so this section has no errors
	pesde = { name = "averis/my_lib" :: any, target = { environment = "luau" } },
})
