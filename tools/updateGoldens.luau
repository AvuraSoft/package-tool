--[[
	Regenerates the golden manifests in `tests/golden/` from `tests/fixtures/validAll.pkg.luau`.

	Usage, from the repository root:
		lute run tools/updateGoldens.luau

	Run it after an intentional change to a backend's output, then review the diff of `tests/golden/` before
	committing. `tests/backends/render.test.luau` compares against these files.
]]

const fs = require("@std/fs")

const backends = require("../src/backends")
const loader = require("../src/core/loader")
const resolve = require("../src/core/resolve")

-- Constants --
const FIXTURE = "tests/fixtures/validAll.pkg.luau"
const GOLDEN_DIR = "tests/golden"

-- Main --
const manifest, err = loader.load(FIXTURE)
assert(manifest, err)

fs.createDirectory(GOLDEN_DIR, { makeParents = true })

const resolved, errors = resolve.resolve(manifest)
assert(#errors == 0, table.concat(errors, "\n"))

for _, r in resolved do
	const backend = backends.get(r.manager)
	const goldenPath = `{GOLDEN_DIR}/{backend.manifestFile}`
	fs.writeStringToFile(goldenPath, backend.render(r, { sourceFile = "validAll.pkg.luau" }))
	print(`wrote {goldenPath}`)
end
