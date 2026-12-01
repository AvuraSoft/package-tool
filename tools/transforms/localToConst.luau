--[[
	`lute transform` migration: rewrites `local` declarations that are never reassigned as `const`.

	Usage, from the repository root:
		lute transform tools/transforms/localToConst.luau src tests --dry-run   -- preview the changes
		lute transform tools/transforms/localToConst.luau src tests             -- apply them in place

	It can also be required as a library: `localToConst(parseResult)` returns the replacements, and
	`convertSource(source)` returns the rewritten source and the number of declarations converted.

	A `local x = ...` or `local function f` becomes `const` when none of its names is ever assigned again. Names
	are resolved by the parser (each reference points at the binding it refers to), so shadowing, scoping and
	upvalues captured by closures are handled exactly. Assignments are `=`, compound assignments (`+=` etc.) and
	`function name()` statements, which assign to `name` when it is a local.

	Declarations are left as `local` when `const` would be invalid: there is no initializer, or there are fewer
	values than names and the last value is not a call or `...` (which would fill the remaining names).
	Code inside comments and strings is never touched.
]]

const syntax = require("@std/syntax")
const printer = require("@std/syntax/printer")
const query = require("@std/syntax/query")
const transformTypes = require("@std/commands/transform/types")

type Replacements = { [syntax.CstNode]: string | { content: string, preserveTrivia: boolean? } }
type Declaration = syntax.CstStatLocal | syntax.CstStatLocalFunction

-- True when `expr` can produce any number of values (a trailing call or `...` fills all remaining names)
const function isMultiValue(expr: syntax.CstExpr): boolean
	return expr.tag == "call" or expr.tag == "vararg"
end

-- Whether `stat` has a value for every name, which `const` requires
const function initializesAll(stat: syntax.CstStatLocal): boolean
	if stat.equals == nil then
		return false
	end
	const nameCount, valueCount = #stat.variables, #stat.values
	return valueCount >= nameCount or (valueCount > 0 and isMultiValue(stat.values[valueCount]))
end

--[[
	Returns replacements that turn the `local` keyword of every eligible declaration into `const`, and how many
	declarations they cover.
]]
const function localToConst(parseResult: syntax.CstParseResult): (Replacements, number)
	const reassigned: { [syntax.CstLocal]: boolean } = {}
	const declarations: { Declaration } = {}

	const function markTarget(target: syntax.CstExpr)
		if target.tag == "local" then
			reassigned[(target :: syntax.CstExprLocal)["local"]] = true
		end
	end

	-- One walk collects both the declarations and every local that is assigned to
	query.findAllFromRoot(parseResult, function(node: syntax.CstNode): boolean?
		if node.kind ~= "stat" then
			return nil
		end
		const stat = node :: syntax.CstStat
		if stat.tag == "assign" then
			for _, target in (stat :: syntax.CstStatAssign).variables do
				markTarget(target)
			end
		elseif stat.tag == "compoundassign" then
			markTarget((stat :: syntax.CstStatCompoundAssign).variable)
		elseif stat.tag == "function" then
			markTarget((stat :: syntax.CstStatFunction).name)
		elseif stat.tag == "local" or stat.tag == "localfunction" then
			table.insert(declarations, stat :: Declaration)
		end
		return nil
	end)

	const replacements: Replacements = {}
	local count = 0
	for _, decl in declarations do
		local eligible
		local keyword: syntax.CstNode
		if decl.tag == "localfunction" then
			--[[
				`const function` and `export function` share this node with `local function`, so check the modifier
				(Lute 1.0.1 nightly 20261120 replaced `localKeyword` with `modifierKeyword` here).
			]]
			const stat = decl :: syntax.CstStatLocalFunction
			keyword = stat.modifierKeyword
			eligible = stat.modifierKeyword.text == "local" and not reassigned[stat.name]
		else
			const stat = decl :: syntax.CstStatLocal
			keyword = stat.localKeyword
			eligible = initializesAll(stat)
			for _, binding in stat.variables do
				if reassigned[binding] then
					eligible = false
					break
				end
			end
		end
		if eligible then
			-- Replacing just the keyword token keeps its surrounding whitespace and comments
			replacements[keyword] = "const"
			count += 1
		end
	end

	return replacements, count
end

--[[
	Rewrites `source`, returning the new source and the number of declarations converted.
	Errors if `source` doesn't parse.
]]
const function convertSource(source: string): (string, number)
	const parseResult = syntax.parse(source)
	const replacements, count = localToConst(parseResult)
	if count == 0 then
		return source, 0
	end
	return printer.printFile(parseResult, replacements), count
end

const function transform(ctx: transformTypes.Context): Replacements
	return (localToConst(ctx.parseresult))
end

return table.freeze({
	transform = transform,
	localToConst = localToConst,
	convertSource = convertSource,
})
