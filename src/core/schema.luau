--[[
	A small runtime schema checker for manifest tables.

	Mirrors the type-level validators in `src/types/config/validateTypes/`, so manifests are validated even
	when nobody ran the type checker. Error messages use the same `Property "a.b"` style.

	Example:
	```luau
	const target = schema.record({
		environment = schema.required(schema.enum({ "luau", "lune" })),
		lib = schema.string(),
	})

	const errors = {}
	schema.check("pesde.target", { environment = "lute" }, target, errors)
	print(errors[1]) -- Property "pesde.target.environment" expected to be "luau" | "lune", got "lute"
	```
]]

-- Types --
export type Kind = "any" | "string" | "boolean" | "number" | "literal" | "enum" | "array" | "map" | "record" | "union"

export type Schema = {
	kind: Kind,
	--- Whether `nil` is rejected
	required: boolean?,
	--- Display name used in messages instead of the structural description
	name: string?,

	-- string
	pattern: string?,
	patternName: string?,
	maxLength: number?,
	--- Extra check returning an error message (without the property prefix), or nil when valid
	check: ((value: string) -> string?)?,

	-- number
	integer: boolean?,
	min: number?,

	-- literal
	value: any,

	-- enum
	values: { string }?,

	-- array length
	minItems: number?,
	maxItems: number?,

	-- array / map element, map key pattern and check
	of: Schema?,
	keyPattern: string?,
	keyPatternName: string?,
	--- Extra check of a map key returning an error message (without the property prefix), or nil when valid
	keyCheck: ((key: string) -> string?)?,

	-- record
	fields: { [string]: Schema }?,

	-- union
	options: { Schema }?,
}

export type StringOptions = {
	pattern: string?,
	patternName: string?,
	maxLength: number?,
	check: ((value: string) -> string?)?,
}

export type NumberOptions = {
	--- Whether the number must be whole
	integer: boolean?,
	--- The smallest value accepted
	min: number?,
}

export type ArrayOptions = {
	minItems: number?,
	maxItems: number?,
}

export type MapOptions = {
	keyPattern: string?,
	keyPatternName: string?,
	keyCheck: ((key: string) -> string?)?,
}

-- Helpers --

const function join(path: string, key: string): string
	return if path == "" then key else `{path}.{key}`
end

const function formatValue(value: unknown): string
	if type(value) == "string" then
		return `"{value}"`
	elseif type(value) == "table" then
		return "table"
	end

	return tostring(value)
end

const function sortedKeys(t: { [any]: any }): { any }
	const keys = {}
	for key in t do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)

	return keys
end

-- Constructors --

const function anyValue(): Schema
	return { kind = "any" }
end

const function string_(options: StringOptions?): Schema
	const opts: StringOptions = options or {}
	return {
		kind = "string",
		pattern = opts.pattern,
		patternName = opts.patternName,
		maxLength = opts.maxLength,
		check = opts.check,
	}
end

const function boolean_(): Schema
	return { kind = "boolean" }
end

const function number_(options: NumberOptions?): Schema
	const opts: NumberOptions = options or {}
	return { kind = "number", integer = opts.integer, min = opts.min }
end

--[[
	Accepts exactly `value`, e.g. `schema.literal(true)`.
]]
const function literal(value: string | number | boolean): Schema
	return { kind = "literal", value = value }
end

const function enum(values: { string }): Schema
	return { kind = "enum", values = values }
end

const function array(of: Schema, options: ArrayOptions?): Schema
	const opts: ArrayOptions = options or {}
	return { kind = "array", of = of, minItems = opts.minItems, maxItems = opts.maxItems }
end

const function map(of: Schema, options: MapOptions?): Schema
	const opts: MapOptions = options or {}
	return {
		kind = "map",
		of = of,
		keyPattern = opts.keyPattern,
		keyPatternName = opts.keyPatternName,
		keyCheck = opts.keyCheck,
	}
end

const function record(fields: { [string]: Schema }, name: string?): Schema
	return { kind = "record", fields = fields, name = name }
end

const function union(name: string, options: { Schema }): Schema
	return { kind = "union", name = name, options = options }
end

--[[
	Returns a copy of `s` that rejects `nil`.
]]
const function required(s: Schema): Schema
	const copy = table.clone(s)
	copy.required = true
	return copy
end

-- Description --

local describe: (s: Schema) -> string

--[[
	Describes the values `s` accepts for error messages, e.g. `"server" | "shared"` or `{ [string]: string }`.
]]
describe = function(s: Schema): string
	if s.name then
		return s.name
	end

	const kind = s.kind
	if kind == "literal" then
		return formatValue(s.value)
	elseif kind == "enum" then
		const quoted = {}
		for i, value in s.values :: { string } do
			quoted[i] = `"{value}"`
		end
		return table.concat(quoted, " | ")
	elseif kind == "number" and s.integer then
		return "integer"
	elseif kind == "array" then
		return `\{ {describe(s.of :: Schema)} }`
	elseif kind == "map" then
		return `\{ [string]: {describe(s.of :: Schema)} }`
	elseif kind == "record" then
		return "table"
	elseif kind == "union" then
		const parts = {}
		for i, option in s.options :: { Schema } do
			parts[i] = describe(option)
		end
		return table.concat(parts, " | ")
	end

	return kind
end

-- Checking --

local check: (path: string, value: unknown, s: Schema, errors: { string }) -> boolean

const function mismatch(path: string, value: unknown, s: Schema, errors: { string }): boolean
	table.insert(errors, `Property "{path}" expected to be {describe(s)}, got {formatValue(value)}`)
	return false
end

const function checkString(path: string, value: string, s: Schema, errors: { string }): boolean
	if s.pattern and not string.match(value, s.pattern) then
		table.insert(errors, `Property "{path}" expected to match pattern {s.patternName or s.pattern}, got "{value}"`)
		return false
	end

	if s.maxLength and #value > s.maxLength then
		table.insert(errors, `Property "{path}" must be at most {s.maxLength} characters, got {#value}`)
		return false
	end

	if s.check then
		const message = s.check(value)
		if message then
			table.insert(errors, `Property "{path}" {message}`)
			return false
		end
	end

	return true
end

const function checkNumber(path: string, value: number, s: Schema, errors: { string }): boolean
	if s.integer and value // 1 ~= value then
		table.insert(errors, `Property "{path}" expected to be an integer, got {value}`)
		return false
	end

	if s.min and value < s.min then
		table.insert(errors, `Property "{path}" must be at least {s.min}, got {value}`)
		return false
	end

	return true
end

const function checkArray(path: string, value: { [any]: any }, s: Schema, errors: { string }): boolean
	local ok = true
	const length = #value
	for key in value do
		if type(key) ~= "number" or key < 1 or key > length or key // 1 ~= key then
			table.insert(errors, `Property "{path}" expected to be an array, got key {formatValue(key)}`)
			return false
		end
	end

	if s.minItems and length < s.minItems then
		table.insert(errors, `Property "{path}" must have at least {s.minItems} item(s), got {length}`)
		return false
	end

	if s.maxItems and length > s.maxItems then
		table.insert(errors, `Property "{path}" must have at most {s.maxItems} item(s), got {length}`)
		return false
	end

	for i = 1, length do
		if not check(`{path}[{i}]`, value[i], s.of :: Schema, errors) then
			ok = false
		end
	end

	return ok
end

const function checkMap(path: string, value: { [any]: any }, s: Schema, errors: { string }): boolean
	local ok = true
	for _, key in sortedKeys(value) do
		if type(key) ~= "string" then
			table.insert(errors, `Property "{path}" expected string keys, got key {formatValue(key)}`)
			ok = false
			continue
		end

		if s.keyPattern and not string.match(key, s.keyPattern) then
			table.insert(
				errors,
				`Property "{path}" key expected to match pattern {s.keyPatternName or s.keyPattern}, got "{key}"`
			)
			ok = false
			continue
		end

		const keyMessage = if s.keyCheck then s.keyCheck(key) else nil
		if keyMessage then
			table.insert(errors, `Property "{path}" key "{key}" {keyMessage}`)
			ok = false
			continue
		end

		if not check(join(path, key), value[key], s.of :: Schema, errors) then
			ok = false
		end
	end

	return ok
end

const function checkRecord(path: string, value: { [any]: any }, s: Schema, errors: { string }): boolean
	local ok = true
	const fields = s.fields :: { [string]: Schema }

	for _, key in sortedKeys(value) do
		if type(key) ~= "string" or fields[key] == nil then
			const owner = if path == "" then "the manifest" else `"{path}"`
			table.insert(errors, `Property "{join(path, tostring(key))}" is not a known property of {owner}`)
			ok = false
		end
	end

	for _, key in sortedKeys(fields) do
		if not check(join(path, key), value[key], fields[key], errors) then
			ok = false
		end
	end

	return ok
end

--[[
	Whether `value` is a non-empty table whose keys are exactly 1..n.
]]
const function looksLikeArray(value: { [any]: any }): boolean
	const length = #value
	if length == 0 then
		return false
	end

	local count = 0
	for _ in value do
		count += 1
	end

	return count == length
end

--[[
	Accepts `value` if any option matches. Otherwise reports one mismatch, followed by the errors of the table option
	of the same shape (an array, or a record) that came closest.
]]
const function checkUnion(path: string, value: unknown, s: Schema, errors: { string }): boolean
	const tableKind = if type(value) ~= "table"
		then nil
		elseif looksLikeArray(value :: { [any]: any }) then "array"
		else "record"

	local closest: { string }? = nil
	for _, option in s.options :: { Schema } do
		const optionErrors: { string } = {}
		if check(path, value, option, optionErrors) then
			return true
		end

		-- Remember the table form that came closest, its errors explain the mismatch best
		if option.kind == tableKind then
			if closest == nil or #optionErrors < #closest then
				closest = optionErrors
			end
		end
	end

	mismatch(path, value, s, errors)
	if closest then
		for _, message in closest do
			table.insert(errors, `  closest match: {message}`)
		end
	end

	return false
end

--[[
	Checks `value` against `s`, appending a message to `errors` for every problem found.

	@param path Dot path of `value`, used in messages. Use "" for the root table.
	@return Whether `value` is valid.
]]
check = function(path: string, value: unknown, s: Schema, errors: { string }): boolean
	if value == nil then
		if s.required then
			table.insert(errors, `Property "{path}" is required`)
			return false
		end
		return true
	end

	const kind = s.kind
	if kind == "any" then
		return true
	elseif kind == "literal" then
		return if value == s.value then true else mismatch(path, value, s, errors)
	elseif kind == "string" then
		return if type(value) == "string" then checkString(path, value, s, errors) else mismatch(path, value, s, errors)
	elseif kind == "boolean" then
		return if type(value) == kind then true else mismatch(path, value, s, errors)
	elseif kind == "number" then
		return if type(value) == "number" then checkNumber(path, value, s, errors) else mismatch(path, value, s, errors)
	elseif kind == "enum" then
		const valid = type(value) == "string" and table.find(s.values :: { string }, value) ~= nil
		return if valid then true else mismatch(path, value, s, errors)
	elseif kind == "union" then
		return checkUnion(path, value, s, errors)
	end

	-- Table kinds
	if type(value) ~= "table" then
		return mismatch(path, value, s, errors)
	end

	const t = value :: { [any]: any }
	if kind == "array" then
		return checkArray(path, t, s, errors)
	elseif kind == "map" then
		return checkMap(path, t, s, errors)
	end

	return checkRecord(path, t, s, errors)
end

return table.freeze({
	any = anyValue,
	string = string_,
	boolean = boolean_,
	number = number_,
	literal = literal,
	enum = enum,
	array = array,
	map = map,
	record = record,
	union = union,
	required = required,
	describe = describe,
	check = check,
})
