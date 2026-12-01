--[[
	ANSI escape sequences for terminal colors, text styles (SGR) and cursor control (CSI).

	Example:
	```luau
	print(ansiFormat.colorForeground("done", "Green"))
	print(ansiFormat.bold("important"))
	```
]]

-- Helpers --

const function esc(text: string): string
	return "\x1b[" .. text
end

--[[
	Wraps `text`, which starts with its SGR parameters, in an escape and resets with `terminator` (default `0m`).
]]
const function escClosed(text: string, terminator: string?): string
	return `\x1b[{text}\x1b[{terminator or "0m"}`
end

const function rgb3(text: string, r: number, g: number, b: number): string
	return `{r // 1};{g // 1};{b // 1}m{text}`
end

const function isIntInRange(n: number, min: number, max: number): boolean
	return n >= min and n <= max and n // 1 == n
end

-- Module --
const ansiFormat = {}

-- Coloring
const FG_COLOR_NAME_MAP = {
	Black = "30m",
	Red = "31m",
	Green = "32m",
	Yellow = "33m",
	Blue = "34m",
	Magenta = "35m",
	Cyan = "36m",
	White = "37m",
	Default = "39m",
	["Bright Black"] = "90m",
	["Bright Red"] = "91m",
	["Bright Green"] = "92m",
	["Bright Yellow"] = "93m",
	["Bright Blue"] = "94m",
	["Bright Magenta"] = "95m",
	["Bright Cyan"] = "96m",
	["Bright White"] = "97m",
}

const BG_COLOR_NAME_MAP = {
	Black = "40m",
	Red = "41m",
	Green = "42m",
	Yellow = "43m",
	Blue = "44m",
	Magenta = "45m",
	Cyan = "46m",
	White = "47m",
	Default = "49m",
	["Bright Black"] = "100m",
	["Bright Red"] = "101m",
	["Bright Green"] = "102m",
	["Bright Yellow"] = "103m",
	["Bright Blue"] = "104m",
	["Bright Magenta"] = "105m",
	["Bright Cyan"] = "106m",
	["Bright White"] = "107m",
}

--[[
	Returns the SGR parameter for a color name or code, falling back to the default color.
]]
const function resolveColor(
	color: string | number,
	map: typeof(FG_COLOR_NAME_MAP) | typeof(BG_COLOR_NAME_MAP),
	min: number,
	max: number
): string
	if type(color) == "string" then
		return map[color] or map.Default
	elseif type(color) == "number" and isIntInRange(color, min, max) then
		return `{color}m`
	end

	return map.Default
end

function ansiFormat.colorForeground(text: string, color: keyof<typeof(FG_COLOR_NAME_MAP)> | string | number): string
	return escClosed(resolveColor(color, FG_COLOR_NAME_MAP, 30, 37) .. text, "39m")
end

function ansiFormat.colorBackground(text: string, color: keyof<typeof(BG_COLOR_NAME_MAP)> | string | number): string
	return escClosed(resolveColor(color, BG_COLOR_NAME_MAP, 40, 47) .. text, "49m")
end

const function resolveColor256(color: number): string
	return if isIntInRange(color, 0, 255) then color .. "m" else "7m"
end

function ansiFormat.colorForeground256(text: string, color: number): string
	return escClosed("38;5;" .. resolveColor256(color) .. text, "39m")
end

function ansiFormat.colorBackground256(text: string, color: number): string
	return escClosed("48;5;" .. resolveColor256(color) .. text, "49m")
end

function ansiFormat.colorForegroundRGB(text: string, r: number, g: number, b: number): string
	return escClosed("38;2;" .. rgb3(text, r, g, b), "39m")
end

function ansiFormat.colorBackgroundRGB(text: string, r: number, g: number, b: number): string
	return escClosed("48;2;" .. rgb3(text, r, g, b), "49m")
end

-- Other SGR

function ansiFormat.bold(text: string): string
	return escClosed("1m" .. text, "22m")
end

function ansiFormat.faint(text: string): string
	return escClosed("2m" .. text, "22m")
end

function ansiFormat.italic(text: string): string
	return escClosed("3m" .. text, "23m")
end

function ansiFormat.underline(text: string): string
	return escClosed("4m" .. text, "24m")
end

function ansiFormat.reverseColor(text: string): string
	return escClosed("7m" .. text, "27m")
end

function ansiFormat.conceal(text: string): string
	return escClosed("8m" .. text, "28m")
end

function ansiFormat.strike(text: string): string
	return escClosed("9m" .. text, "29m")
end

function ansiFormat.altFont(font: number, text: string): string
	const resolvedFont = if isIntInRange(font, 11, 19) then font .. "m" else "10m"

	return escClosed(resolvedFont .. text, "10m")
end

function ansiFormat.doubleUnderline(text: string): string
	return escClosed("21m" .. text, "24m")
end

function ansiFormat.overline(text: string): string
	return escClosed("53m" .. text, "55m")
end

-- CSI commands

function ansiFormat.cursorUp(n: number?): string
	return esc((n or 1) .. "A")
end

function ansiFormat.cursorDown(n: number?): string
	return esc((n or 1) .. "B")
end

function ansiFormat.cursorForward(n: number?): string
	return esc((n or 1) .. "C")
end

function ansiFormat.cursorBack(n: number?): string
	return esc((n or 1) .. "D")
end

function ansiFormat.cursorNextLine(n: number?): string
	return esc((n or 1) .. "E")
end

function ansiFormat.cursorPrevLine(n: number?): string
	return esc((n or 1) .. "F")
end

function ansiFormat.cursorHorizontalAbs(n: number?): string
	return esc((n or 1) .. "G")
end

function ansiFormat.cursorPosition(row: number?, column: number?): string
	return esc(`{row or 1};{column or 1}H`)
end

function ansiFormat.cursorPositionXY(x: number?, y: number?): string
	return esc(`{y or 1};{x or 1}H`)
end

const ERASE_MAP = {
	FromCursor = 0,
	ToCursor = 1,
	All = 2,
}

--[[
	Returns the erase mode for a name or a code up to `max`, falling back to 0 (from the cursor).
]]
const function resolveErase(n: number | string?, max: number): string
	if type(n) == "string" then
		return tostring(ERASE_MAP[n] or 0)
	elseif type(n) == "number" and isIntInRange(n, 0, max) then
		return tostring(n)
	end

	return "0"
end

function ansiFormat.eraseDisplay(n: number | keyof<typeof(ERASE_MAP)>?): string
	return esc(resolveErase(n, 3) .. "J")
end

function ansiFormat.eraseLine(n: number | keyof<typeof(ERASE_MAP)>?): string
	return esc(resolveErase(n, 2) .. "K")
end

function ansiFormat.scrollUp(n: number?): string
	return esc((n or 1) .. "S")
end

function ansiFormat.scrollDown(n: number?): string
	return esc((n or 1) .. "T")
end

return ansiFormat
