--[[
	Glob matching with the rules of Rust's `globset` crate in its default configuration, which Wally uses for its
	`include` and `exclude` lists.

	* `*` and `**` both match any run of characters, including `/` (so `src/*` matches `src/a/b.luau`).
	* `**/` at the start or after a `/` also matches no directories (`**/x` matches `x`).
	* `?` matches one character, `[abc]`/`[a-z]` a character class (`[!...]` or `[^...]` negated), and `{a,b}` either
	  alternative.
	* Paths use `/` and are matched whole, relative to the project directory.

	Example:
	```luau
	print(glob.matches("src/*", "src/util/init.luau")) -- true
	print(glob.matches("*.toml", "wally.toml")) -- true
	```
]]

--!optimize 2

-- Types --
type Token =
	| { kind: "literal", char: string }
	-- `*` or `**`
	| { kind: "any" }
	-- `**/` at the start of a segment
	| { kind: "anyDirectories" }
	-- `?`
	| { kind: "one" }
	| { kind: "class", negated: boolean, ranges: { { string } } }

-- Functions --

--[[
	Expands every `{a,b}` group in `pattern`, returning each alternative. An unclosed `{` is literal.
]]
const function expandBraces(pattern: string): { string }
	const open = string.find(pattern, "{", 1, true)
	if not open then
		return { pattern }
	end

	local depth = 0
	local partStart = open + 1
	const parts: { string } = {}
	for i = open, #pattern do
		const c = string.sub(pattern, i, i)
		if c == "{" then
			depth += 1
		elseif c == "}" then
			depth -= 1
			if depth == 0 then
				table.insert(parts, string.sub(pattern, partStart, i - 1))
				const prefix, suffix = string.sub(pattern, 1, open - 1), string.sub(pattern, i + 1)
				const out: { string } = {}
				for _, part in parts do
					const expanded = expandBraces(prefix .. part .. suffix)
					table.move(expanded, 1, #expanded, #out + 1, out)
				end
				return out
			end
		elseif c == "," and depth == 1 then
			table.insert(parts, string.sub(pattern, partStart, i - 1))
			partStart = i + 1
		end
	end

	return { pattern }
end

--[[
	Parses a character class body (between `[` and `]`) into ranges, e.g. "a-z_" into { { "a", "z" }, { "_", "_" } }.
]]
const function parseClass(body: string): { { string } }
	const ranges: { { string } } = {}
	local i = 1
	while i <= #body do
		const c = string.sub(body, i, i)
		if string.sub(body, i + 1, i + 1) == "-" and i + 2 <= #body then
			table.insert(ranges, { c, string.sub(body, i + 2, i + 2) })
			i += 3
		else
			table.insert(ranges, { c, c })
			i += 1
		end
	end

	return ranges
end

--[[
	Splits a brace-free glob into tokens.
]]
const function tokenize(pattern: string): { Token }
	const tokens: { Token } = {}
	local i = 1
	while i <= #pattern do
		const c = string.sub(pattern, i, i)
		const atSegmentStart = i == 1 or string.sub(pattern, i - 1, i - 1) == "/"

		if atSegmentStart and string.sub(pattern, i, i + 2) == "**/" then
			table.insert(tokens, { kind = "anyDirectories" } :: Token)
			i += 3
		elseif c == "*" then
			table.insert(tokens, { kind = "any" } :: Token)
			while string.sub(pattern, i, i) == "*" do
				i += 1
			end
		elseif c == "?" then
			table.insert(tokens, { kind = "one" } :: Token)
			i += 1
		elseif c == "[" and string.find(pattern, "]", i + 2, true) then
			-- A `]` right after `[` (or `[!`) is part of the class
			local bodyStart = i + 1
			const negated = string.match(string.sub(pattern, bodyStart, bodyStart), "[!%^]") ~= nil
			if negated then
				bodyStart += 1
			end
			const close = string.find(pattern, "]", bodyStart + 1, true) :: number
			table.insert(
				tokens,
				{
					kind = "class",
					negated = negated,
					ranges = parseClass(string.sub(pattern, bodyStart, close - 1)),
				} :: Token
			)
			i = close + 1
		else
			table.insert(tokens, { kind = "literal", char = c } :: Token)
			i += 1
		end
	end

	return tokens
end

const function inClass(token: { negated: boolean, ranges: { { string } } }, char: string): boolean
	local found = false
	for _, range in token.ranges do
		if char >= range[1] and char <= range[2] then
			found = true
			break
		end
	end

	return found ~= token.negated
end

--[[
	Matches `tokens` against the whole of `path`, backtracking over wildcards. Failed positions are cached, so
	patterns with several wildcards don't backtrack exponentially.
]]
const function matchTokens(tokens: { Token }, path: string): boolean
	const failed: { [number]: true } = {}
	const width = #path + 2

	local step: (ti: number, pi: number) -> boolean
	step = function(ti: number, pi: number): boolean
		const key = ti * width + pi
		if failed[key] then
			return false
		end

		local ok = false
		const token = tokens[ti]
		if token == nil then
			ok = pi > #path
		elseif token.kind == "any" then
			for next = pi, #path + 1 do
				if step(ti + 1, next) then
					ok = true
					break
				end
			end
		elseif token.kind == "anyDirectories" then
			-- No directories, or any run of characters ending in '/'
			ok = step(ti + 1, pi)
			if not ok then
				for next = pi, #path do
					if string.sub(path, next, next) == "/" and step(ti + 1, next + 1) then
						ok = true
						break
					end
				end
			end
		elseif pi <= #path then
			const char = string.sub(path, pi, pi)
			const charMatches = if token.kind == "one"
				then true
				elseif token.kind == "literal" then token.char == char
				else inClass(token, char)
			ok = charMatches and step(ti + 1, pi + 1)
		end

		if not ok then
			failed[key] = true
		end
		return ok
	end

	return step(1, 1)
end

--[[
	Returns whether `path` matches the glob `pattern`.
]]
const function matches(pattern: string, path: string): boolean
	for _, expanded in expandBraces(pattern) do
		if matchTokens(tokenize(expanded), path) then
			return true
		end
	end

	return false
end

--[[
	Returns whether `path` matches any of `patterns`.
]]
const function matchesAny(patterns: { string }?, path: string): boolean
	for _, pattern in patterns or {} do
		if matches(pattern, path) then
			return true
		end
	end

	return false
end

return table.freeze({
	matches = matches,
	matchesAny = matchesAny,
})
