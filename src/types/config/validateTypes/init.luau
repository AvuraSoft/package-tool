--[[
	Type functions that validate manifest properties at edit time, reporting problems as type errors.

	Each `Validate*` type reads a property of the manifest by its dot path and returns its type unchanged, so it can be
	unioned into a field's type.
]]

-- Imports --
const licenses = require("@self/licenses")
const literals = require("@self/literals")
const semver = require("@self/semver")

--[[
	Reports a type error unless `input` is a subtype of `toBe`.
]]
type function expect(property: unknown, input: type, toBe: type): boolean
	if not input:issubtypeof(toBe) then
		print(`Property {property} expected to be '{toBe}', got '{input}' instead`)
		return false
	end

	return true
end

type softIndex<T, U> = rawget<T, U>

--[[
	Indexes `ty` by a dot path such as "pesde.target.environment", stopping at the first missing key (`nil`).
]]
type function fnSoftIndexPath(ty: type, keyPath: type): type
	const keyValue = keyPath:value() :: string
	const parts = string.split(keyValue, ".")

	local result: type = ty
	for _, key in parts do
		result = softIndex(result, types.singleton(key))
		if result.tag == "nil" then
			break
		end
	end

	return result
end

export type softIndexPath<T, U> = fnSoftIndexPath<T, U>

type function fnValidateStringPattern(property: type, str: type, pattern: type, patternName: type): type
	-- `any` is the documented opt-out
	if str.tag == "any" or str.tag == "unknown" then
		return str
	end

	const patternOptional = types.singleton(nil):issubtypeof(pattern)
	const strNil = str.tag == "nil"
	if patternOptional and strNil then
		return str
	end

	if not expect(property, str, types.string) then
		return str
	end

	if str.tag ~= "singleton" then
		print(`Property {property} expected to be string literal, got {str.tag} instead.`)
		return str
	end

	const strValue = str:value()
	if type(strValue) ~= "string" then
		print(`Property {property} expected to be string literal, got {type(strValue)} literal instead.`)
		return str
	end

	const function matchPatternLiteral(component: type): boolean
		const tag = component.tag
		if tag == "nil" then
			return strNil
		end
		if tag ~= "singleton" then
			print(`Cannot match non-string literal in argument pattern: {component}`)
			return false
		end

		const pattern = component:value()
		if type(pattern) ~= "string" then
			print(`Cannot match non-string literal in argument pattern: {component}`)
			return false
		end

		return string.match(strValue, pattern) ~= nil
	end

	const function matchPatternType(pattern: type): boolean
		const tag = pattern.tag
		if tag == "union" then
			for _, comp in pattern:components() do
				if matchPatternType(comp) then
					return true
				end
			end

			return false
		elseif tag == "intersection" then
			for _, comp in pattern:components() do
				if not matchPatternType(comp) then
					return false
				end
			end

			return true
		else
			return matchPatternLiteral(pattern)
		end
	end

	if not matchPatternType(pattern) then
		print(`Property {property} expected to match pattern {patternName or pattern}, got {str} instead.`)
	end

	return str
end

--[[
	String property pattern match validation.

	Raises a type error if the value of `Property` in `Manifest` does not match the string `Pattern`
	(Luau `string.match`).
	Returns the value of `Property` in `Manifest`.
]]
export type ValidateStringPattern<Manifest, Property, Pattern, PatternName = unknown> = fnValidateStringPattern<
	Property,
	softIndexPath<Manifest, Property>,
	Pattern,
	PatternName
>

type validateVersionMain<Version> = semver.validateVersion<Version>

type function fnValidateVersion(property: type, semver: type, optional: type): type
	if semver.tag == "any" or semver.tag == "unknown" or (semver.tag == "nil" and optional:value()) then
		return semver
	end

	if not expect(property, semver, types.string) then
		return semver
	end

	return validateVersionMain(semver)
end

--[[
	SemVer 2.0.0 property validation.

	Raises a type error if the value of `Property` in `Manifest` is not a valid SemVer 2.0.0 version string.
	Returns the value of `Property` in `Manifest`.
]]
export type ValidateVersion<Manifest, Property = "version", Optional = false> = fnValidateVersion<
	Property,
	softIndexPath<Manifest, Property>,
	Optional
>

--[[
	Structural check of `input` against `shape`, appending messages for every mismatch to `errors`.

	Unlike `issubtypeof`, a table missing an optional property is accepted (the property reads as `nil`), unknown
	properties are reported, and nested mismatches are reported with their full property path.
]]
type function checkShape(path: string, input: type, shape: type, errors: { string }): boolean
	const inputTag, shapeTag = input.tag, shape.tag
	if shapeTag == "any" or shapeTag == "unknown" or inputTag == "any" then
		return true
	end

	const function mismatch(): boolean
		table.insert(errors, `Property "{path}" expected to be '{shape}', got '{input}' instead`)
		return false
	end

	-- Scalars that already fit need no structural walk
	if inputTag ~= "table" and inputTag ~= "union" and input:issubtypeof(shape) then
		return true
	end

	-- Contextually typed inputs can arrive as unions (e.g. `string?`), every member must fit
	if inputTag == "union" then
		for _, component in input:components() do
			if not checkShape(path, component, shape, {}) then
				return mismatch()
			end
		end

		return true
	end

	if shapeTag == "union" then
		if inputTag == "nil" then
			return if types.singleton(nil):issubtypeof(shape) then true else mismatch()
		end

		-- Accept the first component that matches cleanly
		const tableComponents: { type } = {}
		for _, component in shape:components() do
			if checkShape(path, input, component, {}) then
				return true
			end
			if component.tag == "table" then
				table.insert(tableComponents, component)
			end
		end

		-- A single candidate table (e.g. `Target?`) gives precise nested errors
		if inputTag == "table" and #tableComponents == 1 then
			return checkShape(path, input, tableComponents[1], errors)
		end

		return mismatch()
	end

	if shapeTag == "table" and inputTag == "table" then
		local ok = true
		const shapeIndexer = shape:readindexer()

		-- Declared properties, missing ones read as nil
		for key, rw in shape:properties() do
			const expected = (rw.read or rw.write) :: type
			const actual = input:readproperty(key) or types.singleton(nil)
			if not checkShape(`{path}.{key:value()}`, actual, expected, errors) then
				ok = false
			end
		end

		-- Properties not declared by the shape must fit its indexer, if any
		for key, rw in input:properties() do
			if shape:readproperty(key) ~= nil then
				continue
			end

			const keyName = `{path}.{key:value()}`
			if not shapeIndexer then
				table.insert(errors, `Property "{keyName}" is not a known property of "{path}"`)
				ok = false
			elseif not key:issubtypeof(shapeIndexer.index) then
				table.insert(errors, `Property "{keyName}" key expected to be '{shapeIndexer.index}'`)
				ok = false
			elseif not checkShape(keyName, (rw.read or rw.write) :: type, shapeIndexer.result, errors) then
				ok = false
			end
		end

		-- Arrays and maps typed by an indexer on the input side
		-- Only for inputs without properties, a contextually typed literal can carry both
		const inputIndexer = if next(input:properties()) == nil then input:readindexer() else nil
		if inputIndexer then
			if not shapeIndexer then
				return mismatch()
			elseif not inputIndexer.index:issubtypeof(shapeIndexer.index) then
				return mismatch()
			elseif not checkShape(`{path}[]`, inputIndexer.result, shapeIndexer.result, errors) then
				ok = false
			end
		end

		return ok
	end

	return if input:issubtypeof(shape) then true else mismatch()
end

type function fnValidateBasic(property: type, input: type, toBe: type): type
	const errors: { string } = {}
	checkShape(property:value() :: string, input, toBe, errors)
	if #errors > 0 then
		print(table.concat(errors, "\n"))
	end

	return input
end

--[[
	Structural property validation.

	Raises a type error if the value of `Property` in `Manifest` does not structurally match `ToBe`. Optional table
	properties may be omitted, unknown table properties are reported, and nested errors name the full property path.
	Returns the value of `Property` in `Manifest`.
]]
export type ValidateBasic<Manifest, Property, ToBe> = fnValidateBasic<Property, softIndexPath<Manifest, Property>, ToBe>

--[[
	Returns the dot path of the table containing `path`, or "" at the root.
]]
type function fnParentPath(path: type): type
	const parent = string.match(path:value() :: string, "^(.*)%.[^%.]+$")
	return types.singleton(parent or "")
end

type function fnValidateRequired(property: type, input: type, toBe: type, parent: type): type
	-- Required only once the containing section exists
	if input.tag == "nil" and parent.tag == "nil" then
		return input
	end

	return fnValidateBasic(property, input, toBe)
end

--[[
	Required property of an optional section.

	Like `ValidateBasic`, but `nil` is only accepted while the table containing `Property` is absent, e.g.
	`forest.platform` is required once `forest` is defined.
	Returns the value of `Property` in `Manifest`.
]]
export type ValidateRequired<Manifest, Property, ToBe> = fnValidateRequired<
	Property,
	softIndexPath<Manifest, Property>,
	ToBe,
	softIndexPath<Manifest, fnParentPath<Property>>
>

type function fnExclusive(property: type, value: type, withProperty: type, withValue: type): type
	const valueTag = value.tag
	if valueTag == "any" or valueTag == "unknown" or valueTag == "nil" then
		return value
	end

	const withValueTag = withValue.tag
	if withValueTag ~= "unknown" and withValueTag ~= "nil" then
		print(`Property {property} is mutually exclusive with property {withProperty}.\n\z
		Annotate property {property} as \`any\` to silence.`)
	end

	return value
end

--[[
	Mutually exclusive properties.

	Raises a type error if `Property` is not `any`, `unknown`, or `nil`, and `WithProperty` is not `unknown`.
	Returns the value of `Property` in `Manifest`.
]]
export type Exclusive<Manifest, Property, WithProperty> = fnExclusive<
	Property,
	softIndexPath<Manifest, Property>,
	WithProperty,
	softIndexPath<Manifest, WithProperty>
>

export type LiteralString = literals.LiteralString
export type LiteralBoolean = literals.LiteralBoolean
export type License = licenses.License

return nil
