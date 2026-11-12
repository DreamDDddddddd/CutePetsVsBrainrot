--!strict
-- SH-12/13 + HUD field/text checks. Run: lune run tests/shield_hud.luau
local constants = require("../src/ReplicatedStorage/Shared/Constants")
local ShieldHud = require("../src/ReplicatedStorage/Shared/ShieldHud")

local function eq(a: any, b: any, m: string)
	if a ~= b then
		error(m .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end
local function has(lines: { string }, needle: string): boolean
	for _, l in lines do
		if string.find(l, needle, 1, true) then
			return true
		end
	end
	return false
end

-- reduce 0.25
do
	local s = ShieldHud.buildState({ shieldReduce = 0.25 }, constants, {})
	eq(s.reducePct, 25, "pct")
	eq(s.reduceActive, true, "active")
	eq(s.visible, true, "visible")
	eq(s.iconId, "shield_default", "icon")
	eq(has(ShieldHud.formatLines(s), "减伤 25%"), true, "reduce line")
end
-- reduce 0 -> hidden; invuln-only -> visible
do
	eq(ShieldHud.buildState({ shieldReduce = 0 }, constants, {}).visible, false, "hidden")
	local s = ShieldHud.buildState(
		{ shieldReduce = 0, hasInvulnPet = true, invulnLeft = 0, invulnCd = 0 },
		constants,
		{}
	)
	eq(s.visible, true, "invuln only visible")
end
-- cover 15 + 25
do
	local squad = { { pet_id = "pet_05" }, { pet_id = "pet_01" } }
	local s = ShieldHud.buildState({ shieldReduce = 0.25 }, constants, squad)
	eq(s.reducePct, 25, "not 40")
	local act, cov = 0, 0
	for _, e in s.entries do
		if e.coverState == "active" then
			act += 1
			eq(e.reducePct, 25, "active@25")
		elseif e.coverState == "covered" then
			cov += 1
			eq(e.reducePct, 15, "covered@15")
		end
	end
	eq(act, 1, "one active")
	eq(cov, 1, "one covered")
	eq(s.reduceSourceId, "pet_01", "source")
	local lines = ShieldHud.formatLines(s)
	eq(has(lines, "生效"), true, "生效")
	eq(has(lines, "被覆盖"), true, "被覆盖")
	eq(has(lines, "40"), false, "no 40")
	-- HUD-06: remove the high pet -> 15 becomes active
	local s2 = ShieldHud.buildState({ shieldReduce = 0.15 }, constants, { { pet_id = "pet_05" } })
	eq(s2.entries[1].coverState, "active", "promoted")
end
-- invuln states
do
	local s = ShieldHud.buildState({ hasInvulnPet = true, invulnLeft = 1.4, invulnCd = 20 }, constants, {})
	eq(s.invulnActive, true, "inv active")
	eq(has(ShieldHud.formatLines(s), "无敌 1.4s"), true, "无敌 1.4s")
	s = ShieldHud.buildState({ hasInvulnPet = true, invulnLeft = 0, invulnCd = 12 }, constants, {})
	eq(has(ShieldHud.formatLines(s), "无敌CD 12s"), true, "cd")
	s = ShieldHud.buildState({ hasInvulnPet = true, invulnLeft = 0, invulnCd = 0 }, constants, {})
	eq(has(ShieldHud.formatLines(s), "无敌就绪"), true, "ready")
end
-- lowFx keeps text
do
	local s = ShieldHud.buildState({ shieldReduce = 0.15, hasInvulnPet = true, invulnCd = 5 }, constants, {}, true)
	eq(s.lowFx, true, "lowFx")
	eq(#ShieldHud.formatLines(s) >= 2, true, "text stays")
	ShieldHud.setLowFx(true)
	eq(ShieldHud.buildState({ shieldReduce = 0.25 }, constants, {}).lowFx, true, "module flag")
	ShieldHud.setLowFx(false)
end
-- trust combat value even with no shield pets in squad
do
	local s = ShieldHud.buildState({ shieldReduce = 0.25 }, constants, { { pet_id = "pet_02" } })
	eq(s.reducePct, 25, "trusted")
	eq(s.activeCount, 1, "activeCount")
end
-- no-op outside Roblox
eq(ShieldHud.applyToGui({}, ShieldHud.buildState({}, constants, {})), nil, "applyToGui noop")
print("PASS shield_hud")
