--!strict
-- M1 PvE guard egg + incubator loop. Run: lune run tests/m1_pve_guard_egg.luau
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local Incubator = require("../src/ReplicatedStorage/Shared/Incubator")
local StateView = require("../src/ReplicatedStorage/Shared/StateView")
local S = require("../src/Server/StealService")
local flagsOn = require("../src/ReplicatedStorage/Config/FeatureFlags")

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end

local consts = { STARTER_COINS = 10, STARTER_TOKENS = 5 }
local function newProfile(): any
	local p: any = Factory.new(consts)
	p.flags.unlock_steal_pve = true -- M3: nest interactions need the placeholder unlock
	return p
end
local on = { MVP_STEAL_PVE = true, MVP_INCUBATOR = true }
local off = { MVP_STEAL_PVE = false, MVP_INCUBATOR = true }
local nearNest = { x = S.NEST_POS.x + 2, z = S.NEST_POS.z }
local inPen = { x = S.PEN_POS.x, z = S.PEN_POS.z }
local function ctx(extra: any): any
	local c: any = { flags = on, now = 100, pos = nearNest, inCombat = false, userId = 1 }
	for k, v in extra or {} do
		c[k] = if v == false and k == "pos" then nil else v -- pos=false means "server has no position"
	end
	return c
end

check("flag MVP_STEAL_PVE exists and on", flagsOn.MVP_STEAL_PVE == true)
check("flag MVP_INCUBATOR kept", flagsOn.MVP_INCUBATOR == true)
check("PVP flag exists and defaults off (M2)", flagsOn.MVP_STEAL_PVP == false)

-- steal
local w = S.newWorld()
local p = newProfile()
local ok = S.steal(w, p, ctx(nil))
check("steal ok writes carrying_egg", ok and p.carrying_egg ~= nil and p.carrying_egg.egg_id == "egg_starter")
check(
	"nest emptied + respawn timer 10~20s",
	not w.nest.has_egg and w.nest.respawn_at - 100 >= 10 and w.nest.respawn_at - 100 <= 20
)
local ok2, why2 = S.steal(w, p, ctx(nil))
check("already carrying rejected", not ok2 and why2 == "already_carrying")
local p2 = newProfile()
local ok3, why3 = S.steal(w, p2, ctx({ userId = 2 }))
check("empty nest rejected, no egg", not ok3 and why3 == "nest_empty" and p2.carrying_egg == nil)
local ok4 = S.steal(w, p2, ctx({ now = 100 + S.NEST_RESPAWN + 1, userId = 2 }))
check("nest refills after timer", ok4 and p2.carrying_egg ~= nil)
local w2 = S.newWorld()
local p3 = newProfile()
local ok5, why5 = S.steal(w2, p3, ctx({ pos = { x = 0, z = 0 } }))
check("too far rejected", not ok5 and why5 == "too_far" and p3.carrying_egg == nil and w2.nest.has_egg)
local ok6, why6 = S.steal(w2, p3, ctx({ pos = false }))
check("no server position rejected", not ok6 and why6 == "too_far")
-- client cannot inject carrying through any argument
check("steal ignores extra fields", select(1, S.steal(S.newWorld(), newProfile(), ctx({ carrying_egg = "x" }))) == true)

-- combat / flag
local w3 = S.newWorld()
local p4 = newProfile()
local okc, whyc = S.steal(w3, p4, ctx({ inCombat = true }))
check("combat steal rejected", not okc and whyc == "in_combat" and w3.nest.has_egg and p4.carrying_egg == nil)
local okf, whyf = S.steal(w3, p4, ctx({ flags = off }))
check("PVE off: no steal", not okf and whyf == "steal_disabled" and w3.nest.has_egg)
check(
	"nestVisible flag/combat",
	S.nestVisible(on, false, p4) and not S.nestVisible(on, true, p4) and not S.nestVisible(off, false, p4)
)
local sv = S.view(w3, p4, off, false, 1)
check("view hides nest when PVE off", sv.visible == false and sv.nestHasEgg == false)
sv = S.view(w3, p4, on, true, 1)
check(
	"view hides nest in combat; back in IdleHang",
	sv.visible == false and S.view(w3, p4, on, false, 1).visible == true
)

-- guard chase / drop
local wc = S.newWorld()
local pc = newProfile()
S.steal(wc, pc, ctx({ now = 0 }))
local far = { x = S.NEST_POS.x + 30, z = S.NEST_POS.z }
local carriers: any = { { userId = 1, profile = pc, pos = far, inCombat = false } }
local dropped = S.guardStep(wc, carriers, 0.1, 1)
check("guard far from carrier: no drop", #dropped == 0 and pc.carrying_egg ~= nil)
local moved = wc.guard.x > S.NEST_POS.x
check("guard chases carrier", moved)
-- guard catches: place carrier on top of guard
carriers[1].pos = { x = wc.guard.x, z = wc.guard.z }
dropped = S.guardStep(wc, carriers, 0.1, 2)
check("caught -> server drops egg", #dropped == 1 and pc.carrying_egg == nil and wc.ground ~= nil)
check("guard resets to nest after catch", wc.guard.x == S.NEST_POS.x)
-- no one carrying: guard never drops anything
local wn = S.newWorld()
local pn = newProfile()
check(
	"non-carrier never dropped",
	#S.guardStep(wn, { { userId = 1, profile = pn, pos = nearNest, inCombat = false } }, 0.1, 1) == 0
)
-- combat carrier ignored
local wcb = S.newWorld()
local pcb = newProfile()
S.steal(wcb, pcb, ctx({ now = 0 }))
check(
	"combat carrier not caught",
	#S.guardStep(
				wcb,
				{ { userId = 1, profile = pcb, pos = { x = wcb.guard.x, z = wcb.guard.z }, inCombat = true } },
				0.1,
				1
			)
			== 0
		and pcb.carrying_egg ~= nil
)
-- a client claiming "guard caught me" has no entry point: dropEgg needs carrying and free ground only
check("dropEgg without carry no-op", S.dropEgg(S.newWorld(), 1, newProfile(), nearNest, 0) == false)

-- pickup authority
local g = wc.ground
local farPick = S.pickup(wc, pc, ctx({ pos = { x = g.x + 50, z = g.z }, now = 3 }))
check("far pickup rejected (forged claim)", not farPick and pc.carrying_egg == nil and wc.ground ~= nil)
local okOther, whyOther = S.pickup(wc, newProfile(), ctx({ pos = { x = g.x, z = g.z }, now = 3, userId = 99 }))
check("other player can't take it", not okOther and whyOther == "not_yours" and wc.ground ~= nil)
local okNoPos = S.pickup(wc, pc, ctx({ pos = false, now = 3 }))
check("no server pos -> no pickup", not okNoPos)
local okCombatPick = S.pickup(wc, pc, ctx({ pos = { x = g.x, z = g.z }, now = 3, inCombat = true }))
check("combat pickup rejected", not okCombatPick)
local okPick = S.pickup(wc, pc, ctx({ pos = { x = g.x + 1, z = g.z }, now = 3 }))
check("near pickup gives ownership", okPick and pc.carrying_egg ~= nil and wc.ground == nil)
local okAgain, whyAgain = S.pickup(wc, pc, ctx({ pos = { x = g.x, z = g.z }, now = 3 }))
check("no double pickup", not okAgain and whyAgain == "no_ground_egg")

-- ground TTL returns to nest
local wt = S.newWorld()
local pt = newProfile()
S.steal(wt, pt, ctx({ now = 0 }))
S.dropEgg(wt, 1, pt, far, 5)
S.tickWorld(wt, 5 + S.GROUND_TTL - 1)
check("ground egg stays before TTL", wt.ground ~= nil)
S.tickWorld(wt, 5 + S.GROUND_TTL)
check("ground egg returns to nest after 30s", wt.ground == nil and wt.nest.has_egg)

-- incubate carried
local pi = newProfile()
pi.carrying_egg = { egg_id = "egg_starter", stolen_at = 0 }
local okPenFar, whyPenFar = S.incubateCarried(pi, 1, { now = 1000, pos = far, inCombat = false })
check("outside pen rejected, egg kept", not okPenFar and whyPenFar == "not_in_pen" and pi.carrying_egg ~= nil)
local okI = S.incubateCarried(pi, 1, { now = 1000, pos = inPen, inCombat = false })
check(
	"in pen -> slot, carrying consumed",
	okI and pi.carrying_egg == nil and pi.incubator.slots[1].ready_at == 1000 + Incubator.HATCH_SECONDS
)
local okNo, whyNo = S.incubateCarried(pi, 2, { now = 1000, pos = inPen, inCombat = false })
check("no carry rejected", not okNo and whyNo == "no_carry" and pi.incubator.slots[2] == nil)
-- full slots: egg not swallowed
pi.carrying_egg = { egg_id = "egg_starter", stolen_at = 0 }
S.incubateCarried(pi, 2, { now = 1000, pos = inPen, inCombat = false })
pi.carrying_egg = { egg_id = "egg_starter", stolen_at = 0 }
local okFull, whyFull = S.incubateCarried(pi, 1, { now = 1000, pos = inPen, inCombat = false })
check("busy slot rejected, egg still carried", not okFull and whyFull == "slot_busy" and pi.carrying_egg ~= nil)
local okBad = S.incubateCarried(pi, 3, { now = 1000, pos = inPen, inCombat = false })
check("bad slot rejected, egg still carried", not okBad and pi.carrying_egg ~= nil)
-- PVE off: carried egg still incubatable (RG-03)
check(
	"PVE off does not block incubating a held egg",
	select(1, S.incubateCarried(newProfile(), 1, { now = 1, pos = inPen })) == false
) -- no carry -> reject only for that reason
local ph = newProfile()
ph.carrying_egg = { egg_id = "egg_starter", stolen_at = 0 }
check("held egg incubates (no flag read)", select(1, S.incubateCarried(ph, 1, { now = 1, pos = inPen })) == true)

-- claim: coins + pet + clear; early/duplicate rejected
local coins0 = pi.coins
local okE, whyE = Incubator.claim(pi, 1, 1000 + 5)
check(
	"early claim rejected, untouched",
	not okE and whyE == "not_ready" and pi.coins == coins0 and pi.incubator.slots[1] ~= nil
)
local okCl, _, pet = Incubator.claim(pi, 1, 1000 + Incubator.HATCH_SECONDS)
check(
	"claim gives pet + coins + clears slot",
	okCl and pet ~= nil and pi.coins == coins0 + Incubator.CLAIM_COINS and pi.incubator.slots[1] == nil
)
local petsN = #pi.pets
local okD = Incubator.claim(pi, 1, 99999)
check("duplicate claim pays nothing", not okD and #pi.pets == petsN and pi.coins == coins0 + Incubator.CLAIM_COINS)
local view = Incubator.view(pi, 1000 + 10)
check(
	"view: slot2 incubating readyIn>0, slot1 empty",
	view.slots[1].state == "empty" and view.slots[2].state == "incubating" and view.slots[2].readyIn > 0
)
check("view: ready flag", Incubator.view(pi, 5000).slots[2].state == "ready")

-- rate limit: no double effect
local t = 0
local cds = S.newCooldowns(function()
	return t
end)
local function lim(action: string): boolean
	return S.limited({ cooldowns = cds, userId = 1 }, action)
end
local wr = S.newWorld()
local pr = newProfile()
local steals = 0
for _ = 1, 10 do
	if lim("steal") then
		if S.steal(wr, pr, ctx(nil)) then
			steals += 1
		end
	end
	t += 0.05
end
check("10 rapid steal clicks -> one effect", steals == 1)
local claims, puts = 0, 0
local pq = newProfile()
for _ = 1, 10 do
	pq.carrying_egg = pq.carrying_egg or { egg_id = "egg_starter", stolen_at = 0 }
	if lim("incubate") and S.incubateCarried(pq, 1, { now = 1, pos = inPen }) then
		puts += 1
	end
	t += 0.02
end
check("rapid incubate -> one slot filled", puts == 1 and pq.incubator.slots[1] ~= nil)
t += 1
local pl = newProfile()
Incubator.incubate(pl, 1, "egg_starter", 0)
for _ = 1, 10 do
	if lim("claim") and Incubator.claim(pl, 1, 1000) then
		claims += 1
	end
	t += 0.01
end
check("rapid claim -> one pet", claims == 1 and #pl.pets == 1)
local pk = 0
t += 1
for _ = 1, 10 do
	if lim("pickup") then
		pk += 1
	end
	t += 0.02
end
check("pickup limited", pk == 1)

-- carry slowdown
check(
	"carry slowdown",
	S.speedMult(newProfile()) == 1 and S.speedMult(pi) < 1 and S.speedMult({ carrying_egg = {} }) < 1
)

-- StateView exposure (incubator + guard nest) and INC off path
local function stub(): any
	return nil
end
local function cfg(name: string): any
	return require("../src/ReplicatedStorage/Config/" .. name)
end
local bundle: any = {
	constants = require("../src/ReplicatedStorage/Shared/Constants"),
	pets = cfg("Pets"),
	qualities = cfg("Qualities"),
	elements = cfg("Elements"),
	flags = table.clone(flagsOn),
	materials = cfg("Materials"),
	gems = cfg("Gems"),
	fusions = cfg("Fusions"),
	eggPools = cfg("EggPools"),
	sizeTiers = cfg("SizeTiers"),
	products = cfg("Products"),
	combine = cfg("PetCombine"),
}
local ok_sv = true
if ok_sv then
	local prof = Factory.new(bundle.constants)
	prof.flags.unlock_steal_pve = true
	Incubator.incubate(prof, 1, "egg_starter", 100)
	prof.carrying_egg = { egg_id = "egg_starter", stolen_at = 0 }
	local v = StateView.build(
		prof,
		bundle,
		nil,
		false,
		{ now = 110, nest = S.view(S.newWorld(), prof, bundle.flags, false, 1) }
	)
	check(
		"StateView exposes incubator slots/countdown",
		v.incubator ~= nil
			and #v.incubator.slots == 2
			and v.incubator.slots[1].readyIn == 50
			and v.incubator.slots[2].state == "empty"
	)
	check("StateView exposes carryingEgg + guardNest", v.carryingEgg == true and v.guardNest.visible == true)
	local flags2 = table.clone(bundle.flags)
	flags2.MVP_INCUBATOR = false
	flags2.MVP_STEAL_PVE = false
	local b2 = table.clone(bundle)
	b2.flags = flags2
	local v2 = StateView.build(prof, b2, nil, false, { now = 110, nest = S.view(S.newWorld(), prof, flags2, false, 1) })
	check("INC off: view says incubator disabled", v2.incubator.enabled == false)
	check("PVE off: view hides nest", v2.guardNest.visible == false)
else
	check("ConfigBundle loadable in lune (skipped: " .. tostring(bundle) .. ")", true)
end
stub()

-- INC off keeps old HatchEgg path: EggService.hatch has no incubator dependency
local EggService = require("../src/Server/EggService")
check("HatchEgg path (EggService.hatch) exists independent of MVP_INCUBATOR", type(EggService.hatch) == "function")
local src = (require("@lune/fs") :: any).readFile("src/Server/EggService.lua")
check("EggService does not read MVP_INCUBATOR", string.find(src, "MVP_INCUBATOR", 1, true) == nil)
local net = (require("@lune/fs") :: any).readFile("src/Server/Net.lua")
check(
	"HatchEgg handler not gated by incubator flag",
	string.find(net:match("remotes%.HatchEgg%.OnServerEvent.-remotes%.LevelPet") or "", "MVP_INCUBATOR", 1, true) == nil
)
check(
	"Net wires StealGuardEgg + PickupGroundEgg",
	string.find(net, "remotes.StealGuardEgg", 1, true) ~= nil
		and string.find(net, "remotes.PickupGroundEgg", 1, true) ~= nil
)
local gns = (require("@lune/fs") :: any).readFile("src/Server/GuardNestService.lua")
local low = string.lower(gns)
local banned = false
for _, w in { "%f[%a]sae%f[%A]", "%f[%a]bat%f[%A]", "bear", "trap", "corridor", "skin" } do
	if string.find(low, w) then
		banned = true
	end
end
check("greybox: no SaE/bat/bear-trap/skin names in nest service", not banned)
check("PVE off -> nest service creates nothing", string.find(gns, "MVP_STEAL_PVE ~= true", 1, true) ~= nil)

if failed > 0 then
	error(failed .. " checks failed")
end
print("m1 pve guard egg ok")
