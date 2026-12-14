--[[
	lute test tests/core/validate.test.luau

	Runtime manifest validation (src/core/validate.luau, src/core/schema.luau, src/core/schemas.luau). Run from the
	repository root.
]]

const test = require("@std/test")

const loader = require("../../src/core/loader")
const validate = require("../../src/core/validate")

-- A minimal valid manifest, merged with `extra`
const function manifest(extra: { [string]: any }?): { [string]: any }
	const m: { [string]: any } = { name = "averis/my-lib", version = "1.0.0", license = "MIT" }
	for key, value in extra or {} do
		m[key] = value
	end

	return m
end

const function errorsOf(m: unknown): string
	return table.concat(validate.validate(m).errors, "\n")
end

const function warningsOf(m: unknown): string
	return table.concat(validate.validate(m).warnings, "\n")
end

test.suite("validate", function(suite)
	suite:case("accepts the fixtures that type check", function(assert)
		const files = {
			"tests/fixtures/validMinimal.pkg.luau",
			"tests/fixtures/validAll.pkg.luau",
			"tests/fixtures/validEmber.pkg.luau",
		}

		for _, file in files do
			const report = validate.validate(loader.load(file))
			assert.eq(report.errors, {}, file)
		end
	end)

	suite:case("rejects non-table manifests", function(assert)
		assert.strContains(errorsOf(5), "must return a table")
	end)

	suite:case("checks base fields", function(assert)
		const errors = errorsOf({ name = "Bad Name", version = "1.0", publish = "yes", authors = { 1 } })
		assert.strContains(errors, 'Property "name" expected to match pattern kebab-scope/kebab-name, got "Bad Name"')
		assert.strContains(errors, 'Property "version" is not a valid SemVer 2.0.0 version ("1.0")')
		assert.strContains(errors, 'Property "publish" expected to be boolean, got "yes"')
		assert.strContains(errors, 'Property "authors[1]" expected to be string, got 1')
	end)

	suite:case("checks devManager", function(assert)
		assert.strContains(errorsOf(manifest({ devManager = "npm" })), 'Property "devManager"')
		assert.eq(string.find(errorsOf(manifest({ devManager = "npm" })), "no npm section", 1, true), nil)
		assert.strContains(
			errorsOf(manifest({ devManager = "wally" })),
			'Property "devManager" is "wally", but the manifest has no wally section'
		)
		assert.eq(errorsOf(manifest({ devManager = "wally", wally = {} })), "")
	end)

	suite:case("requires name and version", function(assert)
		const errors = errorsOf({})
		assert.strContains(errors, 'Property "name" is required')
		assert.strContains(errors, 'Property "version" is required')
	end)

	suite:case("reports unknown properties", function(assert)
		const errors = errorsOf(manifest({
			licence = "MIT",
			pesde = { target = { environment = "luau", entry = "x" } },
		}))
		assert.strContains(errors, 'Property "licence" is not a known property of the manifest')
		assert.strContains(errors, 'Property "pesde.target.entry" is not a known property of "pesde.target"')
	end)

	suite:case("requires section fields once the section exists", function(assert)
		const errors = errorsOf(manifest({ forest = {}, pesde = {}, ember = { target = {} } }))
		assert.strContains(errors, 'Property "forest.platform" is required')
		assert.strContains(errors, 'Property "pesde.target" is required')
		assert.strContains(errors, 'Property "ember.target.environment" is required')
	end)

	suite:case("checks enums and patterns in sections", function(assert)
		const errors = errorsOf(manifest({
			wally = { realm = "client" },
			pesde = { name = "averis/my-lib", target = { environment = "lute" } },
			forest = { platform = "studio", packagesDir = "1pkgs" },
		}))
		assert.strContains(errors, 'Property "wally.realm" expected to be "server" | "shared" | "dev", got "client"')
		assert.strContains(errors, 'Property "pesde.name" expected to match pattern snake_scope/snake_name')
		assert.strContains(errors, 'Property "pesde.target.environment" expected to be')
		assert.strContains(errors, 'Property "forest.platform" expected to be "roblox" | "uefn", got "studio"')
		assert.strContains(errors, 'Property "forest.packagesDir" expected to match pattern')
	end)

	suite:case("checks dependency specifiers, including targets", function(assert)
		const errors = errorsOf(manifest({
			pesde = {
				target = { environment = "luau" },
				dependencies = {
					foo = { name = "acme/foo" },
					bar = { name = "acme/bar", version = "^1", target = "web" },
				},
			},
			forest = { platform = "roblox", dependencies = { signal = "^1" } },
		}))
		assert.strContains(errors, 'Property "pesde.dependencies.foo" expected to be pesde dependency specifier')
		assert.strContains(errors, 'closest match: Property "pesde.dependencies.foo.version" is required')
		assert.strContains(errors, 'closest match: Property "pesde.dependencies.bar.target" expected to be')
		assert.strContains(
			errors,
			'Property "forest.dependencies" key expected to match pattern scope/name, got "signal"'
		)
	end)

	suite:case("checks pesde overrides, patches and Wally include", function(assert)
		const errors = errorsOf(manifest({
			pesde = {
				target = { environment = "luau" },
				overrides = { ["a>b"] = "b", ["c>d"] = { name = "acme/d" }, ["e>f"] = 1 },
				patches = { ["acme/foo"] = { ["1.0.0 luau"] = true } },
			},
			wally = { include = "src" },
		}))
		assert.strNotContains(errors, '"pesde.overrides.a>b"')
		assert.strContains(errors, 'Property "pesde.overrides.c>d" expected to be pesde override')
		assert.strContains(errors, 'Property "pesde.overrides.e>f" expected to be pesde override')
		assert.strContains(errors, 'Property "pesde.patches.acme/foo.1.0.0 luau" expected to be string, got true')
		assert.strContains(errors, 'Property "wally.include" expected to be { string }, got "src"')
	end)

	suite:case("limits the Ember description length", function(assert)
		const errors = errorsOf(manifest({
			ember = { target = { environment = "luau" }, description = string.rep("a", 201) },
		}))
		assert.strContains(errors, 'Property "ember.description" must be at most 200 characters, got 201')
	end)

	suite:case("accepts every Ember dependency form", function(assert)
		const errors = errorsOf(manifest({
			ember = {
				target = { environment = "portable" },
				dependencies = {
					registry = { name = "a/b", version = "^1", key = string.rep("0f", 16), optional = true },
					channel = { name = "a/c", channel = "beta" },
					member = { workspace = "a/d" },
					inherited = { workspace = true, features = { "fast" }, default_features = false },
					path = { path = "../e", version = "^1" },
					git = { git = "git@github.com:a/f.git", branch = "main", version = "^1" },
				},
			},
		}))
		assert.eq(errors, "")
	end)

	suite:case("checks Ember fields", function(assert)
		const errors = errorsOf(manifest({
			ember = {
				target = { { environment = "lute" }, { environment = "web" } },
				homepage = "averis.dev",
				logo = "logo.svg",
				visibility = "hidden",
				dependencies = {
					bad = { name = "a/b", version = "^1", key = "ABC" },
					git = { git = "http://example.com/repo", tag = "v1" },
					member = { workspace = false },
				},
				features = { ["-bad"] = {} },
				feature_files = { default = { entry = "x", files = {} } },
				overrides = { Promise = "Promise" },
				patches = { ["a/b"] = "p.patch" },
				tools = { embr = "rojo-rbx/rojo@7.7.0", rojo = "rojo-rbx/rojo" },
				scripts = { build = {} },
				studio = { universe = 1.5, place = 0, file = "game.rbxm" },
				config = { requires = "path" },
				highlight = { rules = {} },
			},
		}))
		assert.strContains(errors, 'closest match: Property "ember.target[2].environment" expected to be')
		assert.strContains(errors, 'Property "ember.homepage" expected to be an http:// or https:// URL')
		assert.strContains(errors, 'Property "ember.logo" expected to be a .png')
		assert.strContains(errors, 'Property "ember.visibility" expected to be "public" | "unlisted" | "private"')
		assert.strContains(errors, 'closest match: Property "ember.dependencies.bad.key" expected to be 32 lowercase')
		assert.strContains(errors, 'closest match: Property "ember.dependencies.git.git" expected to be an https://')
		assert.strContains(errors, 'Property "ember.dependencies.member" expected to be Ember dependency specifier')
		assert.strContains(errors, 'Property "ember.features" key "-bad" expected to be a feature name')
		assert.strContains(errors, 'Property "ember.feature_files" key "default" cannot be "default"')
		assert.strContains(errors, 'Property "ember.overrides" key "Promise" expected to be a dependency path')
		assert.strContains(errors, 'Property "ember.patches" key "a/b" expected to be scope/name@version')
		assert.strContains(errors, 'Property "ember.tools" key "embr" is reserved by Ember')
		assert.strContains(errors, 'Property "ember.tools.rojo" expected to be owner/repo@version')
		assert.strContains(errors, 'Property "ember.scripts.build" expected to be string | { string }')
		assert.strContains(errors, 'Property "ember.studio.universe" expected to be an integer, got 1.5')
		assert.strContains(errors, 'Property "ember.studio.place" must be at least 1, got 0')
		assert.strContains(errors, 'Property "ember.studio.file" expected to be a .rbxl or .rbxlx file')
		assert.strContains(errors, 'Property "ember.config.requires" expected to be "string" | "instance"')
		assert.strContains(errors, 'Property "ember.highlight.rules" must have at least 1 item(s), got 0')
	end)

	suite:case("checks Ember rules spanning several fields", function(assert)
		const errors = errorsOf(manifest({
			ember = {
				target = { { environment = "roblox" }, { environment = "roblox", language = "luau" } },
				dependencies = { ui = { git = "https://github.com/a/ui", tag = "v1", branch = "main" } },
				feature_files = { extras = { entry = "x", files = { "y" } } },
				studio = { universe = 1, file = "game.rbxl" },
				highlight = { rules = { { languages = { "luau" }, type = "keyword" } } },
			},
		}))
		assert.strContains(errors, 'Property "ember.target[2]" repeats the target "roblox"')
		assert.strContains(errors, 'Property "ember.dependencies.ui" may set only one of rev, tag and branch')
		assert.strContains(
			errors,
			'Property "ember.feature_files.extras" needs a matching "ember.features.extras" entry'
		)
		assert.strContains(errors, 'Property "ember.studio" must set universe and place together')
		assert.strContains(errors, 'Property "ember.studio" sets file, which excludes universe and place')
		assert.strContains(errors, 'Property "ember.highlight.rules[1]" must set exactly one of words and match')
		assert.eq(
			errorsOf(manifest({
				ember = { target = { { environment = "roblox" }, { environment = "roblox", language = "alloy" } } },
			})),
			""
		)
	end)

	suite:case("warns about dependencies that block publishing", function(assert)
		const m = manifest({
			pesde = { target = { environment = "luau" }, dev_dependencies = { tools = { path = "../tools" } } },
			ember = {
				target = { environment = "luau" },
				dependencies = { lib = { path = "../lib" }, beta = { name = "a/b", channel = "beta" } },
				dev_dependencies = { tools = { path = "../tools" } },
			},
		})
		const warnings = warningsOf(m)
		assert.strContains(warnings, 'Property "pesde.dev_dependencies.tools" is a path dependency; pesde refuses')
		assert.strContains(warnings, 'Property "ember.dependencies.lib" is a path or Git dependency without a version')
		assert.strContains(warnings, 'Property "ember.dependencies.beta" follows a channel')
		assert.strNotContains(warnings, "ember.dev_dependencies.tools")

		m.publish = false
		assert.strNotContains(warningsOf(m), "refuses")
	end)

	suite:case("checks Wally place and Forest mounts", function(assert)
		const errors = errorsOf(manifest({
			wally = { realm = "dev", place = { shared_packages = 1 } },
			forest = {
				platform = "uefn",
				mounts = { ["../Out"] = {}, ["Dev/1st"] = {}, Dev = { dependencies = { bad = "^1" } } },
				overrides = { bad = "^1" },
			},
		}))
		assert.strNotContains(errors, '"wally.realm"')
		assert.strContains(errors, 'Property "wally.place.shared_packages" expected to be string, got 1')
		assert.strContains(errors, 'Property "forest.mounts" key "../Out" expected to be a relative folder path')
		assert.strContains(
			errors,
			'Property "forest.mounts" key "Dev/1st" expected its last folder to start with a letter'
		)
		assert.strContains(errors, 'Property "forest.mounts.Dev.dependencies" key expected to match pattern scope/name')
		assert.strContains(errors, 'Property "forest.overrides" key expected to match pattern scope/name, got "bad"')
		assert.strContains(
			errorsOf(manifest({ forest = { platform = "uefn", mounts = { Dev = {} } } })),
			'Property "forest.mounts" is Roblox only'
		)
	end)

	suite:case("does not treat section overrides as errors", function(assert)
		assert.eq(errorsOf(manifest({ wally = { description = "override", version = "2.0.0" } })), "")
	end)

	suite:case("warns about unrecognised licenses", function(assert)
		const warnings = warningsOf(manifest({ license = "MTI", wally = { license = "Apache2" } }))
		assert.strContains(warnings, 'Property "license" uses unrecognised license identifier(s): MTI')
		assert.strContains(warnings, 'Property "wally.license" uses unrecognised license identifier(s): Apache2')
	end)

	suite:case("warns when Forest visibility is missing", function(assert)
		assert.strContains(warningsOf(manifest({ forest = { platform = "roblox" } })), 'Property "forest.visibility"')
		assert.eq(warningsOf(manifest({ forest = { platform = "roblox", private = true } })), "")
	end)

	suite:case("warns when Ember would inherit non-GitHub authors", function(assert)
		const warnings = warningsOf(manifest({
			authors = { "Jane Doe <jane@example.com>", "averlyst" },
			ember = { target = { environment = "luau" } },
		}))
		assert.strContains(warnings, '"Jane Doe <jane@example.com>" is not a GitHub username')
		assert.strNotContains(warnings, '"averlyst"')
	end)

	suite:case("rejects Ember authors that are not GitHub usernames", function(assert)
		const errors = errorsOf(manifest({
			ember = { authors = { "averlyst", "Jane Doe" }, target = { environment = "luau" } },
		}))
		assert.strContains(
			errors,
			'Property "ember.authors[2]" expected to match pattern GitHub username, got "Jane Doe"'
		)
		assert.strNotContains(errors, '"averlyst"')
	end)

	suite:case("accepts pesde authors in name <email> (website) form", function(assert)
		const authors = {
			"Jane",
			"Jane Doe",
			"Jane Doe <jane@example.com>",
			"Jane Doe (https://example.com)",
			"Jane Doe <jane@example.com> (https://example.com)",
		}
		assert.eq(errorsOf(manifest({ pesde = { authors = authors, target = { environment = "luau" } } })), "")
	end)

	suite:case("rejects malformed pesde authors", function(assert)
		const errors = errorsOf(manifest({
			pesde = {
				authors = { "<jane@example.com>", "Jane (https://example.com) <jane@example.com>", "Jane <a b>" },
				target = { environment = "luau" },
			},
		}))
		const prefix = "expected to match pattern name <email> (website)"
		assert.strContains(errors, `Property "pesde.authors[1]" {prefix}, got "<jane@example.com>"`)
		assert.strContains(errors, `Property "pesde.authors[2]" {prefix}`)
		assert.strContains(errors, `Property "pesde.authors[3]" {prefix}`)
	end)

	suite:case("warns when pesde would inherit malformed authors", function(assert)
		const warnings = warningsOf(manifest({
			authors = { "<jane@example.com>", "Jane Doe <jane@example.com>" },
			pesde = { target = { environment = "luau" } },
		}))
		assert.strContains(warnings, '"<jane@example.com>" does not match pattern name <email> (website)')
		assert.strNotContains(warnings, '"Jane Doe <jane@example.com>"')
	end)
end)
