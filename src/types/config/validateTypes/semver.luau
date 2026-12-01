--[[
	Edit-time SemVer 2.0.0 validation and suggestions for manifest versions.

	Runtime copy: `src/core/semver.luau`. Keep both in sync, including the error messages.
]]

type function isIdentifierEmpty(s: string, errStack: { string }): boolean
	if s == "" then
		table.insert(errStack, "* identifier is empty")
		return true
	end

	return false
end

--[[
	Checks a numeric identifier: "0", or digits without a leading zero.
]]
type function isNumericIdentifier(s: string, errStack: { string }): boolean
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
type function isIdentifierCharset(s: string, errStack: { string }): boolean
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
type function isValidPreReleaseIdentifier(s: string, errStack: { string }): boolean
	if not isIdentifierCharset(s, errStack) then
		return false
	end

	if string.match(s, "^%d+$") then
		return isNumericIdentifier(s, errStack)
	end

	return true
end

type function validateDotSeparated(
	s: string,
	validator: (identifier: string, errStack: { string }) -> boolean,
	errStack: { string }
): boolean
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

type function isSemverValid(input: string, errStack: { string }): boolean
	const major, minor, patch, rest = string.match(input, "^(%d+)%.(%d+)%.(%d+)(.-)$")
	if not major then
		table.insert(errStack, "Must have 3 numeric identifiers in the form MAJOR.MINOR.PATCH")
		return false
	end

	assert(minor and patch and rest, "unexpected missing values")

	-- Core parsing (MAJOR.MINOR.PATCH)
	-- We don't return immediately on the first fail when we can continue
	-- parsing, to provide as much info as possible in a single iteration.
	local valid = true
	local errStackSize = #errStack
	if not isNumericIdentifier(major, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed MAJOR:")
		valid = false
	end

	errStackSize = #errStack
	if not isNumericIdentifier(minor, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed MINOR:")
		valid = false
	end

	errStackSize = #errStack
	if not isNumericIdentifier(patch, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed PATCH:")
		valid = false
	end

	-- Prerelease + Build metadata parsing
	if rest == "" then
		return valid
	end

	local preRelease: string?, build: string?
	if string.sub(rest, 1, 1) == "-" then
		const plusPos = string.find(rest, "+", 1, true)
		if plusPos then
			preRelease = string.sub(rest, 2, plusPos - 1)
			build = string.sub(rest, plusPos + 1)
		else
			preRelease = string.sub(rest, 2)
		end
	elseif string.sub(rest, 1, 1) == "+" then
		build = string.sub(rest, 2)
	else
		table.insert(
			errStack,
			`Malformed identifier(s) '{rest}' after core:\n* Pre-releases must be denoted by preceding with a \z
		hyphen(-) and build metadata with a plus (+), with dot-separated identifiers immediately following the patch version.`
		)
		valid = false
	end

	errStackSize = #errStack
	if preRelease and not validateDotSeparated(preRelease, isValidPreReleaseIdentifier, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed pre-release:")
		valid = false
	end

	errStackSize = #errStack
	if build and not validateDotSeparated(build, isIdentifierCharset, errStack) then
		table.insert(errStack, errStackSize + 1, "Malformed build metadata:")
		valid = false
	end

	return valid
end

--[[
	Returns a list of suggested next versions based on a given SemVer string.

	Without a prerelease tag, suggests a patch, minor and major bump, each also with an "-rc.1" variant.
	With a prerelease tag, suggests promoting it to a full release (dropping the tag) and bumping to "N+1".
]]
type function suggestSemverMain(input: string): { string }
	type SemVer = {
		major: number,
		minor: number,
		patch: number,
		prerelease: string?,
	}

	const function parseSemVer(version: string): SemVer?
		const major, minor, patch, rest = string.match(version, "^(%d+)%.(%d+)%.(%d+)(.-)$")
		if not major then
			return nil
		end

		const prerelease = rest and string.match(rest, "^%-(.+)$")

		return {
			major = tonumber(major) :: number,
			minor = tonumber(minor) :: number,
			patch = tonumber(patch) :: number,
			prerelease = prerelease,
		}
	end

	const function formatSemVer(v: SemVer): string
		local s = string.format("%d.%d.%d", v.major, v.minor, v.patch)
		if v.prerelease then
			s ..= "-" .. v.prerelease
		end
		return s
	end

	const v = parseSemVer(input)
	if not v then
		return {}
	end

	const suggestions: { string } = {}
	if v.prerelease then
		-- Promote current prerelease to a full release.
		table.insert(
			suggestions,
			formatSemVer({
				major = v.major,
				minor = v.minor,
				patch = v.patch,
				prerelease = nil,
			})
		)

		-- If it's a prerelease, suggest the next increment.
		const rcPrefix, rcNum = string.match(v.prerelease, "^([%w%-]+%.)(%d+)$")
		if rcPrefix then
			table.insert(
				suggestions,
				formatSemVer({
					major = v.major,
					minor = v.minor,
					patch = v.patch,
					prerelease = `{rcPrefix}{tonumber(rcNum) :: number + 1}`,
				})
			)
		end
	else
		const bumps: { SemVer } = {
			{ major = v.major, minor = v.minor, patch = v.patch + 1 },
			{ major = v.major, minor = v.minor + 1, patch = 0 },
			{ major = v.major + 1, minor = 0, patch = 0 },
		}

		for _, b in bumps do
			table.insert(suggestions, formatSemVer(b))
			table.insert(
				suggestions,
				formatSemVer({
					major = b.major,
					minor = b.minor,
					patch = b.patch,
					prerelease = "rc.1",
				})
			)
		end
	end

	return suggestions
end

type function suggestVersion(from: type): type
	if from.tag ~= "singleton" then
		return from
	end

	const semverString = from:value()
	if type(semverString) ~= "string" then
		return from
	end

	const rMajor, rMinor, rPatch, rPrerelease, rBuild =
		string.match(semverString, "(%d*)%.?(%d*)%.?(%d*)(%-?[%w%.%-]*)(%+?[%w%.%-]*)")

	--[[
		Missing components become 0, a bare "-" or "+" is dropped.
	]]
	const function orZero(component: string?): string
		return if component and component ~= "" then component else "0"
	end
	const prerelease = if rPrerelease ~= "-" then rPrerelease else ""
	const build = if rBuild ~= "+" then rBuild else ""
	const rSemver = `{orZero(rMajor)}.{orZero(rMinor)}.{orZero(rPatch)}{prerelease}{build}`

	const suggestions: { type } = {}
	for i, v in suggestSemverMain(rSemver) do
		suggestions[i] = types.singleton(v)
	end

	return types.unionof(types.singleton(rSemver), table.unpack(suggestions))
end

export type function validateVersion(semver: type): type
	if semver.tag ~= "singleton" then
		print("version must be a string literal")
		return semver
	end

	const semverString = semver:value()
	if type(semverString) ~= "string" then
		print("version must be a string literal")
		return semver
	end

	const suggestion = suggestVersion(semver)
	const errStack: { string } = {}
	if not isSemverValid(semverString, errStack) then
		print(`Invalid package version:\n\z
		{table.concat(errStack, "\n")}\n\z
		Did you mean: {suggestion}`)
	end

	return types.unionof(types.string, suggestion) -- maybe someday this will show autocomplete results
end

return nil
