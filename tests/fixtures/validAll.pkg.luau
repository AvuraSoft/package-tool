--[[
	Every manager section with valid values. Must type check without errors.
]]

const defineConfig: typeof(require("@pkgtool/config")) = function(a)
	return a
end :: any

return defineConfig({
	name = "averis/my-lib",
	version = "1.2.0-rc.1",
	license = "MIT",
	publish = true,
	devManager = "pesde",
	description = "A test package",
	authors = { "Averlyst" },
	repository = "https://github.com/averis/my-lib",

	wally = {
		realm = "shared",
		registry = "https://github.com/UpliftGames/wally-index",
		include = { "src", "src/*", "LICENSE" },
		exclude = { "*" },
		private = false,
		place = { shared_packages = "game.ReplicatedStorage.Packages" },
		dependencies = { Promise = "evaera/promise@4.0.0" },
		dev_dependencies = { TestEZ = "roblox/testez@0.4.1" },
	},

	pesde = {
		target = { environment = "roblox", lib = "src/init.luau", build_files = { "src" } },
		includes = { "src/**/*.luau", "LICENSE", "README.md" },
		workspace_members = { "packages/*" },
		wally_indices = { default = "https://github.com/UpliftGames/wally-index" },
		dependencies = {
			promise = { wally = "evaera/promise", version = "^4.0.0" },
			signal = { name = "acme/signal", version = "^1.0.0", target = "roblox" },
			git = { repo = "acme/packages", rev = "aeff6", path = "foo" },
		},
		overrides = {
			["signal>promise"] = "promise",
			["git>signal,git>util"] = { name = "acme/util", version = "^2.0.0" },
		},
		patches = {
			["acme/signal"] = { ["1.0.0 roblox"] = "patches/acme+signal-1.0.0+roblox.patch" },
		},
		index = "default",
	},

	ember = {
		homepage = "https://averis.dev/my-lib",
		target = { environment = "roblox", main = "src/init.luau", includes = { "src", "LICENSE" } },
		indices = { wally = "https://github.com/UpliftGames/wally-index" },
		dependencies = {
			Promise = { name = "evaera/promise", version = "^4.0.0", index = "wally" },
			Traits = { workspace = "chief/traits", version = "^" },
		},
		dev_dependencies = { Ui = { git = "https://github.com/acme/ui", tag = "v1.2.0" } },
		targets = { "roblox" },
	},

	forest = {
		platform = "roblox",
		root = "src/init.luau",
		visibility = "public",
		dependencies = {
			["forest/signal"] = "^2.0.1",
			["user1/promise"] = { version = "^3.1.0", alias = "promise3" },
		},
		mounts = { DevPackages = { dependencies = { ["forest/testez"] = "^0.4.1" } }, ServerPackages = {} },
		overrides = { ["forest/signal"] = "^2.1.0" },
		excludes = { ["user1/promise"] = "=3.2.0" },
	},
})
