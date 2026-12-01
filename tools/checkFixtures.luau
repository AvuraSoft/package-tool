--[[
	Type checks the manifest fixtures with luau-lsp (new solver) and compares the errors with what each fixture expects.

	Usage, from the repository root:
		lute run tools/checkFixtures.luau

	* `default.pkg.luau` and `tests/fixtures/valid-*.pkg.luau` must have no type errors.
	* `tests/fixtures/invalid-*.pkg.luau` must report every message listed on an `-- expect: <message>` line (a substring
	  match against the checker output).

	Exits with code 1 if any fixture fails.
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const stringext = require("@std/stringext")

-- Constants --
const FIXTURES_DIR = "tests/fixtures"
const VALID_FILES = { "default.pkg.luau" }

-- Functions --
const function analyze(file: string): (string, number)
	const result = process.run({
		"luau-lsp",
		"analyze",
		"--platform=standard",
		"--flag:LuauSolverV2=true",
		"--settings=.vscode/settings.json",
		file,
	})

	const output = result.stdout .. result.stderr
	local errorCount = 0
	for _ in string.gmatch(output, "TypeError:") do
		errorCount += 1
	end

	return output, errorCount
end

const function expectations(source: string): { string }
	const expected: { string } = {}
	for message in string.gmatch(source, "%-%- expect: ([^\n]+)") do
		table.insert(expected, (string.gsub(message, "%s+$", "")))
	end

	return expected
end

const function checkValid(file: string): boolean
	const output, errorCount = analyze(file)
	if errorCount == 0 then
		print(`PASS {file}`)
		return true
	end

	print(`FAIL {file}: expected no type errors, got {errorCount}\n{output}`)
	return false
end

const function checkInvalid(file: string): boolean
	const expected = expectations(fs.readFileToString(file))
	if #expected == 0 then
		print(`FAIL {file}: no '-- expect:' lines`)
		return false
	end

	const output = analyze(file)
	const missing: { string } = {}
	for _, message in expected do
		if not string.find(output, message, 1, true) then
			table.insert(missing, message)
		end
	end

	if #missing == 0 then
		print(`PASS {file} ({#expected} expected errors)`)
		return true
	end

	print(`FAIL {file}: missing expected errors:\n  {table.concat(missing, "\n  ")}\n--- output ---\n{output}`)
	return false
end

-- Main --
local passed = true
const validFiles = table.clone(VALID_FILES)
const invalidFiles: { string } = {}

for _, entry in fs.listDirectory(FIXTURES_DIR) do
	const name = entry.name
	if not stringext.hasSuffix(name, ".pkg.luau") then
		continue
	end

	const file = path.format(path.join(FIXTURES_DIR, name))
	if stringext.hasPrefix(name, "valid-") then
		table.insert(validFiles, file)
	elseif stringext.hasPrefix(name, "invalid-") then
		table.insert(invalidFiles, file)
	end
end

table.sort(validFiles)
table.sort(invalidFiles)

for _, file in validFiles do
	passed = checkValid(file) and passed
end

for _, file in invalidFiles do
	passed = checkInvalid(file) and passed
end

process.exit(if passed then 0 else 1)
