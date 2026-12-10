--[[
	The interface every package manager backend implements.

	A backend turns a `Resolved` manifest (see `src/core/resolve.luau`) into the manager's manifest file and the
	commands that publish or install it. Backends never touch the filesystem or run anything themselves; the `publish`
	and `install` subcommands write the rendered file and run the arguments.
]]

const CoreTypes = require("../core/types")

-- Types --
export type ManagerId = CoreTypes.ManagerId
export type Resolved = CoreTypes.Resolved

--- Environment variables, passed in so backends stay testable
export type Env = { [string]: string }

--- Information about the publish that isn't part of the manifest
export type RenderContext = {
	--- File name of the `.pkg.luau` manifest being published, e.g. "default.pkg.luau"
	sourceFile: string,
	--- Lines of the `.gitignore` next to the manifest, if there is one (Wally treats them as excludes)
	gitignore: { string }?,
}

export type Backend = {
	id: ManagerId,
	--- Name shown to users
	displayName: string,
	--- Names the manager's command-line tool may be installed under, in order of preference
	executables: { string },
	--- How to install the tool, shown when none of `executables` can be run
	installHint: string,
	--- How to log in, added to `installHint` when publishing finds no executable (e.g. "log in with 'wally login'").
	--- nil if publishing needs no login step
	loginHint: string?,
	--- File the rendered manifest is written to, in the manifest's directory
	manifestFile: string,

	--- Renders the manager's manifest file
	render: (resolved: Resolved, context: RenderContext) -> string,
	--- Arguments that publish the package, without the executable
	publishArgs: (resolved: Resolved, env: Env) -> { string },
	--- Arguments that install the dependencies in the manifest (dev dependencies included), without the executable
	installArgs: (resolved: Resolved, env: Env) -> { string },
	--- Flag that makes the install use the lockfile as it is, failing when it's missing or outdated. nil if the
	--- manager has none
	lockedInstallFlag: string?,
	--- Arguments for the manager's own dry run, without the executable. nil if it has none, in which case the
	--- rendered manifest is printed instead
	dryRunArgs: ((resolved: Resolved, env: Env) -> { string })?,
	--- Problems that would make publishing fail, checked before staging anything
	preflight: ((resolved: Resolved, env: Env) -> { string })?,
	--- Values in the arguments to hide when printing commands (e.g. tokens)
	secrets: ((resolved: Resolved, env: Env) -> { string })?,
	--- Files the dry run creates in the manifest's directory, removed afterwards unless they already existed
	dryRunArtifacts: { string }?,
	--- The error a command reported in its output (stdout then stderr), for managers that exit with code 0 when
	--- publishing fails. nil when the output shows no error
	outputError: ((output: string, dryRun: boolean) -> string?)?,
}

return nil
