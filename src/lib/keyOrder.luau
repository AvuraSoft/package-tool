--[[
	Deterministic key order for serializers (TOML, JSON).

	Orders are given per table path: the root is "", nested tables join keys with "." (`"target.scripts"`), and a last
	segment of "*" matches any key (`"dependencies.*"` applies to every dependency specifier). Listed keys come first,
	in the listed order. Unlisted keys follow alphabetically.

	Example:
	```luau
	const order = { package = { "name", "version" } }
	const keys = keyOrder.orderedKeys({ version = 1, license = 2, name = 3 }, "package", order)
	-- keys = { "name", "version", "license" }
	```
]]

--!optimize 2

-- Types --
export type KeyOrder = { [string]: { string } }

-- Functions --

const function joinPath(path: string, key: string): string
	return if path == "" then key else `{path}.{key}`
end

--[[
	Returns the order for `path`, falling back to its parent's `*` wildcard entry.
]]
const function lookup(keyOrder: KeyOrder?, path: string): { string }?
	if not keyOrder then
		return nil
	end

	const exact = keyOrder[path]
	if exact then
		return exact
	end

	const parent = string.match(path, "^(.*)%.[^%.]+$")
	return keyOrder[if parent then `{parent}.*` else "*"]
end

--[[
	Returns the keys of `map` in serialization order.

	Errors (at level 0, with `context` as the message prefix) if a key is not a string.
]]
const function orderedKeys(map: { [any]: any }, path: string, keyOrder: KeyOrder?, context: string?): { string }
	const keys: { string } = {}
	const listed: { [string]: boolean } = {}

	const order = lookup(keyOrder, path)
	if order then
		for _, key in order do
			if map[key] ~= nil then
				table.insert(keys, key)
				listed[key] = true
			end
		end
	end

	const rest: { string } = {}
	for key in map do
		if type(key) ~= "string" then
			error(`{context or "keyOrder"}: key {tostring(key)} at "{path}" must be a string`, 0)
		end
		if not listed[key] then
			table.insert(rest, key)
		end
	end
	table.sort(rest)
	table.move(rest, 1, #rest, #keys + 1, keys)

	return keys
end

return table.freeze({
	joinPath = joinPath,
	orderedKeys = orderedKeys,
})
