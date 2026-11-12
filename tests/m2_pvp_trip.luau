--!strict
-- M2 trip-and-drop + Kids switch. Run: lune run tests/m2_pvp_trip.luau
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local S = require("../src/Server/StealService")
local P = require("../src/Server/PvpService")
local flagsDefault = require("../src/ReplicatedStorage/Config/FeatureFlags")

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end

local consts = { STARTER_COINS = 10, STARTER_TOKENS = 5 }
local on: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = false, MVP_INCUBATOR = true }
local outside = { x = 40, z = 30 }
local near = { x = 42, z = 30 }
local inPen = { x = S.PEN_POS.x, z = S.PEN_POS.z }

local function player(optin: boolean, carry: boolean): any
	local p: any = Factory.new(consts)
	p.flags = { pvp_allow_be_stolen = optin, pvp_participate = optin, unlock_steal_pve = true }
	if carry then
		p.carrying_egg = { egg_id = S.EGG_ID, stolen_at = 0 }
	end
	return p
end
local function ctx(extra: any?): any
	local c: any = { flags = on, now = 100, attackerId = 1, targetId = 2, attackerPos = near, targetPos = outside }
	for k, v in extra or {} do
		c[k] = v
	end
	return c
end
local function try(extra: any?, mutate: ((any, any, any) -> ())?): (boolean, string, any, any, any)
	local st, w, a, t = P.newState(), S.newWorld(), player(true, false), player(true, true)
	if mutate then
		mutate(st, a, t)
	end
	local ok, why = P.trip(st, w, a, t, ctx(extra))
	return ok, why, st, w, t
end

-- flags
check("default MVP_STEAL_PVP false", flagsDefault.MVP_STEAL_PVP == false)
check("default KIDS_MODE false", flagsDefault.KIDS_MODE == false)
check("return window flag off (SE-24 not built)", flagsDefault.MVP_PVP_RETURN_WINDOW == false)
local ok0, why0 = try({ flags = flagsDefault })
check("default flags: trip refused", not ok0 and why0 == "pvp_disabled")
local okK, whyK = try({ flags = { MVP_STEAL_PVP = true, KIDS_MODE = true } })
check("global Kids on forces PVP off", not okK and whyK == "pvp_disabled")
local okK2, whyK2 = try(nil, function(_, a)
	a.flags.kids_mode = true
end)
check("profile kids_mode (attacker) refuses", not okK2 and whyK2 == "pvp_disabled")
local okK3, whyK3 = try(nil, function(_, _, t)
	t.flags.kids_mode = true
end)
check("profile kids_mode (target) refuses", not okK3 and whyK3 == "pvp_disabled")
check("Kids hides PVP view", P.view(
	P.newState(),
	on,
	(function()
		local p = player(true, false)
		p.flags.kids_mode = true
		return p
	end)(),
	1,
	0,
	false
).enabled == false)
check("flag off hides PVP view", P.view(P.newState(), flagsDefault, player(true, false), 1, 0, false).enabled == false)
local pk = player(false, false)
pk.flags.kids_mode = true
local setOk, setWhy = P.setOptIn(on, pk, "participate", true)
check("Kids cannot opt in", not setOk and setWhy == "pvp_disabled" and pk.flags.pvp_participate ~= true)
local pf = player(false, false)
check("opt-in defaults false", pf.flags.pvp_participate == false and pf.flags.pvp_allow_be_stolen == false)
check(
	"fresh profile has no opt-in",
	(function()
		local p: any = Factory.new(consts)
		return p.flags == nil or p.flags.pvp_participate ~= true
	end)()
)
check(
	"setOptIn works when live",
	select(1, P.setOptIn(on, pf, "participate", true)) and pf.flags.pvp_participate == true
)
check("setOptIn rejects non-boolean", not select(1, P.setOptIn(on, pf, "participate", "yes")))

-- opt-in
local okA, whyA = try(nil, function(_, a)
	a.flags.pvp_participate = false
end)
check("attacker not participating refused", not okA and whyA == "not_opted_in")
local okB, whyB = try(nil, function(_, _, t)
	t.flags.pvp_allow_be_stolen = false
end)
check("target not allowing refused", not okB and whyB == "not_opted_in")

-- success path
local hp0 = 100
local ok1, why1, st1, w1, t1 = try()
check("trip succeeds when everything is on", ok1 and why1 == "ok")
check(
	"target dropped egg to ground",
	t1.carrying_egg == nil and w1.ground ~= nil and w1.ground.owner == 2 and w1.ground.anyone == true
)
check("attacker cooldown set", (st1.cd_until[1] or 0) > 100)

-- safe zone
local okS, whyS = try({ targetPos = inPen, attackerPos = inPen })
check("safe zone: trip void", not okS and whyS == "safe_zone")
check("inSafeZone inside/outside", P.inSafeZone(inPen) and not P.inSafeZone(outside))
check("no server pos counts as safe", P.inSafeZone(nil))

-- state gates
local okC, whyC = try({ attackerCombat = true })
check("attacker in Combat refused", not okC and whyC == "in_combat")
local okC2, whyC2 = try({ targetCombat = true })
check("target in Combat refused", not okC2 and whyC2 == "in_combat")
local okR, whyR = try({ targetPos = { x = 80, z = 80 } })
check("out of range refused", not okR and whyR == "too_far")
local okP, whyP = try(nil, function(st)
	P.onIncubate(st, 2, 100)
end)
check("incubate protection voids trip", not okP and whyP == "protected")
local okP2 = try({ now = 100 + P.PROTECT_SECS + 1 }, function(st)
	P.onIncubate(st, 2, 100)
end)
check("protection ends", okP2)
local okI, whyI = try(nil, function(st)
	st.immune_until[2] = 104
end)
check("short immunity refuses", not okI and whyI == "target_immune")
local okCd, whyCd = try(nil, function(st)
	st.cd_until[1] = 105
end)
check("attacker cooldown refuses", not okCd and whyCd == "trip_cooldown")
local okSelf, whySelf = try({ targetId = 1 })
check("self trip refused", not okSelf and whySelf == "bad_request")

-- slot egg / claimed pet cannot be taken
local okSlot, whySlot, _, _, tSlot = try(nil, function(_, _, t)
	t.carrying_egg = nil
	t.incubator = { { egg_id = S.EGG_ID, ready_at = 999 } }
end)
check(
	"egg in incubator slot not takeable",
	not okSlot and whySlot == "target_not_carrying" and tSlot.incubator[1] ~= nil
)
local okPet, whyPet, _, wPet, tPet = try(nil, function(_, _, t)
	t.carrying_egg = nil
	t.pets = { { id = "pet1" } }
end)
check(
	"claimed pet not takeable",
	not okPet and whyPet == "target_not_carrying" and #tPet.pets == 1 and wPet.ground == nil
)

-- cooldown + immunity timeline, coins/hp untouched
do
	local st, w, a, t = P.newState(), S.newWorld(), player(true, false), player(true, true)
	t.hp = hp0
	t.coins = 77
	local before = t.coins
	P.trip(st, w, a, t, ctx())
	check("trip never touches hp/coins", t.hp == hp0 and t.coins == before)
	-- pickup by third person (anyone) vs guard drop (owner only)
	local third = player(true, false)
	local okG, whyG =
		S.pickup(w, third, { now = 101, pos = outside, inCombat = false, userId = 3, canGrabForeign = true })
	check("trip-dropped egg can be picked by a third player", okG and third.carrying_egg ~= nil, whyG)
	local w2 = S.newWorld()
	local g = player(true, true)
	S.dropEgg(w2, 2, g, outside, 100)
	local okX, whyX = S.pickup(
		w2,
		player(true, false),
		{ now = 101, pos = outside, inCombat = false, userId = 3, canGrabForeign = true }
	)
	check("guard-dropped egg stays owner-only", not okX and whyX == "not_yours")
	-- non-participating player cannot grab foreign
	local w3 = S.newWorld()
	local t3 = player(true, true)
	P.trip(P.newState(), w3, player(true, false), t3, ctx())
	local okF = S.pickup(
		w3,
		player(false, false),
		{ now = 101, pos = outside, inCombat = false, userId = 3, canGrabForeign = false }
	)
	check("non-participant cannot grab foreign egg", not okF)
	-- immunity starts when victim picks up again
	local st2, w4, a2, t4 = P.newState(), S.newWorld(), player(true, false), player(true, true)
	P.trip(st2, w4, a2, t4, ctx())
	local _, _, ground = S.pickup(w4, t4, { now = 102, pos = outside, inCombat = false, userId = 2 })
	P.onPickup(st2, 2, ground, 102)
	check("victim pickup starts immunity", (st2.immune_until[2] or 0) == 102 + P.IMMUNE_SECS)
	local stranger = player(true, false)
	P.onPickup(st2, 3, ground, 102)
	check("stranger pickup gives no immunity", st2.immune_until[3] == nil)
	local okAgain, whyAgain = P.trip(st2, w4, player(true, false), t4, ctx({ attackerId = 5, now = 103 }))
	check("re-trip blocked during immunity", not okAgain and whyAgain == "target_immune")
	local _ = stranger
end

-- PvE steal still works with PVP off
do
	local w, p = S.newWorld(), player(false, false)
	local ok = S.steal(w, p, {
		flags = flagsDefault,
		now = 100,
		pos = { x = S.NEST_POS.x + 2, z = S.NEST_POS.z },
		inCombat = false,
		userId = 1,
	})
	check("PvE steal works with PVP off", ok)
end

-- wording: no banned words in sources that surface text or remote names
local banned = { "Bat", "球棒", "Bear Trap", "BearTrap", "捕兽夹", "杀掉", "虐杀", "永久夺走" }
local function read(path: string): string
	local fs = require("@lune/fs")
	return fs.readFile(path)
end
for _, path in
	{
		"src/Server/PvpService.lua",
		"src/Server/Net.lua",
		"src/Client/Lobby.client.lua",
		"src/Server/GuardNestService.lua",
		"default.project.json",
	}
do
	local src = read(path)
	local hit = nil
	for _, w in banned do
		local from = 1
		while true do
			local i = string.find(src, w, from, true)
			if i == nil then
				break
			end
			-- "Bat" must be a whole word to avoid matching e.g. Batch
			local after = string.sub(src, i + #w, i + #w)
			if w ~= "Bat" or not string.match(after, "%l") then
				hit = w
				break
			end
			from = i + 1
		end
	end
	check("no banned words in " .. path, hit == nil)
end

if failed > 0 then
	print(failed .. " FAILED")
	error("m2_pvp_trip failed")
end
print("m2_pvp_trip ok")
