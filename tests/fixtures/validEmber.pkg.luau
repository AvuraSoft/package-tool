--[[
	An Ember section using every Ember field. Must type check without errors.

	Kept apart from `validAll.pkg.luau`: type checking cost grows quickly with the size of the whole manifest.
]]

const defineConfig: typeof(require("@pkgtool/config")) = function(a)
	return a
end :: any

return defineConfig({
	name = "averis/my-lib",
	version = "1.2.0",
	license = "MIT",
	description = "A test package",
	authors = { "averlyst" },
	repository = "https://github.com/averis/my-lib",

	ember = {
		homepage = "https://averis.dev/my-lib",
		visibility = "public",
		target = {
			{
				environment = "roblox",
				main = "src/init.luau",
				includes = { "src", "LICENSE" },
				requires = { alloy = "^0.4.0" },
			},
			{ environment = "lune", language = "alloy", main = "out/init.luau", definitions = { "types" } },
		},
		indices = { wally = "https://github.com/UpliftGames/wally-index" },
		dependencies = {
			Promise = { name = "evaera/promise", version = "^4.0.0", index = "wally" },
			Traits = { workspace = "chief/traits", version = "^" },
			Fmt = { name = "chief/fmt", version = "^1.0.0", optional = true, default_features = false },
		},
		dev_dependencies = {
			Ui = { git = "https://github.com/acme/ui", tag = "v1.2.0" },
			Local = { path = "../local-lib" },
		},
		peer_dependencies = { React = { name = "jsdotlua/react", version = "^17.0.0", features = { "dev" } } },
		features = { default = { "Fmt" }, extras = {} },
		feature_files = { extras = { entry = "src/extras.luau", files = { "src/extras/**" } } },
		overrides = { ["Traits.Promise"] = "Promise" },
		patches = { ["evaera/promise@4.0.0"] = "patches/evaera_promise@4.0.0.patch" },
		mirrors = { wally = true, pesde = { name = "averis/my_lib" } },
		tools = { rojo = "rojo-rbx/rojo@7.7.0" },
		scripts = { build = "rojo build -o out.rbxl", dev = { "rojo serve", "embr run watch" } },
		studio = { universe = 1, place = 2, sync = "rojo" },
		config = { roblox_packages_out = "Packages", definition_files = false },
		highlight = { rules = { { languages = { "luau" }, type = "keyword", words = { "defer" } } } },
		targets = { "roblox", "lune-alloy" },
	},
})
