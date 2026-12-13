--[[
	lute test tests/core/requires.test.luau

	Rewriting requires of dependencies for each manager's install layout (src/core/requires.luau): relative paths
	(checked against packages published on pesde), each manager's layout, the rewrite itself (quotes, comments, type
	requires, aliases left alone, requires inside dependencies), and planning over a project directory. Works in a
	scratch directory under the system temp directory.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")
const test = require("@std/test")

const CoreTypes = require("../../src/core/types")
const requires = require("../../src/core/requires")

const DIR = path.format(path.join(path.format(system.tmpdir()), `pkgtool-requires-test-{process.pid()}`))

const function resolved(manager: CoreTypes.ManagerId, m: { [string]: any }): CoreTypes.Resolved
	return { manager = manager, publish = true, manifest = m, options = { rewriteRequires = true } }
end

const function pesde(environment: string?): CoreTypes.Resolved
	return resolved("pesde", {
		target = { environment = environment or "luau", lib = "src/init.luau" },
		dependencies = { weavm = { name = "avurasoft/weavm", version = "^0.1.0" } },
		dev_dependencies = { testkit = { name = "avurasoft/testkit", version = "^1.0.0" } },
	})
end

const function ember(): CoreTypes.Resolved
	return resolved("ember", {
		target = { environment = "luau", main = "src/init.luau" },
		dependencies = {
			weavm = { name = "avurasoft/weavm", version = "^0.1.0" },
			lucodec = { name = "avurasoft/lucodec", version = "^0.1.0", target = "lute" },
		},
	})
end

const function wally(): CoreTypes.Resolved
	return resolved("wally", { realm = "shared", dependencies = { Weavm = "avurasoft/weavm@0.1.0" } })
end

const function layoutOf(r: CoreTypes.Resolved, tree: string?): requires.Layout
	const l, err = requires.layout(r, tree)
	assert(l, err)
	return l
end

const function writeFile(name: string, contents: string)
	const filePath = path.format(path.join(DIR, name))
	fs.createDirectory(path.format(path.dirname(filePath)), { makeParents = true })
	fs.writeStringToFile(filePath, contents)
end

const function clean()
	if fs.exists(DIR) then
		fs.removeDirectory(DIR, { recursive = true })
	end
end

test.suite("requires.requirePath", function(suite)
	suite:case("counts from the file's folder, or from an init module's parent folder", function(assert)
		-- As published on pesde: atk422/hydrogen and qwreey/quad_types
		assert.eq(requires.requirePath("src/Commands/Args.luau", "roblox_packages/gt"), "../../roblox_packages/gt")
		assert.eq(requires.requirePath("src/init.luau", "luau_packages/quad_error"), "./luau_packages/quad_error")

		assert.eq(requires.requirePath("src/target.luau", "packages/luau/weavm"), "../packages/luau/weavm")
		assert.eq(requires.requirePath("src/parallel/init.luau", "packages/luau/weavm"), "../packages/luau/weavm")
		assert.eq(requires.requirePath("src/parallel/worker.lua", "packages/luau/weavm"), "../../packages/luau/weavm")
		-- Through a shared folder (Wally with `"$path": "lib/src"`)
		assert.eq(requires.requirePath("lib/src/init.luau", "lib/weavm"), "./weavm")
		assert.eq(requires.requirePath("lib/src/a/b.luau", "lib/weavm"), "../../weavm")
		-- Backslashes and `./` segments
		assert.eq(requires.requirePath("./src\\init.luau", "weavm"), "./weavm")
	end)

	suite:case("refuses an init module at the project root", function(assert)
		const result, err = requires.requirePath("init.luau", "weavm")
		assert.eq(result, nil)
		assert.strContains(err :: string, "init module at the project root")
	end)
end)

test.suite("requires.layout", function(suite)
	suite:case("puts pesde links in <environment>_packages, for runtime and peer dependencies", function(assert)
		const l = layoutOf(pesde())
		assert.eq(l.sourceRoot, "src")
		assert.eq(l.links, { weavm = { name = "weavm", path = "luau_packages/weavm" } })
		assert.eq(layoutOf(pesde("roblox")).links.weavm.path, "roblox_packages/weavm")

		const peer = resolved("pesde", {
			target = { environment = "luau", lib = "lib/main.luau" },
			peer_dependencies = { react = { name = "jsdotlua/react", version = "^17.0.0" } },
		})
		assert.eq(
			layoutOf(peer),
			{ sourceRoot = "lib", links = { react = { name = "react", path = "luau_packages/react" } } }
		)
	end)

	suite:case("puts Ember links in packages/<environment>, the dependency's target first", function(assert)
		assert.eq(layoutOf(ember()).links, {
			weavm = { name = "weavm", path = "packages/luau/weavm" },
			lucodec = { name = "lucodec", path = "packages/lute/lucodec" },
		})
	end)

	suite:case("uses Ember's install folder for each environment, and config overrides", function(assert)
		const function links(m: { [string]: any }): { [string]: string }
			const out = {}
			for key, link in layoutOf(resolved("ember", m)).links do
				out[key] = link.path
			end
			return out
		end

		const dependencies = {
			a = { name = "x/a", version = "^1", target = "roblox_server" },
			b = { name = "x/b", version = "^1", target = "portable" },
			c = { name = "x/c", version = "^1" },
		}
		assert.eq(links({ target = { environment = "roblox", main = "src/init.luau" }, dependencies = dependencies }), {
			a = "packages/server/a",
			b = "packages/luau/b",
			c = "packages/roblox/c",
		})
		assert.eq(
			links({
				target = { environment = "roblox", main = "src/init.luau" },
				dependencies = dependencies,
				config = { roblox_packages_out = "./Packages/", server_packages_out = "ServerPackages" },
			}),
			{ a = "ServerPackages/a", b = "packages/luau/b", c = "Packages/c" }
		)
		assert.eq(
			links({
				target = { environment = "luau", language = "luwu", main = "src/init.luau" },
				dependencies = { c = dependencies.c },
			}),
			{ c = "packages/luwu/c" }
		)
	end)

	suite:case("uses the first Ember target of a list, and links peer dependencies", function(assert)
		const r = resolved("ember", {
			target = {
				{ environment = "lute", main = "lib/init.luau" },
				{ environment = "roblox", main = "src/init.luau" },
			},
			peer_dependencies = { react = { name = "jsdotlua/react", version = "^17" } },
			dev_dependencies = { testkit = { name = "avurasoft/testkit", version = "^1" } },
		})
		assert.eq(
			layoutOf(r),
			{ sourceRoot = "lib", links = { react = { name = "react", path = "packages/lute/react" } } }
		)

		const l, err = requires.layout(resolved("ember", { target = { { environment = "lute" } } }))
		assert.eq(l, nil)
		assert.strContains(err :: string, "needs ember.target[1].main")
	end)

	suite:case("puts Wally links beside the project tree's folder, keyed case-insensitively", function(assert)
		assert.eq(
			layoutOf(wally(), "src"),
			{ sourceRoot = "src", links = { weavm = { name = "Weavm", path = "Weavm" } } }
		)
		assert.eq(layoutOf(wally(), "./lib/src/").links.weavm.path, "lib/Weavm")
	end)

	suite:case("explains what's missing or unsupported", function(assert)
		const function problem(r: CoreTypes.Resolved, tree: string?): string
			const l, err = requires.layout(r, tree)
			assert.eq(l, nil)
			return err :: string
		end

		assert.strContains(problem(resolved("forest", { platform = "roblox" })), "isn't supported for Forest")
		assert.strContains(problem(resolved("pesde", { target = { environment = "luau" } })), "needs pesde.target.lib")
		assert.strContains(problem(resolved("ember", { target = { environment = "luau" } })), "needs ember.target.main")
		assert.strContains(problem(wally(), nil), "default.project.json")
		assert.strContains(problem(wally(), "src/init.luau"), "to be a folder")
		assert.strContains(
			problem(resolved("ember", { target = { environment = "luau", main = "init.luau" } })),
			"at the project root"
		)
	end)
end)

test.suite("requires.rewrite", function(suite)
	suite:case("rewrites dependency requires, keeping quotes, comments and formatting", function(assert)
		const source = table.concat({
			"--!strict",
			'const weavm = require("@weavm") -- pools',
			"const again = require('@weavm')",
			"const raw = require(`@WEAVM`)",
			'type Weavm = typeof(require("@weavm"))',
			"",
		}, "\n")

		const result = requires.rewrite(source, "src/parallel/worker.luau", layoutOf(pesde()))
		assert.eq(result.errors, {})
		assert.eq(
			result.source,
			table.concat({
				"--!strict",
				'const weavm = require("../../luau_packages/weavm") -- pools',
				"const again = require('../../luau_packages/weavm')",
				"const raw = require(`../../luau_packages/weavm`)",
				'type Weavm = typeof(require("../../luau_packages/weavm"))',
				"",
			}, "\n")
		)
		assert.eq(#result.changes, 4)
		assert.eq(result.changes[1], {
			file = "src/parallel/worker.luau",
			line = 2,
			from = "@weavm",
			to = "../../luau_packages/weavm",
		})
		assert.eq(result.changes[3].from, "@WEAVM")
	end)

	suite:case("matches each manager's layout from the entry module", function(assert)
		const source = 'return require("@weavm")'
		assert.eq(
			requires.rewrite(source, "src/init.luau", layoutOf(wally(), "src")).source,
			'return require("./Weavm")'
		)
		assert.eq(
			requires.rewrite(source, "src/init.luau", layoutOf(ember())).source,
			'return require("./packages/luau/weavm")'
		)
		assert.eq(
			requires.rewrite(source, "src/init.luau", layoutOf(pesde("roblox"))).source,
			'return require("./roblox_packages/weavm")'
		)
	end)

	suite:case("leaves other requires alone, reporting aliases that aren't dependencies", function(assert)
		const source = table.concat({
			'const a = require("@self/a")',
			'const b = require("@game/ReplicatedStorage/b")',
			'const vm = require("@lute/vm")',
			'const kit = require("@testkit")',
			'const c = require("./c")',
			"const d = require(path)",
		}, "\n")

		const result = requires.rewrite(source, "src/init.luau", layoutOf(pesde()))
		assert.eq(result.source, source)
		assert.eq(result.changes, {})
		assert.eq(result.errors, {})
		assert.eq(result.kept, { "@lute", "@testkit" })
	end)

	suite:case("refuses requires inside a dependency, and leaves the source unchanged on errors", function(assert)
		const source = 'const weavm = require("@weavm")\nconst lute = require("@weavm/lute")\n'
		const result = requires.rewrite(source, "src/init.luau", layoutOf(pesde()))
		assert.eq(result.source, source)
		assert.eq(result.changes, {})
		assert.eq(#result.errors, 1)
		assert.strContains(
			result.errors[1],
			'src/init.luau:2: require("@weavm/lute") reaches inside dependency "weavm"'
		)
	end)

	suite:case("reports files that can't be parsed", function(assert)
		const result = requires.rewrite("local = 1", "src/broken.luau", layoutOf(pesde()))
		assert.eq(#result.errors, 1)
		assert.strContains(result.errors[1], "src/broken.luau could not be parsed")
	end)
end)

test.suite("requires.plan", function(suite)
	suite:beforeEach(function()
		clean()
		writeFile("src/init.luau", 'return { parallel = require("@self/parallel"), weavm = require("@weavm") }\n')
		writeFile("src/parallel/init.luau", 'return require("@weavm")\n')
		writeFile("src/parallel/worker.luau", 'const vm = require("@lute/vm")\nreturn require("@weavm")\n')
		writeFile("src/notes.md", 'require("@weavm")\n')
		writeFile("src/plain.luau", "return 1\n")
		writeFile("tests/init.test.luau", 'return require("@weavm")\n')
	end)

	suite:afterAll(clean)

	suite:case("rewrites the source folder's Luau files, and only those that change", function(assert)
		const plan = requires.plan(DIR, pesde())
		assert.eq(plan.errors, {})
		assert.eq(plan.kept, { "@lute" })
		assert.eq(plan.files, {
			{
				name = "src/init.luau",
				contents = 'return { parallel = require("@self/parallel"), weavm = require("./luau_packages/weavm") }\n',
			},
			{ name = "src/parallel/init.luau", contents = 'return require("../luau_packages/weavm")\n' },
			{
				name = "src/parallel/worker.luau",
				contents = 'const vm = require("@lute/vm")\nreturn require("../../luau_packages/weavm")\n',
			},
		})
		assert.eq(#plan.changes, 3)
	end)

	suite:case("reads Wally's package folder from default.project.json", function(assert)
		assert.strContains(requires.plan(DIR, wally()).errors[1], "needs a default.project.json")

		writeFile("default.project.json", '{ "name": "my-lib", "tree": {} }')
		assert.strContains(requires.plan(DIR, wally()).errors[1], 'needs a tree with a "$path"')

		writeFile("default.project.json", '{ "name": "my-lib", "tree": { "$path": "src" } }')
		const plan =
			requires.plan(DIR, resolved("wally", { realm = "shared", dependencies = { weavm = "a/weavm@1.0.0" } }))
		assert.eq(plan.errors, {})
		assert.eq(
			plan.files[1].contents,
			'return { parallel = require("@self/parallel"), weavm = require("./weavm") }\n'
		)
		assert.eq(plan.files[3].contents, 'const vm = require("@lute/vm")\nreturn require("../../weavm")\n')
	end)

	suite:case("reports errors with their file and line", function(assert)
		writeFile("src/bad.luau", 'return require("@weavm/sub")\n')
		const plan = requires.plan(DIR, pesde())
		assert.eq(#plan.errors, 1)
		assert.strContains(plan.errors[1], "src/bad.luau:1:")
	end)

	suite:case("doesn't warn about aliases for targets that don't run on Roblox", function(assert)
		writeFile("src/.config.luau", 'return { luau = { aliases = { shared = "../shared" } } }\n')
		const plan = requires.plan(DIR, pesde())
		assert.eq(plan.errors, {})
		assert.eq(plan.warnings, {})
	end)

	suite:case("warns on Roblox about kept aliases no shipped config defines", function(assert)
		const plan = requires.plan(DIR, pesde("roblox"))
		assert.eq(plan.errors, {})
		assert.eq(#plan.warnings, 1)
		assert.strContains(plan.warnings[1], "src/parallel/worker.luau: requires of @lute are left as they are")
	end)

	suite:case("checks shipped configs on Roblox, and never rewrites them", function(assert)
		writeFile(
			"src/.config.luau",
			table.concat({
				"return { luau = { aliases = {",
				'\tutil = "./util",',
				'\tweavm = "../roblox_packages/weavm",',
				'\tPackages = "../Packages",',
				'\thome = "~/libs",',
				'\tdynamic = os.getenv("X"),',
				"} } }",
				"",
			}, "\n")
		)
		writeFile("src/parallel/.config.lua", 'return { luau = { aliases = { lute = "./lute" } } }\n')
		writeFile("src/util.luau", 'return require("@util/x") and require("@Packages/y")\n')

		const plan = requires.plan(DIR, pesde("roblox"))
		assert.eq(plan.errors, {})
		for _, file in plan.files do
			assert.eq(string.find(file.name, ".config", 1, true), nil)
		end

		-- @util resolves inside the package, and @lute is defined beside worker.luau
		const text = table.concat(plan.warnings, "\n")
		assert.strContains(text, 'src/.config.luau: alias "Packages" points to "../Packages", outside')
		assert.strContains(text, 'src/.config.luau: alias "home" points to "~/libs"')
		assert.strContains(text, 'src/.config.luau: alias "dynamic" isn\'t a string literal')
		assert.strContains(text, "src/util.luau: requires of @Packages are left as they are")
		assert.eq(#plan.warnings, 4)
	end)

	suite:case("accepts Wally config aliases that reach a dependency's link", function(assert)
		writeFile("default.project.json", '{ "name": "my-lib", "tree": { "$path": "src" } }')
		writeFile("src/.config.luau", 'return { luau = { aliases = { lute = "../Weavm" } } }\n')
		const plan = requires.plan(DIR, wally())
		assert.eq(plan.errors, {})
		assert.eq(plan.warnings, {})
	end)

	suite:case("fails when the source folder doesn't exist", function(assert)
		const r = resolved("pesde", { target = { environment = "luau", lib = "lib/init.luau" } })
		assert.strContains(requires.plan(DIR, r).errors[1], "the source folder lib doesn't exist")
	end)
end)
