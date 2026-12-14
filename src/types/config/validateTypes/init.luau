--[[
	Type functions that validate manifest properties at edit time, reporting problems as type errors.

	Each `Validate*` type reads a property of the manifest by its dot path and returns its type unchanged, so it can be
	unioned into a field's type.

	A property the manifest leaves out returns `unknown` instead of `nil`; a required one also prints its error. Since
	Luau 0.744 (luau-lsp 1.71.0), a table without a property only fits `{ read p: T }` when `T` is `unknown`, and
	`defineConfig`'s generic call doesn't treat the manifest literal as exact, so a `nil` type would reject every
	omitted field with a second, unreadable error.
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

--[[
	Matches `value` against one string literal pattern.

	The pattern helpers are top-level type functions, not locals of `fnValidateStringPattern`: in strict mode, luau-lsp
	1.71.0 (Luau 0.750) types the result of a call between two nested local functions of a type function as `...never`.
]]
type function matchPatternLiteral(value: string, component: type): boolean
	const tag = component.tag
	if tag == "nil" then
		return false
	end
	if tag ~= "singleton" then
		print(`Cannot match non-string literal in argument pattern: {component}`)
		return false
	end

	const componentPattern = component:value()
	if type(componentPattern) ~= "string" then
		print(`Cannot match non-string literal in argument pattern: {component}`)
		return false
	end

	return string.match(value, componentPattern) ~= nil
end

--[[
	Matches `value` against a pattern type: a union matches if any member does, an intersection if all do.
]]
type function matchPatternType(value: string, patternType: type): boolean
	const tag = patternType.tag
	if tag == "union" then
		for _, comp in patternType:components() do
			if matchPatternType(value, comp) then
				return true
			end
		end

		return false
	elseif tag == "intersection" then
		for _, comp in patternType:components() do
			if not matchPatternType(value, comp) then
				return false
			end
		end

		return true
	else
		return matchPatternLiteral(value, patternType)
	end
end

type function fnValidateStringPattern(property: type, str: type, pattern: type, patternName: type): type
	-- `any` is the documented opt-out
	if str.tag == "any" or str.tag == "unknown" then
		return str
	end

	const patternOptional = types.singleton(nil):issubtypeof(pattern)
	if patternOptional and str.tag == "nil" then
		return types.unknown
	end

	-- Checks one string literal, `subject` names it in messages
	const function checkString(subject: string, input: type)
		if not expect(subject, input, types.string) then
			return
		end

		if input.tag ~= "singleton" then
			print(`{subject} expected to be string literal, got {input.tag} instead.`)
			return
		end

		const value = input:value()
		if type(value) ~= "string" then
			print(`{subject} expected to be string literal, got {type(value)} literal instead.`)
			return
		end

		if not matchPatternType(value, pattern) then
			print(`{subject} expected to match pattern {patternName or pattern}, got {input} instead.`)
		end
	end

	-- Arrays of strings are checked entry by entry, a literal array arrives as `{ "a" | "b" }`
	if str.tag == "table" then
		const indexer = str:readindexer()
		if indexer == nil then
			-- Empty table
			if next(str:properties()) == nil then
				return str
			end

			print(`Property {property} expected to be an array of strings, got '{str}' instead`)
			return str
		end

		-- An empty or non-literal array keeps the contextual entry type (`string | ""`), there is nothing to check
		const entries = indexer.result
		if entries.tag == "union" then
			for _, entry in entries:components() do
				if entry == types.string then
					return str
				end
			end

			for _, entry in entries:components() do
				checkString(`Property {property} entry`, entry)
			end
		else
			checkString(`Property {property} entry`, entries)
		end

		return str
	end

	checkString(`Property {property}`, str)
	return if str.tag == "nil" then types.unknown else str
end

--[[
	String property pattern match validation.

	Raises a type error if the value of `Property` in `Manifest` does not match the string `Pattern`
	(Luau `string.match`). A union of patterns accepts a value matching any of them, an intersection one matching all.
	For an array of strings, every entry must match.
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
	if semver.tag == "any" or semver.tag == "unknown" then
		return semver
	end
	if semver.tag == "nil" and optional:value() then
		return types.unknown
	end

	if not expect(property, semver, types.string) then
		return if semver.tag == "nil" then types.unknown else semver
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
	Returns `ty` without `nil`. A property written in a table literal is never nil, but contextual typing can still give
	it an optional type (e.g. `name: string?` from an editor shape), which must not fail a required property.
]]
type function present(ty: type): type
	if ty.tag ~= "union" then
		return ty
	end

	const kept: { type } = {}
	for _, component in ty:components() do
		if component.tag ~= "nil" then
			table.insert(kept, component)
		end
	end

	return if #kept == 1 then kept[1] else types.unionof(table.unpack(kept))
end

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

		-- So does a single candidate of the input's shape, a record or an array (e.g. `Target | { Target }`)
		if inputTag == "table" then
			const inputIsRecord = next(input:properties()) ~= nil
			local sameShape: type? = nil
			local count = 0
			for _, component in tableComponents do
				if (next(component:properties()) ~= nil) == inputIsRecord then
					sameShape = component
					count += 1
				end
			end

			if count == 1 then
				return checkShape(path, input, sameShape :: type, errors)
			end

			-- Several forms (e.g. dependency specifiers): report the mismatch, then the errors of the closest form
			local closest: { string }? = nil
			for _, component in tableComponents do
				if (next(component:properties()) ~= nil) ~= inputIsRecord then
					continue
				end

				const componentErrors: { string } = {}
				checkShape(path, input, component, componentErrors)
				if closest == nil or #componentErrors < #closest then
					closest = componentErrors
				end
			end

			mismatch()
			for _, message in closest or {} do
				table.insert(errors, `  closest match: {message}`)
			end
			return false
		end

		return mismatch()
	end

	if shapeTag == "table" and inputTag == "table" then
		local ok = true
		const shapeIndexer = shape:readindexer()

		-- Declared properties, missing ones read as nil
		for key, rw in shape:properties() do
			const expected = (rw.read or rw.write) :: type
			const property = input:readproperty(key)
			const actual = if property then present(property) else types.singleton(nil)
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
			elseif not checkShape(keyName, present((rw.read or rw.write) :: type), shapeIndexer.result, errors) then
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

	return if input.tag == "nil" then types.unknown else input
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
		return types.unknown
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
	if valueTag == "any" or valueTag == "unknown" then
		return value
	end
	if valueTag == "nil" then
		return types.unknown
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

type function fnRequiresProperty(property: type, value: type, withProperty: type, withValue: type, reason: type): type
	const valueTag = value.tag
	if valueTag == "any" or valueTag == "unknown" then
		return value
	end
	if valueTag == "nil" then
		return types.unknown
	end

	if withValue.tag == "nil" then
		const reasonText = if reason.tag == "singleton" then `\n{reason:value()}` else ""
		print(`Property {property} requires property {withProperty} to be set.{reasonText}\n\z
		Annotate property {property} as \`any\` to silence.`)
	end

	return value
end

--[[
	Property that needs another property.

	Raises a type error if `Property` is not `any`, `unknown`, or `nil`, and `WithProperty` is `nil`. `Reason`, a
	string literal, is appended to the message.
	Returns the value of `Property` in `Manifest`.
]]
export type RequiresProperty<Manifest, Property, WithProperty, Reason = unknown> = fnRequiresProperty<
	Property,
	softIndexPath<Manifest, Property>,
	WithProperty,
	softIndexPath<Manifest, WithProperty>,
	Reason
>

type function fnAbsent(value: type): type
	return if value.tag == "nil" then types.unknown else types.never
end

--[[
	`unknown` while `Property` is absent from `Manifest`, `never` once it is set.

	Unioned into an optional field that has no validator (`Section? | Absent<...>`), so the field fits an omitted
	property without hiding its type from a present one: the plain type still gives table literals their contextual type.
]]
export type Absent<Manifest, Property> = fnAbsent<softIndexPath<Manifest, Property>>

export type LiteralString = literals.LiteralString
export type LiteralBoolean = literals.LiteralBoolean
export type License = licenses.License

return nil
