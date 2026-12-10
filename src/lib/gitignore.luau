--[[
	Reads a project's `.gitignore`.

	`readLines` returns the lines as Wally reads them, for rendering `wally.toml`. `ignoresTopLevel` answers whether a
	file or folder directly inside the project is ignored, close enough to Git's rules to warn about missing entries:
	comments, negations and blank lines are skipped, a leading or trailing `/` is dropped, and the rest is matched as
	a glob (see `src/lib/glob.luau`).

	Example:
	```luau
	const lines = gitignore.readLines(".")
	print(gitignore.ignoresTopLevel(lines, "Packages"))
	```
]]

const fs = require("@std/fs")
const path = require("@std/path")

const glob = require("./glob")

-- Functions --

--[[
	Returns the lines of `<dir>/.gitignore` as Wally reads them (line endings stripped, nothing else), or nil.
]]
const function readLines(dir: string): { string }?
	const filePath = path.format(path.join(dir, ".gitignore"))
	if not fs.exists(filePath) then
		return nil
	end

	const text = string.gsub(fs.readFileToString(filePath), "\r\n", "\n")
	const lines = string.split(text, "\n")
	-- A trailing newline doesn't start another line
	if lines[#lines] == "" then
		table.remove(lines)
	end

	return lines
end

--[[
	Returns whether `lines` (from `readLines`) ignore the file or folder `name` directly inside the project.
]]
const function ignoresTopLevel(lines: { string }?, name: string): boolean
	for _, line in lines or {} do
		local pattern = string.match(line, "^%s*(.-)%s*$") :: string
		const first = string.sub(pattern, 1, 1)
		if pattern == "" or first == "#" or first == "!" then
			continue
		end

		pattern = string.gsub(string.gsub(pattern, "^/", ""), "/$", "")
		if glob.matches(pattern, name) then
			return true
		end
	end

	return false
end

return table.freeze({
	readLines = readLines,
	ignoresTopLevel = ignoresTopLevel,
})
