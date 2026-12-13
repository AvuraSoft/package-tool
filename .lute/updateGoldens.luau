--[[
	Regenerates the golden manifests in `tests/golden/` from `tests/fixtures/validAll.pkg.luau` (one per manager, named
	after its manifest file), and `tests/golden/ember-full.toml` from `tests/fixtures/validEmber.pkg.luau`.

	Usage, from the repository root:
		lute run .lute/updateGoldens.luau

	Run it after an intentional change to a backend's output, then review the diff of `tests/golden/` before
	committing. `tests/backends/render.test.luau` compares against these files.
]]

const fs = require("@std/fs")

const backends = require("../src/backends")
const loader = require("../src/core/loader")
const resolve = require("../src/core/resolve")

-- Constants --
const GOLDEN_DIR = "tests/golden"

--- Fixture file name -> golden file name per manager (the manager's manifest file when not listed)
const FIXTURES = {
	["validAll.pkg.luau"] = {},
	["validEmber.pkg.luau"] = { ember = "ember-full.toml" },
}

-- Main --
fs.createDirectory(GOLDEN_DIR, { makeParents = true })

for fixture, names in FIXTURES do
	const manifest, err = loader.load(`tests/fixtures/{fixture}`)
	assert(manifest, err)

	const resolved, errors = resolve.resolve(manifest)
	assert(#errors == 0, table.concat(errors, "\n"))

	for _, r in resolved do
		const backend = backends.get(r.manager)
		const goldenPath = `{GOLDEN_DIR}/{(names :: any)[r.manager] or backend.manifestFile}`
		fs.writeStringToFile(goldenPath, backend.render(r, { sourceFile = fixture }))
		print(`wrote {goldenPath}`)
	end
end
