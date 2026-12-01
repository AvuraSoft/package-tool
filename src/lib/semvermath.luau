--[[
	Adds or subtracts one SemVer from another, component by component.

	* No wrap-around: a component that would go below 0 is an error. Wrapping 1.2.0 down to 1.1.x would need the last
	  patch released under 1.1, and pkgtool doesn't track previous versions, so it can't safely guess it.
	* Pre-release and build metadata are discarded, since adding them has no obvious meaning.
]]

-- Constants --
const MAX_SAFE = 2 ^ 53 - 1

-- Functions --

--[[
	Parses "MAJOR.MINOR.PATCH[-prerelease][+build]" into its three numbers, or nils if it is invalid.
]]
const function parse(version: string): (number?, number?, number?)
	-- Strip build metadata, then pre-release (neither is used)
	local core = string.match(version, "^([^+]*)") :: string
	core = string.match(core, "^([^%-]*)") :: string

	const majorStr, minorStr, patchStr = string.match(core, "^(%d+)%.(%d+)%.(%d+)$")
	if not majorStr then
		return nil, nil, nil
	end

	-- SemVer forbids leading zeros in numeric identifiers
	for _, part in { majorStr, minorStr, patchStr } do
		if #part > 1 and string.sub(part, 1, 1) == "0" then
			return nil, nil, nil
		end
	end

	-- Digit-only strings always convert
	const major, minor, patch = tonumber(majorStr) :: number, tonumber(minorStr) :: number, tonumber(patchStr) :: number
	if major > MAX_SAFE or minor > MAX_SAFE or patch > MAX_SAFE then
		return nil, nil, nil
	end

	return major, minor, patch
end

--[[
	Adds (`+`) or subtracts (`-`) `delta` from `version`, component by component.

	@return Whether it succeeded, and the resulting version or an error message.
]]
const function apply(version: string, delta: string, operation: "+" | "-"): (boolean, string)
	const aMajor, aMinor, aPatch = parse(version)
	if not aMajor or not aMinor or not aPatch then
		return false, `Invalid base version: "{version}"`
	end

	const bMajor, bMinor, bPatch = parse(delta)
	if not bMajor or not bMinor or not bPatch then
		return false, `Invalid delta version: "{delta}"`
	end

	const sign = if operation == "+" then 1 else -1
	const major = aMajor + sign * bMajor
	const minor = aMinor + sign * bMinor
	const patch = aPatch + sign * bPatch

	if major < 0 or minor < 0 or patch < 0 then
		return false,
			"Result has a negative component. It can't wrap around to the previous version (e.g. 1.2.0 to 1.1.x), "
				.. "since pkgtool doesn't track previous versions and can't safely guess what x was"
	end
	if major > MAX_SAFE or minor > MAX_SAFE or patch > MAX_SAFE then
		return false, "Result component is too large"
	end

	return true, string.format("%d.%d.%d", major, minor, patch)
end

--[[
	Shorthand for `apply(version, delta, "+")`.
]]
const function add(version: string, delta: string): (boolean, string)
	return apply(version, delta, "+")
end

--[[
	Shorthand for `apply(version, delta, "-")`.
]]
const function subtract(version: string, delta: string): (boolean, string)
	return apply(version, delta, "-")
end

return table.freeze({
	parse = parse,
	apply = apply,
	add = add,
	subtract = subtract,
})
