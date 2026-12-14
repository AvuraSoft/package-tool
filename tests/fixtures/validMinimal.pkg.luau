--[[
	A minimal manifest with only base fields, shaped like the one `pkgtool init` writes. Must type check without errors.
]]

const defineConfig: typeof(require("@pkgtool/config")) = function(a)
	return a
end :: any

return defineConfig({
	name = "meow/meow",
	version = "1.0.0",
	license = "MIT",
	publish = true,
	description = "foo",
	authors = {},
})
