--[[
	Registry of package manager backends.

	Module layout:
	* `types.luau`: the `Backend` interface.
	* `shared.luau`: helpers shared by backends.
	* `wally.luau`, `pesde.luau`, `ember.luau`, `forest.luau`: one backend per manager.

	Adding a manager means adding its backend file, an entry here, its id to `MANAGERS` in `src/core/types.luau`, and
	its schema and resolve rules in `src/core/`.
]]

const Types = require("@self/types")

-- Constants --
const BACKENDS = table.freeze({
	wally = require("@self/wally"),
	pesde = require("@self/pesde"),
	ember = require("@self/ember"),
	forest = require("@self/forest"),
} :: { [Types.ManagerId]: Types.Backend })

-- Functions --

--[[
	Returns the backend for a manager.
]]
const function get(id: Types.ManagerId): Types.Backend
	return BACKENDS[id]
end

return table.freeze({
	BACKENDS = BACKENDS,
	get = get,
})
