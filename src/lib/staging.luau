--[[
	Temporarily writes a generated manifest file, restoring whatever was there before.

	Publishing writes `wally.toml`, `pesde.toml`, `ember.toml` or `forest.json` only while the manager's command runs,
	so the `.pkg.luau` manifest stays the single source of truth. An existing file is moved to a backup directory and
	moved back afterwards, including when the command errors or the process is interrupted with Ctrl+C.

	Backups live outside the project, in `<system temp>/pkgtool-backups/<project path>/`, so package managers never
	pack them while their command runs. A backup left behind by a run that was killed is found by `findStaleBackups`.

	Example:
	```luau
	staging.withManifest(".", "wally.toml", contents, function()
		exec.run({ "wally", "publish" })
	end)
	```
]]

const fs = require("@std/fs")
const path = require("@std/path")
const process = require("@std/process")
const system = require("@std/system")

-- Types --
export type Staged = {
	--- Where the generated file was written
	filePath: string,
	--- Where the original file was moved to, if there was one
	backupPath: string?,
	restored: boolean,
}

-- Constants --
const BACKUP_ROOT_NAME = "pkgtool-backups"

--- Exit code for a process interrupted by SIGINT (128 + 2)
const INTERRUPTED_EXIT_CODE = 130

-- Functions --

const function joinPath(...: string): string
	return path.format(path.join(...))
end

--[[
	Returns the directory holding backups for the project directory `dir`.

	Each project gets its own directory, named after its absolute path (case-insensitive on Windows).
]]
const function backupDirectory(dir: string): string
	local absolute = path.format(path.resolve(dir))
	if system.win32 then
		absolute = string.lower(absolute)
	end

	const key = string.gsub(absolute, "[^%w%-%.]", "_")
	return joinPath(path.format(system.tmpdir()), BACKUP_ROOT_NAME, key)
end

--[[
	Removes the backup directory `backupDir` once nothing is left in it, so restored runs leave no trace.
]]
const function removeIfEmpty(backupDir: string): ()
	const ok, entries = pcall(fs.listDirectory, backupDir)
	if ok and #entries == 0 then
		const notRecursive: fs.RemoveDirectoryOptions = { recursive = false }
		pcall(fs.removeDirectory, backupDir, notRecursive)
	end
end

--[[
	Writes `contents` to `<dir>/<fileName>`, first moving an existing file to the backup directory.

	Errors if a backup from an earlier run still exists, since overwriting it could lose the original file.
	Call `restore` when done.
]]
const function stage(dir: string, fileName: string, contents: string): Staged
	const filePath = joinPath(dir, fileName)
	const backupDir = backupDirectory(dir)
	const backupPath = joinPath(backupDir, fileName)

	if fs.exists(backupPath) then
		error(
			`staging: a backup of {fileName} from an earlier run exists at {backupPath}; restore it or delete it first`,
			2
		)
	end

	local movedTo: string? = nil
	if fs.exists(filePath) then
		fs.createDirectory(backupDir, { makeParents = true })
		fs.move(filePath, backupPath)
		movedTo = backupPath
	end

	const ok, err = pcall(fs.writeStringToFile, filePath, contents)
	if not ok then
		-- Put the original back before reporting the failure
		if movedTo then
			fs.move(movedTo, filePath)
		end
		error(`staging: could not write {filePath}: {err}`, 2)
	end

	return { filePath = filePath, backupPath = movedTo, restored = false }
end

--[[
	Removes the generated file and moves the original back. Safe to call more than once.
]]
const function restore(staged: Staged): ()
	if staged.restored then
		return
	end
	staged.restored = true

	if fs.exists(staged.filePath) then
		fs.remove(staged.filePath)
	end

	const backupPath = staged.backupPath
	if backupPath and fs.exists(backupPath) then
		fs.move(backupPath, staged.filePath)
		removeIfEmpty(path.format(path.dirname(backupPath)))
	end
end

--[[
	Stages `contents` as `<dir>/<fileName>` while `fn` runs, then restores the original.

	Restores on success, on error (re-raising it), and on Ctrl+C (then exits with code 130).

	@return What `fn` returned.
]]
const function withManifest<T>(dir: string, fileName: string, contents: string, fn: () -> T): T
	const staged = stage(dir, fileName, contents)
	const interruptHandle = process.onSignal("SIGINT", function()
		restore(staged)
		process.exit(INTERRUPTED_EXIT_CODE)
	end)

	const ok, result = pcall(fn)
	interruptHandle:close()
	restore(staged)

	if not ok then
		error(result, 0)
	end

	return result
end

--[[
	Finds backups of files in `dir` left by a run that couldn't restore them (e.g. it was killed).

	@return The names of the original files that have a leftover backup, e.g. `{ "wally.toml" }`.
]]
const function findStaleBackups(dir: string): { string }
	const backupDir = backupDirectory(dir)
	const found: { string } = {}
	if not fs.exists(backupDir) then
		return found
	end

	for _, entry in fs.listDirectory(backupDir) do
		if entry.type == "file" then
			table.insert(found, entry.name)
		end
	end
	table.sort(found)

	return found
end

--[[
	Restores a leftover backup of `<dir>/<fileName>` over whatever is there now.
]]
const function restoreStale(dir: string, fileName: string): ()
	const filePath = joinPath(dir, fileName)
	const backupPath = joinPath(backupDirectory(dir), fileName)
	if not fs.exists(backupPath) then
		error(`staging: no backup of {fileName} to restore at {backupPath}`, 2)
	end

	if fs.exists(filePath) then
		fs.remove(filePath)
	end
	fs.move(backupPath, filePath)
	removeIfEmpty(backupDirectory(dir))
end

return table.freeze({
	backupDirectory = backupDirectory,
	stage = stage,
	restore = restore,
	withManifest = withManifest,
	findStaleBackups = findStaleBackups,
	restoreStale = restoreStale,
})
