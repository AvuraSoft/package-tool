--[[
	Invalid manager sections. Every `-- expect:` line must appear in the type checker output.
]]

const defineConfig: typeof(require("@pkgtool/config")) = function(a)
	return a
end :: any

return defineConfig({
	name = "averis/my-lib",
	version = "1.0.0",
	description = "dup",
	-- expect: Property "devManager" expected to be '("ember" | "forest" | "pesde" | "wally")?', got '"npm"' instead
	devManager = "npm",

	wally = {
		-- expect: Property "wally.realm" expected to be '("dev" | "server" | "shared")?', got '"client"' instead
		realm = "client",
		-- expect: Property "wally.place.shared-packages" is not a known property of "wally.place"
		place = { ["shared-packages"] = "game.ReplicatedStorage.Packages" },
		-- expect: Property "wally.dependencies.Promise" expected to be 'string', got 'number' instead
		dependencies = { Promise = 4 },
		-- expect: Property "wally.include" requires property "wally.exclude" to be set.
		include = { "src" },
	},

	pesde = {
		-- expect: Property "pesde.name" expected to match pattern "snake_scope/snake_name", got "averis/my-lib" instead.
		-- expect: Property "pesde.name" is mutually exclusive with property "name".
		name = "averis/my-lib",
		-- expect: Property "pesde.target.environment" expected to be '"luau" | "lune" | "roblox" | "roblox_server"', got '"lute"' instead
		-- expect: Property "pesde.target.entry" is not a known property of "pesde.target"
		target = { environment = "lute", entry = "src/init.luau" },
		-- expect: Property "pesde.authors" entry expected to match pattern "name <email> (website)", got "<jane@example.com>" instead.
		authors = { "Jane Doe <jane@example.com>", "<jane@example.com>" },
		-- expect: Property "pesde.dependencies.foo" expected to be
		dependencies = { foo = { name = "acme/foo" } },
	},

	ember = {
		-- expect: Property "ember.description" is mutually exclusive with property "description".
		description = "dup",
		-- expect: Property "ember.target.language" expected to be '("alloy" | "loom" | "luau" | "luwu")?', got
		target = { environment = "lute", language = "typescript" },
		-- expect: Property "ember.dev_dependencies.Ui.tag" expected to be 'string?', got 'number' instead
		dev_dependencies = { Ui = { git = "https://github.com/acme/ui", tag = 1 } },
		-- expect: Property "ember.visibility" expected to be '("private" | "public" | "unlisted")?', got '"hidden"' instead
		visibility = "hidden",
		-- expect: Property "ember.authors" entry expected to match pattern "GitHub username", got "Jane Doe" instead.
		authors = { "averlyst", "Jane Doe" },
	},

	forest = {
		-- expect: Property "forest.platform" expected to be '"roblox" | "uefn"', got '"studio"' instead
		platform = "studio",
		-- expect: Property "forest.visibility" expected to be '("private" | "public")?', got '"secret"' instead
		visibility = "secret",
		-- expect: Property "forest.mounts.DevPackages.packages" is not a known property of "forest.mounts.DevPackages"
		mounts = { DevPackages = { packages = {} } },
		-- expect: Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH
		-- expect: Property "forest.version" is mutually exclusive with property "version".
		version = "1.0",
	},
})
