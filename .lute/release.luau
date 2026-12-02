--[[
	Prepares a release: sets `TOOL_VERSION`, moves the `[Unreleased]` changelog entries under the new version, commits,
	and tags the commit. Pushing the tag starts `.github/workflows/release.yml`.

	Usage, from the repository root:
		lute run .lute/release.luau <version> [--dry-run] [--push]

	* `<version>` is a SemVer version, with or without a leading `v` (`0.2.0`, `v1.0.0-rc.1`).
	* `--dry-run` runs the checks and prints the changes without writing, committing or tagging anything.
	* `--push` pushes `main` and the tag to `origin` in one atomic push. Without it, the push command is printed.

	Steps:
	1. Checks that the working tree is clean, `main` is checked out and up to date with `origin/main`, the version is
	   newer than the current `TOOL_VERSION`, the tag doesn't exist locally or on `origin`, and `[Unreleased]` has
	   entries.
	2. Sets `TOOL_VERSION` in `src/meta.luau`.
	3. In `CHANGELOG.md`, adds a `## [<version>] - <today>` heading under `## [Unreleased]` (so the entries move to
	   the new version and `[Unreleased]` is left empty), points the `[unreleased]` link at `v<version>...HEAD` and
	   adds a link for the new version.
	4. Runs `lute test tests`, the same tests the release workflow runs.
	5. Commits both files as `chore(release): v<version>` and creates an annotated tag `v<version>`.

	If a step fails after the files are written, nothing is committed; `git checkout -- CHANGELOG.md src/meta.luau`
	undoes the edits.
]]

const fs = require("@std/fs")
const process = require("@std/process")

const semvermath = require("../src/lib/semvermath")

-- Constants --
const META_FILE = "src/meta.luau"
const CHANGELOG_FILE = "CHANGELOG.md"
const BRANCH = "main"
const REMOTE = "origin"
const USAGE = "usage: lute run .lute/release.luau <version> [--dry-run] [--push]"

-- Functions --

const function fail(message: string): never
	print(`release: {message}`)
	process.exit(1)
	error("unreachable")
end

-- Runs a command, returning its trimmed stdout, or failing with its output
const function run(args: { string }): string
	const result = process.run(args)
	if not result.ok then
		const output = string.gsub(result.stdout .. result.stderr, "%s+$", "")
		fail(`'{table.concat(args, " ")}' failed (exit code {result.exitcode}):\n{output}`)
	end

	return (string.gsub(result.stdout, "%s+$", ""))
end

const function splitLines(source: string): { string }
	const lines: { string } = {}
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		table.insert(lines, line)
	end

	return lines
end

-- Whether `a` is newer than `b`, comparing only MAJOR.MINOR.PATCH, so `1.0.0` is newer than `1.0.0-dev`
const function isNewer(a: string, b: string): boolean
	const aMajor, aMinor, aPatch = semvermath.parse(a)
	const bMajor, bMinor, bPatch = semvermath.parse(b)
	if not (aMajor and aMinor and aPatch and bMajor and bMinor and bPatch) then
		return false
	end

	if aMajor ~= bMajor then
		return aMajor > bMajor
	elseif aMinor ~= bMinor then
		return aMinor > bMinor
	elseif aPatch ~= bPatch then
		return aPatch > bPatch
	end

	-- Same core: newer only when replacing a pre-release (`1.0.0-dev` -> `1.0.0` or `1.0.0-rc.2`), never a release
	return a ~= b and string.find(b, "-", 1, true) ~= nil
end

const function setToolVersion(source: string, version: string): string
	const updated, count = string.gsub(source, '\nconst TOOL_VERSION = "[^"\n]*"', `\nconst TOOL_VERSION = "{version}"`)
	if count ~= 1 then
		fail(`expected one 'const TOOL_VERSION = "..."' line in {META_FILE}, found {count}`)
	end

	return updated
end

const function currentToolVersion(source: string): string
	const version = string.match(source, '\nconst TOOL_VERSION = "([^"\n]*)"')
	if not version then
		fail(`no 'const TOOL_VERSION = "..."' line in {META_FILE}`)
	end

	return version :: string
end

--[[
	Moves the `[Unreleased]` entries under a new `## [<version>] - <date>` heading and updates the link definitions.

	@return The new changelog, and the link line for the new version (nil when there's no `[unreleased]` link)
]]
const function releaseChangelog(source: string, version: string, date: string): (string, string?)
	const lines = splitLines(source)

	-- Find the [Unreleased] section and the heading after it
	local unreleasedIndex: number? = nil
	local nextHeadingIndex: number? = nil
	for i, line in lines do
		if string.find(line, "^## ") then
			if unreleasedIndex then
				nextHeadingIndex = i
				break
			elseif string.find(string.lower(line), "^## %[unreleased%]") then
				unreleasedIndex = i
			end
		end
	end

	if not unreleasedIndex then
		fail(`no '## [Unreleased]' heading in {CHANGELOG_FILE}`)
	end
	const startIndex = unreleasedIndex :: number

	-- The section must have entries (link definitions and blank lines don't count)
	local hasEntries = false
	for i = startIndex + 1, (nextHeadingIndex or #lines + 1) - 1 do
		const line = lines[i]
		if not string.find(line, "^%s*$") and not string.find(line, "^%[[^%]]+%]: ") then
			hasEntries = true
			break
		end
	end

	if not hasEntries then
		fail(`'## [Unreleased]' in {CHANGELOG_FILE} has no entries to release`)
	end

	if string.find(source, `\n## [{version}]`, 1, true) then
		fail(`{CHANGELOG_FILE} already has a '## [{version}]' section`)
	end

	const previousVersion = if nextHeadingIndex then string.match(lines[nextHeadingIndex], "^## %[([^%]]+)%]") else nil

	-- Find the [unreleased] link, and drop it and any existing link for this version (both are rewritten below)
	local repoUrl: string? = nil
	const versionLabel = `[{version}]:`
	const kept: { string } = {}
	for _, line in lines do
		if string.find(string.lower(line), "^%[unreleased%]:") then
			repoUrl = string.match(line, "^%[[^%]]+%]:%s*(https?://[^/%s]+/[^/%s]+/[^/%s]+)")
		elseif string.sub(line, 1, #versionLabel) ~= versionLabel then
			table.insert(kept, line)
		end
	end

	-- Insert the new heading right under [Unreleased], which leaves [Unreleased] empty
	table.insert(kept, startIndex + 1, "")
	table.insert(kept, startIndex + 2, `## [{version}] - {date}`)

	-- Drop trailing blank lines, then put the new links first in the link block
	while #kept > 0 and string.find(kept[#kept], "^%s*$") do
		table.remove(kept)
	end

	local versionLink: string? = nil
	if repoUrl then
		versionLink = if previousVersion
			then `[{version}]: {repoUrl}/compare/v{previousVersion}...v{version}`
			else `[{version}]: {repoUrl}/releases/tag/v{version}`
		const newLinks = { `[unreleased]: {repoUrl}/compare/v{version}...HEAD`, versionLink :: string }

		-- The link block starts at the first link definition after the last heading
		local lastHeading = 0
		for i, line in kept do
			if string.find(line, "^## ") then
				lastHeading = i
			end
		end

		local blockStart: number? = nil
		for i = lastHeading + 1, #kept do
			if string.find(kept[i], "^%[[^%]]+%]: ") then
				blockStart = i
				break
			end
		end

		if blockStart then
			for offset, link in newLinks do
				table.insert(kept, blockStart + offset - 1, link)
			end
		else
			table.insert(kept, "")
			for _, link in newLinks do
				table.insert(kept, link)
			end
		end
	end

	return table.concat(kept, "\n") .. "\n", versionLink
end

-- Main --
const args = { select(2, ...) }
local version: string? = nil
local dryRun = false
local push = false
for _, arg in args do
	if arg == "--dry-run" then
		dryRun = true
	elseif arg == "--push" then
		push = true
	elseif string.sub(arg, 1, 1) == "-" or version then
		fail(`unexpected argument '{arg}'\n{USAGE}`)
	else
		version = if string.sub(arg, 1, 1) == "v" then string.sub(arg, 2) else arg
	end
end

if not version then
	fail(`missing version\n{USAGE}`)
end
const newVersion = version :: string
const tag = `v{newVersion}`

if semvermath.parse(newVersion) == nil or not string.find(newVersion, "^[%w.%-+]+$") then
	fail(`'{newVersion}' is not a SemVer version (MAJOR.MINOR.PATCH[-prerelease][+build])`)
end

-- 1. Checks
print("checking the repository...")
if not fs.exists(META_FILE) or not fs.exists(CHANGELOG_FILE) then
	fail("run this from the repository root")
end

const branch = run({ "git", "rev-parse", "--abbrev-ref", "HEAD" })
if branch ~= BRANCH then
	fail(`releases are made from '{BRANCH}', but '{branch}' is checked out`)
end

const status = run({ "git", "status", "--porcelain" })
if status ~= "" then
	fail(`the working tree has uncommitted changes:\n{status}`)
end

run({ "git", "fetch", "--quiet", REMOTE, BRANCH })
const behind = run({ "git", "rev-list", "--count", `HEAD..{REMOTE}/{BRANCH}` })
if behind ~= "0" then
	fail(`'{BRANCH}' is {behind} commit(s) behind '{REMOTE}/{BRANCH}'; pull first`)
end

if process.run({ "git", "rev-parse", "--quiet", "--verify", `refs/tags/{tag}` }).ok then
	fail(`tag '{tag}' already exists locally (delete it with 'git tag -d {tag}')`)
end

if run({ "git", "ls-remote", "--tags", REMOTE, `refs/tags/{tag}` }) ~= "" then
	fail(`tag '{tag}' already exists on '{REMOTE}' (delete it with 'git push {REMOTE} :refs/tags/{tag}')`)
end

const metaSource = fs.readFileToString(META_FILE)
const currentVersion = currentToolVersion(metaSource)
if not isNewer(newVersion, currentVersion) then
	fail(`{newVersion} is not newer than the current TOOL_VERSION {currentVersion}`)
end

-- 2-3. Edits
const date = os.date("%Y-%m-%d")
const newMeta = setToolVersion(metaSource, newVersion)
const newChangelog, versionLink = releaseChangelog(fs.readFileToString(CHANGELOG_FILE), newVersion, date)

print(`{META_FILE}: TOOL_VERSION {currentVersion} -> {newVersion}`)
print(`{CHANGELOG_FILE}: [Unreleased] -> [{newVersion}] - {date}`)
if versionLink then
	print(`{CHANGELOG_FILE}: added link {versionLink}`)
else
	print(`{CHANGELOG_FILE}: no '[unreleased]: <url>' link found, so no links were updated`)
end

const pushCommand = `git push --atomic {REMOTE} {BRANCH} {tag}`
if dryRun then
	print(`dry run: would run the tests, commit, tag {tag}{if push then ` and run '{pushCommand}'` else ""}`)
	process.exit(0)
end

fs.writeStringToFile(META_FILE, newMeta)
fs.writeStringToFile(CHANGELOG_FILE, newChangelog)

-- 4. Tests
print("running lute test tests...")
const tests = process.run({ "lute", "test", "tests" })
if not tests.ok then
	print(tests.stdout .. tests.stderr)
	fail(`tests failed; nothing was committed (undo the edits with 'git checkout -- {CHANGELOG_FILE} {META_FILE}')`)
end

-- 5. Commit and tag
run({ "git", "add", META_FILE, CHANGELOG_FILE })
run({ "git", "commit", "--quiet", "-m", `chore(release): {tag}` })
run({ "git", "tag", "--annotate", tag, "-m", tag })
print(`committed and tagged {tag}`)

if push then
	run({ "git", "push", "--atomic", REMOTE, BRANCH, tag })
	print(`pushed {BRANCH} and {tag}; the release workflow is starting`)
else
	print(`push when ready:\n\t{pushCommand}`)
end
