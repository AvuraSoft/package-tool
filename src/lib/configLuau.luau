--[[
	Reads and edits aliases in a Luau `.config.luau` file (https://rfcs.luau.org/config-luauconfig.html).

	A `.config.luau` file runs as Luau and returns `{ luau = { aliases = { name = "path" }, ... } }`. Edits splice text
	at the token locations `@std/syntax` reports, so everything outside the edited entry (comments, formatting, other
	settings) is kept byte for byte. A new entry follows the style of the table it goes into: its own line in a
	multi-line table, after the last entry in a single-line one. Missing `luau` and `aliases` tables are created.

	The config must be written as table constructors: `return { ... }`, or `return config` with a top-level
	`local`/`const config = { ... }` (the same goes for the `luau` and `aliases` values). Parentheses and type casts
	(`{ ... } :: Config`) are fine.

	Example:
	```luau
	const lookup, err = configLuau.findAlias(source, "pkgtool")
	if lookup and lookup.current == nil then
		source = configLuau.setAlias(source, "pkgtool", "~/.pkgtool/typedefs/1.0.0")
	end
	```
]]

const syntax = require("@std/syntax")

-- Types --
type CstExpr = syntax.CstExpr
type CstExprTable = syntax.CstExprTable
type Span = syntax.Span

export type Lookup = {
	--- The alias's value: the string's text for a string literal, otherwise the expression's source. Nil if unset
	current: string?,
	--- Whether `current` is a string literal
	literal: boolean,
}

export type NewConfig = {
	read languagemode: string?,
	read aliases: { [string]: string }?,
}

--- Replaces the source bytes from `start` up to (not including) `finish` with `text`
type Splice = { start: number, finish: number, text: string }

--- Where an alias is set, or the table it would be added to
type Target = {
	root: syntax.CstStatBlock,
	--- Byte offset of each line's first character
	lineStarts: { number },
	--- The alias's value, if it is set
	value: CstExpr?,
	--- The innermost table that exists on the path config -> luau -> aliases
	container: CstExprTable,
	--- The tables missing below `container`, e.g. { "aliases" } when `luau` exists but `aliases` doesn't
	missing: { string },
}

-- Constants --
const PATH = { "luau", "aliases" }
const DEFAULT_INDENT = "\t"
--- How many `local a = b` hops to follow before giving up
const MAX_RESOLVE_DEPTH = 16

--- Keywords that can't be bare table keys
-- stylua: ignore
const RESERVED: { string } = {
	"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not",
	"or", "repeat", "return", "then", "true", "until", "while",
}

-- Functions --

--[[
	Strips parentheses and type casts around a value.
]]
const function unwrap(expr: CstExpr): CstExpr
	local current = expr
	while true do
		if current.tag == "group" then
			current = (current :: syntax.CstExprGroup).expression
		elseif current.tag == "cast" then
			current = (current :: syntax.CstExprTypeAssertion).operand
		else
			return current
		end
	end
end

--[[
	Returns the value a top-level `local` or `const` declares for `binding`.
]]
const function declaredValue(root: syntax.CstStatBlock, binding: syntax.CstLocal): CstExpr?
	for _, stat in root.statements do
		const decl: {
			read variables: syntax.CstPunctuated<syntax.CstLocal>,
			read values: syntax.CstPunctuated<CstExpr>,
		}? = if stat.tag
				== "local"
			then stat :: syntax.CstStatLocal
			elseif stat.tag == "const" then stat :: syntax.CstStatConst
			else nil
		if decl then
			for i, variable in decl.variables do
				if variable == binding then
					return decl.values[i]
				end
			end
		end
	end

	return nil
end

--[[
	Unwraps a value and follows references to top-level locals to the expression they were declared with.
]]
const function resolve(expr: CstExpr, root: syntax.CstStatBlock): CstExpr
	local current = unwrap(expr)
	for _ = 1, MAX_RESOLVE_DEPTH do
		if current.tag ~= "local" then
			break
		end

		const value = declaredValue(root, (current :: syntax.CstExprLocal)["local"])
		if not value then
			break
		end
		current = unwrap(value)
	end

	return current
end

--[[
	Returns the value of the `key = value` or `["key"] = value` entry in a table constructor, if there is one.
]]
const function entryValue(tbl: CstExprTable, key: string): CstExpr?
	for _, entry in tbl.entries do
		if entry.kind == "record" then
			const record = entry :: syntax.CstTableExprRecordItem
			if record.key.text == key then
				return record.value
			end
		elseif entry.kind == "general" then
			const general = entry :: syntax.CstTableExprGeneralItem
			const keyExpr = unwrap(general.key)
			if keyExpr.tag == "string" and (keyExpr :: syntax.CstExprConstantString).value.text == key then
				return general.value
			end
		end
	end

	return nil
end

const function findLineStarts(source: string): { number }
	const starts = { 1 }
	local position: number? = string.find(source, "\n", 1, true)
	while position do
		table.insert(starts, position + 1)
		position = string.find(source, "\n", position + 1, true)
	end

	return starts
end

--[[
	Converts a 1-based line and byte column to a byte offset in the source.
]]
const function offset(lineStarts: { number }, line: number, column: number): number
	return lineStarts[line] + column - 1
end

--[[
	Returns the byte range a span covers, with an exclusive end.
]]
const function range(lineStarts: { number }, span: Span): (number, number)
	return offset(lineStarts, span.beginLine, span.beginColumn), offset(lineStarts, span.endLine, span.endColumn)
end

--[[
	Finds the alias `name`, or where it would go.

	@return The target, or nil and an error that reads after the file name ("could not be parsed: ...").
]]
const function locate(source: string, name: string): (Target?, string?)
	const ok, parsed = pcall(syntax.parse, source)
	if not ok then
		return nil, `could not be parsed: {parsed}`
	end

	const root = parsed.root
	const last = root.statements[#root.statements]
	const returned = if last and last.tag == "return" then (last :: syntax.CstStatReturn).expressions[1] else nil
	if not returned then
		return nil, "does not return a config table"
	end

	const config = resolve(returned, root)
	if config.tag ~= "table" then
		return nil, `returns a {config.tag} expression instead of a table constructor`
	end

	local container = config :: CstExprTable
	for i, key in PATH do
		const value = entryValue(container, key)
		if value == nil then
			return {
				root = root,
				lineStarts = findLineStarts(source),
				value = nil,
				container = container,
				missing = table.move(PATH, i, #PATH, 1, {}),
			},
				nil
		end

		const resolved = resolve(value, root)
		if resolved.tag ~= "table" then
			return nil,
				`sets {table.concat(PATH, ".", 1, i)} to a {resolved.tag} expression instead of a table constructor`
		end
		container = resolved :: CstExprTable
	end

	return {
		root = root,
		lineStarts = findLineStarts(source),
		value = entryValue(container, name),
		container = container,
		missing = {},
	},
		nil
end

--[[
	Quotes a string as a Luau double-quoted string literal.
]]
const function quote(value: string): string
	local escaped = string.gsub(value, "\\", "\\\\")
	escaped = string.gsub(escaped, '"', '\\"')
	escaped = string.gsub(escaped, "\n", "\\n")
	escaped = string.gsub(escaped, "\r", "\\r")
	return `"{escaped}"`
end

--[[
	Returns `name` as a table key: bare when it is an identifier, otherwise `["name"]`.
]]
const function keyFor(name: string): string
	if string.find(name, "^[%a_][%w_]*$") and not table.find(RESERVED, name) then
		return name
	end

	return `[{quote(name)}]`
end

--[[
	Renders `leaf` nested inside the tables named by `keys[i..]`, on one line.
]]
const function renderInline(keys: { string }, i: number, leaf: string): string
	if i > #keys then
		return leaf
	end

	return `{keys[i]} = \{ {renderInline(keys, i + 1, leaf)} }`
end

--[[
	Renders `leaf` nested inside the tables named by `keys[i..]`, one entry per line. `indent` is the indentation of
	the line the result starts on.
]]
const function renderBlock(
	keys: { string },
	i: number,
	leaf: string,
	indent: string,
	unit: string,
	newline: string
): string
	if i > #keys then
		return leaf
	end

	const inner = indent .. unit
	const body = renderBlock(keys, i + 1, leaf, inner, unit, newline)
	return `{keys[i]} = \{{newline}{inner}{body},{newline}{indent}}`
end

--[[
	The splices that add `leaf` (wrapped in the target's missing tables) to the end of the target's container.
]]
const function insertion(source: string, target: Target, leaf: string): { Splice }
	const tbl = target.container
	const starts = target.lineStarts
	const entries = tbl.entries
	const last = entries[#entries]
	const splices: { Splice } = {}

	const close = tbl.closeBrace.location
	const closeLineStart = starts[close.beginLine]
	const closeIndent = string.sub(source, closeLineStart, offset(starts, close.beginLine, close.beginColumn) - 1)

	if string.find(closeIndent, "^[ \t]*$") then
		-- The closing brace starts its line, so the entry goes on a line of its own above it
		const newline = if string.find(source, "\r\n", 1, true) then "\r\n" else "\n"
		local unit = DEFAULT_INDENT
		local indent = closeIndent .. unit

		if last then
			const lastStart = last.location
			const lead = string.sub(
				source,
				starts[lastStart.beginLine],
				offset(starts, lastStart.beginLine, lastStart.beginColumn) - 1
			)
			-- Match the last entry's indentation when it starts its line, deeper than the brace
			if
				string.find(lead, "^[ \t]*$")
				and #lead > #closeIndent
				and string.sub(lead, 1, #closeIndent) == closeIndent
			then
				indent = lead
				unit = string.sub(lead, #closeIndent + 1)
			end

			if not last.separator then
				const _, valueEnd = range(starts, last.value.location)
				table.insert(splices, { start = valueEnd, finish = valueEnd, text = "," })
			end
		end

		const body = renderBlock(target.missing, 1, leaf, indent, unit, newline)
		table.insert(splices, { start = closeLineStart, finish = closeLineStart, text = `{indent}{body},{newline}` })
	elseif last then
		const inline = renderInline(target.missing, 1, leaf)
		if last.separator then
			const _, separatorEnd = range(starts, last.separator.location)
			table.insert(splices, { start = separatorEnd, finish = separatorEnd, text = ` {inline},` })
		else
			const _, valueEnd = range(starts, last.value.location)
			table.insert(splices, { start = valueEnd, finish = valueEnd, text = `, {inline}` })
		end
	else
		-- An empty table on one line, e.g. `{}`
		const start = range(starts, tbl.openBrace.location)
		const _, finish = range(starts, close)
		table.insert(splices, { start = start, finish = finish, text = `\{ {renderInline(target.missing, 1, leaf)} }` })
	end

	return splices
end

const function applySplices(source: string, splices: { Splice }): string
	table.sort(splices, function(a: Splice, b: Splice): boolean
		return a.start > b.start
	end)

	local result = source
	for _, splice in splices do
		result = string.sub(result, 1, splice.start - 1) .. splice.text .. string.sub(result, splice.finish)
	end

	return result
end

--[[
	Describes an alias's value: its text when it's a string literal (following locals), otherwise its source.
]]
const function lookupOf(source: string, target: Target, value: CstExpr): Lookup
	const resolved = resolve(value, target.root)
	if resolved.tag == "string" then
		return { current = (resolved :: syntax.CstExprConstantString).value.text, literal = true }
	end

	const start, finish = range(target.lineStarts, value.location)
	return { current = string.sub(source, start, finish - 1), literal = false }
end

--[[
	Looks up the alias `name` in `.config.luau` source code.

	@return The alias's current value, or nil and an error when the file can't be parsed or its aliases can't be
	found (the error reads after the file name, e.g. "could not be parsed: ...").
]]
const function findAlias(source: string, name: string): (Lookup?, string?)
	const target, err = locate(source, name)
	if not target then
		return nil, err
	end

	const value = target.value
	if not value then
		return { current = nil, literal = false }, nil
	end

	return lookupOf(source, target, value), nil
end

--[[
	Lists every alias set in `.config.luau` source code, by name as written. Entries whose key isn't a plain name or
	string literal are skipped.

	@return The aliases (empty when the `luau` or `aliases` table is missing), or nil and an error like `findAlias`'s.
]]
const function listAliases(source: string): ({ [string]: Lookup }?, string?)
	const target, err = locate(source, "")
	if not target then
		return nil, err
	end

	const aliases: { [string]: Lookup } = {}
	if #target.missing > 0 then
		return aliases, nil
	end

	for _, entry in target.container.entries do
		if entry.kind == "record" then
			const record = entry :: syntax.CstTableExprRecordItem
			aliases[record.key.text] = lookupOf(source, target, record.value)
		elseif entry.kind == "general" then
			const general = entry :: syntax.CstTableExprGeneralItem
			const keyExpr = unwrap(general.key)
			if keyExpr.tag == "string" then
				aliases[(keyExpr :: syntax.CstExprConstantString).value.text] = lookupOf(source, target, general.value)
			end
		end
	end

	return aliases, nil
end

--[[
	Sets the alias `name` to `value` in `.config.luau` source code, replacing its current value or adding it.

	@return The new source, or nil and an error like `findAlias`'s.
]]
const function setAlias(source: string, name: string, value: string): (string?, string?)
	const target, err = locate(source, name)
	if not target then
		return nil, err
	end

	const quoted = quote(value)
	local splices: { Splice }
	if target.value then
		const start, finish = range(target.lineStarts, target.value.location)
		splices = { { start = start, finish = finish, text = quoted } }
	else
		splices = insertion(source, target, `{keyFor(name)} = {quoted}`)
	end
	const updated = applySplices(source, splices)

	-- Check the edit by reading it back; string literal text is compared with its escapes
	const check = findAlias(updated, name)
	if not check or check.current ~= string.sub(quoted, 2, -2) then
		return nil, "could not be edited safely"
	end

	return updated, nil
end

--[[
	Source code for a new `.config.luau` file.
]]
const function create(config: NewConfig): string
	const lines = { "return {", "\tluau = {" }
	if config.languagemode then
		table.insert(lines, `\t\tlanguagemode = {quote(config.languagemode)},`)
	end

	if config.aliases then
		const names: { string } = {}
		for aliasName in config.aliases do
			table.insert(names, aliasName)
		end
		table.sort(names)

		table.insert(lines, "\t\taliases = {")
		for _, aliasName in names do
			table.insert(lines, `\t\t\t{keyFor(aliasName)} = {quote(config.aliases[aliasName])},`)
		end
		table.insert(lines, "\t\t},")
	end

	table.insert(lines, "\t},")
	table.insert(lines, "}")
	table.insert(lines, "")
	return table.concat(lines, "\n")
end

return table.freeze({
	findAlias = findAlias,
	listAliases = listAliases,
	setAlias = setAlias,
	create = create,
})
