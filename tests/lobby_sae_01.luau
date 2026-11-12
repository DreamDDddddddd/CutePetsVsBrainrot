--!strict
-- E-LOBBY-SAE-01: LST-01～13 / LSA-01～13 mechanism regression lock.
-- Run: lune run tests/lobby_sae_01.luau
-- Does NOT reopen a second nestVisible formula (M3 remains authority).
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local Zones = require("../src/ReplicatedStorage/Shared/LobbyZones")
local HudSafe = require("../src/ReplicatedStorage/Shared/HudSafe")
local FB = require("../src/ReplicatedStorage/Shared/FrontlineBoost")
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

local function slurp(path: string): string
	return fs.readFile(path)
end
local lobby = slurp("src/Client/Lobby.client.lua")
local guardSrc = slurp("src/Server/GuardNestService.lua")
local stealSrc = slurp("src/Server/StealService.lua")
local zonesSrc = slurp("src/ReplicatedStorage/Shared/LobbyZones.lua")
local boostSrc = slurp("src/ReplicatedStorage/Shared/FrontlineBoost.lua")
local hudSrc = slurp("src/ReplicatedStorage/Shared/HudSafe.lua")

---------------------------------------------------------------------------
-- LST-01 / LSA-01: nestVisible = PVE ∧ unlock ∧ ¬Combat; new account hidden
---------------------------------------------------------------------------
local pNew = fresh()
check("LST-01 default unlock_steal_pve=false", pNew.flags.unlock_steal_pve == false)
check("LST-01 nestVisible formula", S.nestVisible(
	pveOn,
	false,
	(function()
		local u = fresh()
		S.DebugUnlockStealPve(u)
		return u
	end)()
) and not S.nestVisible(
	pveOn,
	true,
	(function()
		local u = fresh()
		S.DebugUnlockStealPve(u)
		return u
	end)()
) and not S.nestVisible(
	pveOff,
	false,
	(function()
		local u = fresh()
		S.DebugUnlockStealPve(u)
		return u
	end)()
) and not S.nestVisible(pveOn, false, pNew))
local vNew = S.view(world, pNew, pveOn, false, 1)
check("LST-01 / LSA-01 new account Z5/Z6 hidden", vNew.visible == false and not Zones.nestZonesVisible(vNew))
check(
	"LST-01 no Z7 bypass in nestVisible source",
	string.find(stealSrc, "nestVisible", 1, true) ~= nil
		and not string.find(stealSrc, "Z7", 1, true)
		and string.find(stealSrc, "unlock_steal_pve", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- LST-02 / LSA-02: destroyZones whole-folder; no grey locked wall
---------------------------------------------------------------------------
check(
	"LST-02 destroyZones + lazy build",
	string.find(guardSrc, "destroyZones()", 1, true) ~= nil
		and string.find(guardSrc, "folder:Destroy()", 1, true) ~= nil
		and string.find(guardSrc, "U1: no grey locked walls", 1, true) ~= nil
)
check(
	"LST-02 PVE off install returns without building",
	string.find(guardSrc, "MVP_STEAL_PVE ~= true", 1, true) ~= nil
		and string.find(guardSrc, "nest never appears", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- LST-03 / LSA-03: DebugUnlock + skippable guide; single unlock authority
---------------------------------------------------------------------------
local pU = fresh()
S.DebugUnlockStealPve(pU)
local vU = S.view(world, pU, pveOn, false, 1)
check("LST-03 unlock shows Z5 + guide", vU.visible == true and vU.guide == true and Zones.guideVisible(vU, false))
check("LST-03 guide never hides CTA", Zones.ctaVisible(false, nil, true) == true)
S.dismissGuide(pU)
check("LST-03 dismiss guide stays unlocked", S.view(world, pU, pveOn, false, 1).guide == false and S.unlocked(pU))
check(
	"LST-03 single authority unlock_steal_pve",
	string.find(stealSrc, "DebugUnlockStealPve", 1, true) ~= nil
		and string.find(stealSrc, "profile.flags.unlock_steal_pve", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- LST-04 / LSA-04: ctaVisible; drawers/guide do not hide CTA; ZIndex CTA>drawer
---------------------------------------------------------------------------
for _, panel in { "egg", "pets", "fuse", "more" } do
	check("LST-04 CTA with drawer " .. panel, Zones.ctaVisible(false, panel, true))
end
check("LST-04 CTA hidden only in combat", not Zones.ctaVisible(true, nil))
check(
	"LST-04 startButton.ZIndex=20 > drawer.ZIndex=5",
	string.find(lobby, "startButton.ZIndex = 20", 1, true) ~= nil
		and string.find(lobby, "drawer.ZIndex = 5", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- LST-05 / LSA-05: NAV_MAX=4; steal not 5th resident
---------------------------------------------------------------------------
check(
	"LST-05 navCount <= NAV_MAX=4",
	Zones.navCount() <= Zones.NAV_MAX and Zones.NAV_MAX == 4 and Zones.navCount() == 4
)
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
check("LST-05 steal/explore not resident nav", not navBad)
check(
	"LST-05 NAV_ITEMS ids are egg/pets/fuse/more",
	Zones.NAV_ITEMS[1][1] == "egg"
		and Zones.NAV_ITEMS[2][1] == "pets"
		and Zones.NAV_ITEMS[3][1] == "fuse"
		and Zones.NAV_ITEMS[4][1] == "more"
)

---------------------------------------------------------------------------
-- LST-06 / LSA-06 / RG3-03: Kids/PVP only pvpKeys; nestVisible ignores Kids
---------------------------------------------------------------------------
local pk = fresh()
S.DebugUnlockStealPve(pk)
pk.flags.pvp_participate = true
local pvpFlag: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = false }
check("LST-06 PVP on: keys visible", Zones.pvpKeysVisible(P.view(P.newState(), pvpFlag, pk, 1, 0, false), false))
check("LST-06 PVP off: no keys", not Zones.pvpKeysVisible(P.view(P.newState(), pveOn, pk, 1, 0, false), false))
local kidsGlobal: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = true }
check("LST-06 Kids global: no keys", not Zones.pvpKeysVisible(P.view(P.newState(), kidsGlobal, pk, 1, 0, false), false))
pk.flags.kids_mode = true
check("LST-06 Kids profile: no keys", not Zones.pvpKeysVisible(P.view(P.newState(), pvpFlag, pk, 1, 0, false), false))
check("LST-06 / RG3-03 Kids does NOT hide unlocked Z5", S.view(world, pk, pvpFlag, false, 1).visible == true)
check(
	"LST-06 nestVisible source has no Kids/KIDS_MODE gate",
	not string.find(stealSrc, "KIDS_MODE", 1, true)
		or (
						-- allow mentioning Kids only outside nestVisible body; formula line must stay clean
string.find(stealSrc, "function StealService.nestVisible", 1, true) ~= nil
			and not string.find(
				string.sub(
					stealSrc,
					string.find(stealSrc, "function StealService.nestVisible", 1, true) :: number,
					(string.find(stealSrc, "function StealService.speedMult", 1, true) or (#stealSrc + 1)) - 1
				),
				"Kids",
				1,
				true
			)
		)
)

---------------------------------------------------------------------------
-- LST-07 / LSA-07: Combat zero lobby interaction
---------------------------------------------------------------------------
local pc = fresh()
S.DebugUnlockStealPve(pc)
local vc = S.view(S.newWorld(), pc, pveOn, true, 1)
check(
	"LST-07 Combat nest hidden",
	vc.visible == false and vc.nestHasEgg == false and vc.groundEgg == false and vc.guide == false
)
check(
	"LST-07 Combat steal rejected",
	select(2, S.steal(S.newWorld(), pc, { flags = pveOn, now = 1, pos = near, inCombat = true, userId = 1 }))
		== "in_combat"
)
check(
	"LST-07 Lobby closeAllPanels + hide nav on combat",
	string.find(lobby, "closeAllPanels()", 1, true) ~= nil
		and string.find(lobby, "navBar.Visible = not combat", 1, true) ~= nil
		and string.find(lobby, "incStrip.Visible = false", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- LST-08 / LSA-08: back to IdleHang restores by flag/unlock
---------------------------------------------------------------------------
check("LST-08 unlock+IdleHang restores nest", S.view(S.newWorld(), pc, pveOn, false, 1).visible == true)
check("LST-08 locked still hidden after combat", S.view(S.newWorld(), fresh(), pveOn, false, 1).visible == false)

---------------------------------------------------------------------------
-- LST-09 / LSA-09: PVE off whole-model gone; held egg kept
---------------------------------------------------------------------------
local po = fresh()
S.DebugUnlockStealPve(po)
po.carrying_egg = { egg_id = S.EGG_ID, stolen_at = 0 }
po.incubator.slots[1] = { egg_id = S.EGG_ID, start = 1, ready_at = 99 }
local vo = S.view(S.newWorld(), po, pveOff, false, 1)
check("LST-09 PVE off hides nest though unlocked", vo.visible == false and vo.enabled == false)
check("LST-09 held/slotted egg kept", po.carrying_egg ~= nil and po.incubator.slots[1] ~= nil)
check(
	"LST-09 PVE off steal rejected",
	select(2, S.steal(S.newWorld(), po, { flags = pveOff, now = 1, pos = near, inCombat = false, userId = 1 }))
		== "steal_disabled"
)

---------------------------------------------------------------------------
-- LST-10 / LSA-10/16: Z5 via strip/scene not 5th nav; more has no force-push steal
---------------------------------------------------------------------------
check(
	"LST-10 stealBtn lives in IncubatorStrip not NAV",
	string.find(lobby, 'stealBtn = button(incStrip, "偷守卫巢的蛋"', 1, true) ~= nil
		or string.find(lobby, "偷守卫巢的蛋", 1, true) ~= nil
)
-- more drawer body: no dedicated steal / expedition force-push button text
local moreSliceStart = string.find(lobby, 'makeDrawer("more"', 1, true) or 1
local moreSliceEnd = string.find(lobby, "-- Main CTA", moreSliceStart, true) or moreSliceStart
-- more body content is filled later; scan from moreBody = to next major section around gem/valid
local moreFill = string.find(lobby, "moreSelected", 1, true) or 1
local moreFillEnd = string.find(lobby, "local function clear", moreFill, true) or #lobby
local moreBlock = string.sub(lobby, moreFill, moreFillEnd)
local morePush = false
for _, word in { "偷守卫巢", "偷蛋", "探险", "UnlockZ5", "解锁偷蛋" } do
	if string.find(moreBlock, word, 1, true) then
		morePush = true
	end
end
check("LST-10 more drawer has no steal force-push", not morePush)
check("LST-10 stealBtn follows nest.visible", string.find(lobby, "stealBtn.Visible = showNest", 1, true) ~= nil)

---------------------------------------------------------------------------
-- LST-11 / LSA-11: Z7 no spawn; banned facility names
---------------------------------------------------------------------------
local banned = { "跑步机", "Treadmill", "treadmill", "TREADMILL", "Trail", "Reels", "训练垫" }
local banHit = false
local banWhere = ""
for _, srcName in
	{ { lobby, "Lobby" }, { guardSrc, "GuardNest" }, { zonesSrc, "LobbyZones" }, { boostSrc, "FrontlineBoost" } }
do
	local src = srcName[1] :: string
	local where = srcName[2] :: string
	for _, word in banned do
		-- LobbyZones may mention "training" in English comments about Z7 absence; ban is player-facing facility names.
		if word == "Trail" and where == "Lobby" then
			-- Combat Vfx trails are unrelated; Lobby.client must still not name a Trail facility.
		end
		if string.find(src, word, 1, true) then
			banHit = true
			banWhere = where .. ":" .. word
		end
	end
end
check("LST-11 banned facility names absent (" .. banWhere .. ")", not banHit)
check(
	"LST-11 Z7 never spawned (LobbyZones comment + no GuardNest Z7)",
	string.find(zonesSrc, "Z7", 1, true) ~= nil -- documents absence
		and not string.find(guardSrc, "Z7", 1, true)
		and not string.find(guardSrc, "Training", 1, true)
)

---------------------------------------------------------------------------
-- LST-12 / LSA-12: FrontlineBoost = Combat HUD; no Z7 dependency
---------------------------------------------------------------------------
check(
	"LST-12 FrontlineBoost has no Z7/LobbyZones/训练依赖",
	not string.find(boostSrc, "Z7", 1, true)
		and not string.find(boostSrc, "LobbyZones", 1, true)
		and not string.find(boostSrc, "训练", 1, true)
		and not string.find(boostSrc, "GuardNest", 1, true)
)
check(
	"LST-12 boostBtn combat-only",
	string.find(lobby, "boostBtn.Visible = true", 1, true) ~= nil
		and string.find(lobby, "button only while in combat", 1, true) ~= nil
)
-- pure module still requestable without any lobby training state
local sess: any = {}
FB.init(sess, { MVP_FRONTLINE_BOOST = true })
local okReq, why = FB.request(sess, 30)
check("LST-12 boost request works with no Z7 state", okReq == true or why == "not_ready")

---------------------------------------------------------------------------
-- LST-13 / LSA-13: single drawer; DRAWER_WIDTH_SCALE=0.36; CTA above drawer
---------------------------------------------------------------------------
check("LST-13 DRAWER_WIDTH_SCALE=0.36", HudSafe.DRAWER_WIDTH_SCALE == 0.36 and HudSafe.drawerWidthOk(0.36))
check("LST-13 drawerWidthOk rejects >0.36", not HudSafe.drawerWidthOk(0.37))
check(
	"LST-13 Lobby uses HudSafe.DRAWER_WIDTH_SCALE",
	string.find(lobby, "HudSafe.DRAWER_WIDTH_SCALE", 1, true) ~= nil
		and string.find(hudSrc, "DRAWER_WIDTH_SCALE = 0.36", 1, true) ~= nil
)
check(
	"LST-13 single openPanel (exclusive drawers)",
	string.find(lobby, "openPanel = if openPanel == name then nil else name", 1, true) ~= nil
		and string.find(lobby, "drawer.Visible = not combat and openPanel == name", 1, true) ~= nil
)

---------------------------------------------------------------------------
-- SAE reconciliation: no second visibility formula
---------------------------------------------------------------------------
check(
	"SAE no second nestVisible formula in LobbyZones",
	string.find(zonesSrc, "function LobbyZones.nestZonesVisible", 1, true) ~= nil
		and string.find(zonesSrc, "nestView.visible == true", 1, true) ~= nil
		and not string.find(zonesSrc, "unlock_steal_pve", 1, true) -- client follows server view only
)
check(
	"SAE tip comment locks formula",
	string.find(zonesSrc, "E-LOBBY-SAE-01", 1, true) ~= nil
		and string.find(zonesSrc, "do NOT open a second visibility formula", 1, true) ~= nil
)

print(failed == 0 and "LOBBY SAE 01: ALL PASS" or ("LOBBY SAE 01: " .. failed .. " FAIL"))
if failed > 0 then
	error("lobby_sae_01 failed")
end
