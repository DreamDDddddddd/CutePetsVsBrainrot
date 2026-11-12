--!strict
-- M3 lobby zone visibility (SE-25~30). Run: lune run tests/m3_lobby_vis.luau
-- Server authority is StealService.view/nestVisible; GuardNestService (Parts) is Place-only, see notes.
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local Zones = require("../src/ReplicatedStorage/Shared/LobbyZones")
local StateView = require("../src/ReplicatedStorage/Shared/StateView")
local S = require("../src/Server/StealService")
local P = require("../src/Server/PvpService")
local fs = require("@lune/fs")

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end

local consts = { STARTER_COINS = 10, STARTER_TOKENS = 5 }
local function fresh(): any
	return Factory.new(consts)
end
local pveOn: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = false, KIDS_MODE = false }
local pveOff: any = { MVP_STEAL_PVE = false, MVP_STEAL_PVP = false, KIDS_MODE = false }
local world = S.newWorld()
local near = { x = S.NEST_POS.x + 2, z = S.NEST_POS.z }

-- M3-01/02 SE-25: new account
local p = fresh()
check("default locked", p.flags.unlock_steal_pve == false and not S.unlocked(p))
local v = S.view(world, p, pveOn, false, 1)
check("M3-01 new account: Z5/Z6 not visible", v.visible == false and v.nestHasEgg == false and v.groundEgg == false)
check("M3-01 zones helper hides", not Zones.nestZonesVisible(v) and not Zones.guideVisible(v, false))
check(
	"M3-02 locked steal rejected, nest untouched",
	(function()
		local ok, why = S.steal(world, p, { flags = pveOn, now = 1, pos = near, inCombat = false, userId = 1 })
		return not ok and why == "locked" and world.nest.has_egg and p.carrying_egg == nil
	end)()
)
check("M3-01 CTA visible on new account", Zones.ctaVisible(false, nil))

-- M3-03 SE-26: unlock
S.DebugUnlockStealPve(p)
check("unlock sets flag", p.flags.unlock_steal_pve == true and S.unlocked(p))
v = S.view(world, p, pveOn, false, 1)
check("M3-03 unlocked: Z5/Z6 visible + interactable", v.visible and v.nestHasEgg and Zones.nestZonesVisible(v))
check("M3-03 one-shot guide shown", v.guide == true and Zones.guideVisible(v, false))
check("M3-03 guide never hides CTA", Zones.ctaVisible(false, nil, true))
S.dismissGuide(p)
v = S.view(world, p, pveOn, false, 1)
check("M3-03 guide skipped stays off", v.guide == false and v.visible == true and not Zones.guideVisible(v, false))
check(
	"M3-03 unlocked steal works",
	(function()
		local ok = S.steal(world, p, { flags = pveOn, now = 1, pos = near, inCombat = false, userId = 1 })
		return ok and p.carrying_egg ~= nil
	end)()
)
local pg = fresh()
S.dismissGuide(pg)
check("dismiss on locked profile is a no-op", pg.flags.steal_guide_seen == false)

-- M3-05 SE-27: CTA with drawers / guide
for _, panel in { "egg", "pets", "fuse", "more" } do
	check("M3-05 CTA visible with drawer " .. panel, Zones.ctaVisible(false, panel, true))
end
check("CTA hidden only in combat", not Zones.ctaVisible(true, nil))

-- M3-06 SE-28: bottom bar
check("M3-06 nav count <= 4", Zones.navCount() <= Zones.NAV_MAX and Zones.NAV_MAX == 4)
local navBad = false
for _, e in Zones.NAV_ITEMS do
	local id = string.lower(e[1])
	if
		string.find(id, "steal")
		or string.find(id, "nest")
		or string.find(id, "explore")
		or string.find(e[2], "偷")
		or string.find(e[2], "探险")
	then
		navBad = true
	end
end
check("M3-06 steal/explore not a resident nav item", not navBad)

-- M3-07 SE-29: Kids / PVP off no PvP keys
local pk = fresh()
S.DebugUnlockStealPve(pk)
pk.flags.pvp_participate = true
local pvpFlag: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = false }
local pvOn = P.view(P.newState(), pvpFlag, pk, 1, 0, false)
check("PVP on non-kids: keys visible", Zones.pvpKeysVisible(pvOn, false))
local pvOff = P.view(P.newState(), pveOn, pk, 1, 0, false)
check("M3-07 PVP off: no keys", not Zones.pvpKeysVisible(pvOff, false) and pvOff.canTrip == false)
local kidsGlobal: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = true }
check(
	"M3-07 Kids (global): no keys",
	not Zones.pvpKeysVisible(P.view(P.newState(), kidsGlobal, pk, 1, 0, false), false)
)
pk.flags.kids_mode = true
local pvKid = P.view(P.newState(), pvpFlag, pk, 1, 0, false)
check("M3-07 Kids (profile): no keys, no trip", not Zones.pvpKeysVisible(pvKid, false) and pvKid.canTrip == false)
check("RG3-03 Kids does not hide nest (PvE only follows unlock)", S.view(world, pk, pvpFlag, false, 1).visible == true)
check("M3-07 PVP keys hidden in combat", not Zones.pvpKeysVisible(pvOn, true))

-- M3-08/09 SE-30: Combat
local pc = fresh()
S.DebugUnlockStealPve(pc)
local vc = S.view(S.newWorld(), pc, pveOn, true, 1)
check(
	"M3-08 Combat: nest hidden, nothing interactable",
	vc.visible == false and vc.nestHasEgg == false and vc.groundEgg == false and vc.guide == false
)
check(
	"M3-08 Combat: steal rejected",
	select(2, S.steal(S.newWorld(), pc, { flags = pveOn, now = 1, pos = near, inCombat = true, userId = 1 }))
		== "in_combat"
)
check(
	"M3-08 Combat: no PvP keys / CTA gone",
	not Zones.pvpKeysVisible({ enabled = true }, true) and not Zones.ctaVisible(true, nil)
)
check("M3-09 back to IdleHang restores by unlock", S.view(S.newWorld(), pc, pveOn, false, 1).visible == true)
local pn = fresh()
check("M3-09 back to IdleHang: still hidden if locked", S.view(S.newWorld(), pn, pveOn, false, 1).visible == false)

-- M3-10 LBY-07 / RG3-04: PVE off
local po = fresh()
S.DebugUnlockStealPve(po)
po.carrying_egg = { egg_id = S.EGG_ID, stolen_at = 0 }
po.incubator.slots[1] = { egg_id = S.EGG_ID, start = 1, ready_at = 99 }
local vo = S.view(S.newWorld(), po, pveOff, false, 1)
check(
	"M3-10 PVE off hides Z5/Z6 though unlocked",
	vo.visible == false and vo.enabled == false and not Zones.nestZonesVisible(vo)
)
check("M3-10 held / slotted egg kept", po.carrying_egg ~= nil and po.incubator.slots[1] ~= nil)
check(
	"M3-10 PVE off: steal rejected",
	select(2, S.steal(S.newWorld(), po, { flags = pveOff, now = 1, pos = near, inCombat = false, userId = 1 }))
		== "steal_disabled"
)

-- nestVisible signature
check(
	"nestVisible = PVE ∧ unlock ∧ !combat",
	S.nestVisible(pveOn, false, po)
		and not S.nestVisible(pveOn, true, po)
		and not S.nestVisible(pveOff, false, po)
		and not S.nestVisible(pveOn, false, fresh())
)

-- Z7 not present / no treadmill name in shipped lobby code
local function slurp(path: string): string
	return fs.readFile(path)
end
local lobby = slurp("src/Client/Lobby.client.lua")
local guardSrc = slurp("src/Server/GuardNestService.lua")
-- LST-11 / LSA-11: Z7 never spawned; lobby facility names ban list
local bannedFacility = { "跑步机", "Treadmill", "treadmill", "Trail", "Reels", "训练垫" }
local banHit = false
for _, word in bannedFacility do
	if string.find(lobby, word, 1, true) or string.find(guardSrc, word, 1, true) then
		banHit = true
	end
end
check("LST-11 Z7 not spawned / banned facility names absent", not banHit)
check(
	"GuardNest builds lazily and destroys on hide",
	string.find(guardSrc, "destroyZones()", 1, true) ~= nil
		and string.find(guardSrc, "StealService.unlocked", 1, true) ~= nil
)
check(
	"Lobby uses shared nav list + CTA rule",
	string.find(lobby, "LobbyZones.NAV_ITEMS", 1, true) ~= nil
		and string.find(lobby, "LobbyZones.ctaVisible", 1, true) ~= nil
)

-- state plumbing
local gv = S.view(S.newWorld(), p, pveOn, false, 1)
check("view carries guide field", gv.guide ~= nil)
local _ = StateView

print(failed == 0 and "M3 LOBBY VIS: ALL PASS" or ("M3 LOBBY VIS: " .. failed .. " FAIL"))
if failed > 0 then
	error("m3_lobby_vis failed")
end
