--[[
	Command-line parser declarations for pkgtool.

	`build()` returns a fresh parser tree each call, since parsers keep their parse results.
]]

const cli = require("./lib/cli")

-- Types --
export type Parsers = {
	root: cli.Parser,
	publish: cli.Parser,
	version: cli.Parser,
	bump: cli.Parser,
	drop: cli.Parser,
	set: cli.Parser,
	init: cli.Parser,
	setup: cli.Parser,
}

-- Constants --
const DEFAULT_MANIFEST = "default.pkg.luau"

-- Functions --

const function addHelp(parser: cli.Parser)
	parser:add("help", "flag", { aliases = { "h" }, help = "Show this help message and exit." })
end

const function addConfigOption(parser: cli.Parser)
	parser:add("config", "option", {
		help = "Luau config to create when the project has none: .luaurc (default) or .config.luau.",
	})
end

const function addVersionChangeOptions(parser: cli.Parser)
	parser:add("manifest", "option", {
		aliases = { "m" },
		default = DEFAULT_MANIFEST,
		help = `Manifest to change. Defaults to {DEFAULT_MANIFEST}.`,
	})
	parser:add("dry-run", "flag", { aliases = { "d" }, help = "Print changes without writing to the manifest." })
	addHelp(parser)
end

--[[
	Builds the parser tree.
]]
const function build(): Parsers
	const root = cli.parser()
	addHelp(root)
	root:add("version", "flag", { aliases = { "V" }, help = "Print the pkgtool version and exit." })

	-- publish --
	const publish = root:subcommand("publish", { help = "Publish packages with every configured package manager." })
	publish:add("manifests", "variadic", {
		help = `Manifests (.pkg.luau) to publish. Defaults to {DEFAULT_MANIFEST}.`,
	})
	publish:add("dry-run", "flag", {
		aliases = { "d" },
		help = "Run each manager's dry run instead of publishing (managers without one just print their manifest).",
	})
	publish:add("continue", "flag", {
		aliases = { "c" },
		help = "Keep publishing to the remaining managers after a failure.",
	})
	publish:add("only", "option", {
		aliases = { "o" },
		help = "Only publish to these managers (comma-separated: wally,pesde,ember,forest).",
	})
	publish:add("skip", "option", {
		aliases = { "s" },
		help = "Don't publish to these managers (comma-separated).",
	})
	publish:add("restore-backups", "flag", {
		help = "Restore manifest files backed up by an interrupted run, then exit without publishing.",
	})
	addHelp(publish)

	-- version --
	const version = root:subcommand("version", { help = "Change the version in a manifest." })
	addHelp(version)

	const bump = version:subcommand("bump", {
		aliases = { "increment", "upgrade" },
		help = "Increase the version: major, minor, patch (default) or a delta such as 0.1.0.",
	})
	bump:add("change", "positional", { help = "major, minor, patch (default), or a delta such as 0.1.0." })
	bump:add("pre", "option", { help = "Append a pre-release identifier, e.g. rc.1." })
	addVersionChangeOptions(bump)

	const drop = version:subcommand("drop", {
		aliases = { "decrement", "downgrade" },
		help = "Decrease the version by a delta (default 0.0.1).",
	})
	drop:add("change", "positional", { help = "A delta such as 0.1.0. Defaults to 0.0.1." })
	addVersionChangeOptions(drop)

	const set = version:subcommand("set", { help = "Set the version." })
	set:add("version", "positional", { help = "The new version, e.g. 2.0.0." })
	addVersionChangeOptions(set)

	-- init --
	const init = root:subcommand("init", {
		help = "Create default.pkg.luau and set up editor type checking for it.",
	})
	init:add("force", "flag", {
		aliases = { "f" },
		help = "Overwrite an existing default.pkg.luau and pkgtool alias.",
	})
	addConfigOption(init)
	addHelp(init)

	-- setup --
	const setup = root:subcommand("setup", {
		help = "Install the defineConfig type definitions and point this project's .luaurc or .config.luau at them.",
	})
	setup:add("force", "flag", {
		aliases = { "f" },
		help = "Replace a pkgtool alias that points somewhere else.",
	})
	addConfigOption(setup)
	addHelp(setup)

	return {
		root = root,
		publish = publish,
		version = version,
		bump = bump,
		drop = drop,
		set = set,
		init = init,
		setup = setup,
	}
end

return table.freeze({
	DEFAULT_MANIFEST = DEFAULT_MANIFEST,
	build = build,
})
