--!strict
-- E-GEM-EXEC-COPY: execute card multiplier is table-driven. Run: lune run tests/gem_exec_copy
local fs = require("@lune/fs")
local GemTraits = require("../src/ReplicatedStorage/Shared/GemTraits") :: any
local gems = require("../src/ReplicatedStorage/Config/Gems") :: any

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end
local function has(s: string, sub: string): boolean
	return string.find(s, sub, 1, true) ~= nil
end

local row, traits = gems.byId.gem_execute, gems.traits
check(
	"table values unchanged",
	traits.execute_mult == 3 and traits.execute_mult_cap == 10 and row.stats.execute_mult == 3
)
local text = GemTraits.cardText(row, traits)
check(
	"exact visible sentence",
	text
		== "命中时有几率造成一记重击，伤害×3（改攻击，不改打谁）。对精英和首领无效。"
)
check("x3 shown", has(text, "伤害×3"))
check("no 翻倍", not has(text, "翻倍") and not has(row.desc, "翻倍"))
check("keeps 改攻击", has(text, "改攻击，不改打谁"))
check("keeps elite", has(text, "对精英和首领无效"))
check("display name", row.display_name == "紫晶·重击")
for _, bad in { "保证", "必出", "优先", "三倍", "{" } do
	check("no " .. bad, not has(text, bad))
end

local orig = row.stats.execute_mult
row.stats.execute_mult = 4
check("x4 follows table", has(GemTraits.cardText(row, traits), "伤害×4"))
row.stats.execute_mult = 99
local capped = GemTraits.cardText(row, traits)
check("over cap shows cap", has(capped, "伤害×10") and not has(capped, "99"))
row.stats.execute_mult = orig

check("traits unchanged after", traits.execute_mult == 3 and traits.execute_mult_cap == 10)
local waves = fs.readFile("src/ReplicatedStorage/Config/Waves.lua")
check("Waves 2339B", #waves == 2339)

if failed > 0 then
	error(failed .. " failed")
end
print("ALL PASS")
