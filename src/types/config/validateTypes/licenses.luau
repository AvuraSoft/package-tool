--[[
	Known SPDX license identifiers, offered as autocomplete suggestions. Any string is accepted.

	Runtime copy: `src/core/licenses.luau`. Keep both in sync.
]]

export type License =
	string
	-- Permissive
	| "MIT"
	| "Apache-2.0"
	| "BSD-2-Clause"
	| "BSD-3-Clause"
	| "0BSD"
	| "ISC"
	| "CC0-1.0"
	| "Unlicense"
	| "WTFPL"
	-- Weak copyleft
	| "MPL-2.0"
	| "LGPL-2.1-only"
	| "LGPL-2.1-or-later"
	| "LGPL-3.0-only"
	| "LGPL-3.0-or-later"
	| "EPL-2.0"
	-- Strong copyleft
	| "GPL-2.0-only"
	| "GPL-2.0-or-later"
	| "GPL-3.0-only"
	| "GPL-3.0-or-later"
	| "AGPL-3.0-only"
	| "AGPL-3.0-or-later"
	-- Special
	| "UNLICENSED"
	| "NOASSERTION"

return nil
