--[[
	Known SPDX license identifiers, used to warn about likely typos.

	Runtime copy of the `License` type in `src/types/config/validateTypes/licenses.luau`. Keep both in sync
	(`tests/core/licenses.test.luau` checks this).
]]

-- Constants --

-- stylua: ignore
const KNOWN: { string } = table.freeze({
	-- Permissive
	"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "0BSD", "ISC", "CC0-1.0", "Unlicense", "WTFPL",
	-- Weak copyleft
	"MPL-2.0", "LGPL-2.1-only", "LGPL-2.1-or-later", "LGPL-3.0-only", "LGPL-3.0-or-later", "EPL-2.0",
	-- Strong copyleft
	"GPL-2.0-only", "GPL-2.0-or-later", "GPL-3.0-only", "GPL-3.0-or-later", "AGPL-3.0-only", "AGPL-3.0-or-later",
	-- Special
	"UNLICENSED", "NOASSERTION",
})

const KNOWN_SET: { [string]: true } = {}
for _, id in KNOWN do
	KNOWN_SET[id] = true
end
table.freeze(KNOWN_SET)

--- SPDX expression operators, which aren't identifiers
const OPERATORS = table.freeze({ OR = true, AND = true, WITH = true } :: { [string]: true })

-- Functions --

--[[
	Returns the identifiers in an SPDX expression (e.g. "MIT OR Apache-2.0") that aren't in the known list.
	A Forest-style `SEE LICENSE IN <file>` is always accepted.
]]
const function unknownIdentifiers(expression: string): { string }
	if string.match(expression, "^SEE LICENSE IN ") then
		return {}
	end

	const unknown: { string } = {}
	for token in string.gmatch(expression, "[^%s%(%)]+") do
		if not OPERATORS[token] and not KNOWN_SET[token] then
			table.insert(unknown, token)
		end
	end

	return unknown
end

return table.freeze({
	KNOWN = KNOWN,
	unknownIdentifiers = unknownIdentifiers,
})
