const defineConfig: typeof(require("@pkgtool/config")) = function (a) return a end

const config = defineConfig({
	name = "meow/meow",
	version = "1.0.0",
	license = "MIT",
	publish = true,
	description = "foo",
	authors = {},
})

return config