--[[
	Pretty-printed JSON with a deterministic key order.

	`@std/json` writes object keys in hash order, which makes generated manifests differ between runs. This writer
	uses `src/lib/keyOrder.luau` instead. Use `@std/json` to parse.

	* Tables whose keys are exactly 1..n are arrays. Empty tables are written as `{}`.
	* Indentation is two spaces, and the output ends with a newline.

	Example:
	```luau
	print(orderedJson.serialize({ version = "1.0.0", name = "foo" }, { [""] = { "name" } }))
	-- {
	--   "name": "foo",
	--   "version": "1.0.0"
	-- }
	```
]]

--!optimize 2

const keyOrder = require("./keyOrder")

-- Constants --
const INDENT = "  "

const ESCAPES = table.freeze({
	["\\"] = "\\\\",
	['"'] = '\\"',
	["\b"] = "\\b",
	["\t"] = "\\t",
	["\n"] = "\\n",
	["\f"] = "\\f",
	["\r"] = "\\r",
} :: { [string]: string })

-- Functions --

const function serializeString(value: string): string
	const escaped = string.gsub(value, '[%c\\"]', function(c: string): string
		return ESCAPES[c] or string.format("\\u%04x", string.byte(c))
	end)

	return `"{escaped}"`
end

const function isArray(value: { [any]: any }): boolean
	local count = 0
	for _ in value do
		count += 1
	end

	return count > 0 and count == #value
end

const function serializeValue(value: unknown, path: string, order: keyOrder.KeyOrder?, depth: number): string
	const kind = type(value)
	if kind == "string" then
		return serializeString(value :: string)
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "number" then
		const n = value :: number
		if n ~= n or n == math.huge or n == -math.huge then
			error(`orderedJson: cannot serialize {n} at "{path}"`, 0)
		end
		return if n // 1 == n and math.abs(n) < 2 ^ 53 then string.format("%d", n) else string.format("%.17g", n)
	elseif kind ~= "table" then
		error(`orderedJson: cannot serialize {kind} at "{path}"`, 0)
	end

	const t = value :: { [any]: any }
	if next(t) == nil then
		return "{}"
	end

	const inner = string.rep(INDENT, depth + 1)
	const outer = string.rep(INDENT, depth)
	const parts: { string } = {}

	if isArray(t) then
		for i, element in t do
			parts[i] = inner .. serializeValue(element, `{path}[{i}]`, order, depth + 1)
		end
		return `[\n{table.concat(parts, ",\n")}\n{outer}]`
	end

	for _, key in keyOrder.orderedKeys(t, path, order, "orderedJson") do
		const child = serializeValue(t[key], keyOrder.joinPath(path, key), order, depth + 1)
		table.insert(parts, `{inner}{serializeString(key)}: {child}`)
	end
	return `\{\n{table.concat(parts, ",\n")}\n{outer}}`
end

--[[
	Serializes `value` to pretty-printed JSON.

	Errors on values JSON can't represent (functions, NaN, infinities, non-string keys in objects).

	@param order Key order per table path, see `src/lib/keyOrder.luau`.
]]
const function serialize(value: unknown, order: keyOrder.KeyOrder?): string
	return serializeValue(value, "", order, 0) .. "\n"
end

return table.freeze({
	serialize = serialize,
})
