--[[
	Runtime SemVer 2.0.0 validation and parsing.

	Value-level port of `isSemverValid` in `src/types/config/validateTypes/semver.luau` (type functions can't
	be called at runtime). Keep both in sync, including the error messages.

	Example:
	```luau
	const ok, errs = semver.validate("1.0")
	print(ok, table.concat(errs, "\n")) -- false  Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH
	print(semver.format(semver.parse("1.2.3-rc.1+build") :: semver.SemVer)) -- 1.2.3-rc.1+build
	```
]]

-- Types --
export type SemVer = {
	major: number,
	minor: number,
	patch: number,
	prerelease: string?,
	build: string?,
}

type Validator = (identifier: string, errStack: { string }) -> boolean

-- Identifier checks --

const function isIdentifierEmpty(s: string, errStack: { string }): boolean
	if s == "" then
		table.insert(errStack, "* identifier is empty")
		return true
	end

	return false
end

--[[
	Checks a numeric identifier: "0", or digits without a leading zero.
]]
const function isNumericIdentifier(s: string, errStack: { string }): boolean
	if isIdentifierEmpty(s, errStack) then
		return false
	end

	if not string.match(s, "^%d+$") then
		table.insert(errStack, `* identifier '{s}' is not a number`)
		return false
	end

	if #s > 1 and string.sub(s, 1, 1) == "0" then
		table.insert(errStack, `* identifier '{s}' has leading zeros`)
		return false
	end

	return true
end

--[[
	Checks a pre-release or build identifier is non-empty and only uses [0-9A-Za-z-].
]]
const function isIdentifierCharset(s: string, errStack: { string }): boolean
	if isIdentifierEmpty(s, errStack) then
		return false
	end

	if not string.match(s, "^[%w%-]+$") then
		table.insert(errStack, `* identifier '{s}' is not alphanumeric`)
		return false
	end

	return true
end

--[[
	Checks a pre-release identifier. Numeric ones must not have leading zeros, alphanumeric ones may.
]]
const function isValidPreReleaseIdentifier(s: string, errStack: { string }): boolean
	if not isIdentifierCharset(s, errStack) then
		return false
	end

	if string.match(s, "^%d+$") then
		return isNumericIdentifier(s, errStack)
	end

	return true
end

const function validateDotSeparated(s: string, validator: Validator, errStack: { string }): boolean
	if isIdentifierEmpty(s, errStack) then
		return false
	end

	local i = 1
	while true do
		const dotPos = string.find(s, ".", i, true)
		const piece = if dotPos then string.sub(s, i, dotPos - 1) else string.sub(s, i)
		if not validator(piece, errStack) then
			return false
		end

		if not dotPos then
			break
		end
		i = dotPos + 1
	end

	return true
end

--[[
	Splits the text after MAJOR.MINOR.PATCH into pre-release and build metadata.
	The first result is false when the text is not of the form `-pre`, `+build` or `-pre+build`.
]]
const function splitRest(rest: string): (boolean, string?, string?)
	if rest == "" then
		return true, nil, nil
	end

	const lead = string.sub(rest, 1, 1)
	if lead == "-" then
		const plusPos = string.find(rest, "+", 1, true)
		if plusPos then
			return true, string.sub(rest, 2, plusPos - 1), string.sub(rest, plusPos + 1)
		end
		return true, string.sub(rest, 2), nil
	elseif lead == "+" then
		return true, nil, string.sub(rest, 2)
	end

	return false, nil, nil
end

-- Public API --

--[[
	Validates `input` against SemVer 2.0.0.

	@return Whether the version is valid, and the error messages (empty when valid). Reports as many problems as
	possible in one pass.
]]
const function validate(input: string): (boolean, { string })
	const errStack: { string } = {}
	const major, minor, patch, rest = string.match(input, "^(%d+)%.(%d+)%.(%d+)(.-)$")
	if not major or not minor or not patch or not rest then
		table.insert(errStack, "Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH")
		return false, errStack
	end

	-- Core (MAJOR.MINOR.PATCH), continuing past failures to report everything at once
	local valid = true
	for _, part in { { "MAJOR", major }, { "MINOR", minor }, { "PATCH", patch } } do
		const errStackSize = #errStack
		if not isNumericIdentifier(part[2], errStack) then
			table.insert(errStack, errStackSize + 1, `Malformed {part[1]}:`)
			valid = false
		end
	end

	-- Pre-release and build metadata
	const restOk, preRelease, build = splitRest(rest)
	if not restOk then
		table.insert(
			errStack,
			`Malformed identifier(s) '{rest}' after core:\n* Pre-releases must be denoted by preceding with a \z
			hyphen(-) and build metadata with a plus (+), with dot-separated identifiers immediately following the \z
			patch version.`
		)
		return false, errStack
	end

	local errStackSize = #errStack
	if preRelease and not validateDotSeparated(preRelease, isValidPreReleaseIdentifier, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed pre-release:")
		valid = false
	end

	errStackSize = #errStack
	if build and not validateDotSeparated(build, isIdentifierCharset, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed build metadata:")
		valid = false
	end

	return valid, errStack
end

--[[
	Parses a SemVer 2.0.0 string.

	@return The parsed version, or nil if `input` is not valid SemVer.
]]
const function parse(input: string): SemVer?
	if not (validate(input)) then
		return nil
	end

	const major, minor, patch, rest = string.match(input, "^(%d+)%.(%d+)%.(%d+)(.-)$")
	const _, preRelease, build = splitRest(rest :: string)

	return {
		major = tonumber(major) :: number,
		minor = tonumber(minor) :: number,
		patch = tonumber(patch) :: number,
		prerelease = preRelease,
		build = build,
	}
end

--[[
	Formats a parsed version back into a SemVer string.
]]
const function format(version: SemVer): string
	local s = string.format("%d.%d.%d", version.major, version.minor, version.patch)
	if version.prerelease then
		s ..= `-{version.prerelease}`
	end
	if version.build then
		s ..= `+{version.build}`
	end

	return s
end

return table.freeze({
	validate = validate,
	parse = parse,
	format = format,
})
