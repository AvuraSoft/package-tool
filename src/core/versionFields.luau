--[[
	Finds and rewrites the version fields in a `.pkg.luau` manifest's source code.

	Edits go through `@std/syntax`, whose printer is lossless, so comments and formatting are kept and only the version
	strings change.

	The manifest table is the outermost table constructor with both `name` and `version` fields. Its `version` field
	and the `version` fields of its manager sections (`wally`, `pesde`, `ember`, `forest`) are found. A version must be
	a plain string literal (optionally parenthesised or cast, e.g. `"1.0.0" :: any`) to be rewritten.

	Example:
	```luau
	const source, changes, errors = versionFields.rewrite(text, function(field)
		return "2.0.0"
	end)
	print(changes[1].path, changes[1].from, changes[1].to) -- version 1.0.0 2.0.0
	```
]]

const syntax = require("@std/syntax")
const printer = require("@std/syntax/printer")
const query = require("@std/syntax/query")
const SyntaxTypes = require("@std/syntax/types")

const CoreTypes = require("./types")

-- Types --
type CstExpr = syntax.CstExpr
type CstExprTable = syntax.CstExprTable

export type VersionField = {
	--- Dot path of the field, e.g. "version" or "wally.version"
	path: string,
	--- Current version string
	value: string,
	--- The string literal node holding the value
	node: syntax.CstExprConstantString,
}

export type Change = {
	path: string,
	from: string,
	to: string,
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
	Returns the value of the `key = value` entry in a table constructor, if there is one.
]]
const function recordValue(tbl: CstExprTable, key: string): CstExpr?
	for _, entry in tbl.entries do
		if entry.kind == "record" then
			const record = entry :: syntax.CstTableExprRecordItem
			if record.key.text == key then
				return record.value
			end
		end
	end

	return nil
end

--[[
	Returns the outermost table constructor with both `name` and `version` fields.
]]
const function findManifestTable(parseResult: syntax.CstParseResult): CstExprTable?
	const tables = query.findAllFromRoot(parseResult, function(node: syntax.CstNode): CstExprTable?
		if node.kind == "expr" and (node :: CstExpr).tag == "table" then
			return node :: CstExprTable
		end
		return nil
	end)

	-- Tables are visited outermost first
	for _, tbl in tables.nodes do
		if recordValue(tbl, "name") ~= nil and recordValue(tbl, "version") ~= nil then
			return tbl
		end
	end

	return nil
end

--[[
	Adds the field at `path` to `fields` if its value is a quoted string literal, otherwise reports an error.
]]
const function readVersion(path: string, expr: CstExpr, fields: { VersionField }, errors: { string })
	const value = unwrap(expr)
	if value.tag ~= "string" then
		table.insert(
			errors,
			`Property "{path}" must be a string literal to be rewritten, found a {value.tag} expression`
		)
		return
	end

	const literal = value :: syntax.CstExprConstantString
	if literal.quoteStyle ~= "double" and literal.quoteStyle ~= "single" then
		table.insert(errors, `Property "{path}" must be a quoted string literal to be rewritten`)
		return
	end

	table.insert(fields, { path = path, value = literal.value.text, node = literal })
end

--[[
	Collects the version fields of an already parsed manifest.
]]
const function collect(parseResult: syntax.CstParseResult): ({ VersionField }, { string })
	const fields: { VersionField } = {}
	const errors: { string } = {}

	const manifest = findManifestTable(parseResult)
	if not manifest then
		return fields, { "No manifest table with 'name' and 'version' fields was found" }
	end

	readVersion("version", recordValue(manifest, "version") :: CstExpr, fields, errors)

	for _, id in CoreTypes.MANAGERS do
		const section = recordValue(manifest, id)
		const sectionTable = if section then unwrap(section) else nil
		if not sectionTable or sectionTable.tag ~= "table" then
			continue
		end

		const version = recordValue(sectionTable :: CstExprTable, "version")
		if version then
			readVersion(`{id}.version`, version, fields, errors)
		end
	end

	return fields, errors
end

const function parse(source: string): (syntax.CstParseResult?, string?)
	const ok, result = pcall(syntax.parse, source)
	if not ok then
		return nil, `The manifest could not be parsed: {result}`
	end

	return result, nil
end

--[[
	Finds the version fields in manifest source code.

	@return The version fields (the base `version` first), and errors for missing or unsupported fields.
]]
const function find(source: string): ({ VersionField }, { string })
	const parseResult, parseError = parse(source)
	if not parseResult then
		return {}, { parseError :: string }
	end

	return collect(parseResult)
end

--[[
	Rewrites version fields in manifest source code.

	@param update Returns the new version for a field, or nil to leave it unchanged.
	@return The new source, the changes made, and errors (the source is returned unchanged when there are errors).
]]
const function rewrite(source: string, update: (field: VersionField) -> string?): (string, { Change }, { string })
	const parseResult, parseError = parse(source)
	if not parseResult then
		return source, {}, { parseError :: string }
	end

	const fields, errors = collect(parseResult)
	if #errors > 0 then
		return source, {}, errors
	end

	const replacements: SyntaxTypes.Replacements = {}
	const changes: { Change } = {}
	for _, field in fields do
		const newVersion = update(field)
		if newVersion and newVersion ~= field.value then
			const quote = if field.node.quoteStyle == "single" then "'" else '"'
			replacements[field.node] = { content = `{quote}{newVersion}{quote}`, preserveTrivia = true }
			table.insert(changes, { path = field.path, from = field.value, to = newVersion })
		end
	end

	if #changes == 0 then
		return source, changes, {}
	end

	return printer.printFile(parseResult, replacements), changes, {}
end

return table.freeze({
	find = find,
	rewrite = rewrite,
})
