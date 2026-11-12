--!strict
-- E-LOBBY-SAE-02: LS2-01/03～09/13～14 mechanism lock. Studio 1s read (LS2-02/15) and per-player world (LS2-12) are deferred.
-- Run: lune run tests/lobby_sae_02.luau
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local Zones = require("../src/ReplicatedStorage/Shared/LobbyZones")
local S = require("../src/Server/StealService")
local fs = require("@lune/fs")

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end
local function has(src: string, s: string): boolean
	return string.find(src, s, 1, true) ~= nil
end

local lobby = fs.readFile("src/Client/Lobby.client.lua")
local guard = fs.readFile("src/Server/GuardNestService.lua")
local steal = fs.readFile("src/Server/StealService.lua")
local zones = fs.readFile("src/ReplicatedStorage/Shared/LobbyZones.lua")
local boost = fs.readFile("src/ReplicatedStorage/Shared/FrontlineBoost.lua")
local net = fs.readFile("src/Server/Net.lua")
local egg = fs.readFile("src/Server/EggService.lua")
local flagsSrc = fs.readFile("src/ReplicatedStorage/Config/FeatureFlags.lua")
local view = fs.readFile("src/ReplicatedStorage/Shared/StateView.lua")

local consts = { STARTER_COINS = 10, STARTER_TOKENS = 5 }
local function unlocked(): any
	local p = Factory.new(consts)
	S.DebugUnlockStealPve(p)
	return p
end
local pveOn: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = false, KIDS_MODE = false }

-- LS2-01 / LS2-03 SafeRing
check("LS2-01 SafeRing exists (single ring)", has(guard, "parts.SafeRing = mk(") and not has(guard, "SafeRing2"))
check("LS2-01 ring Neon material", has(guard, "parts.SafeRing.Material = Enum.Material.Neon"))
local tr = tonumber(string.match(guard, "SAFE_RING_TRANSPARENCY = ([%d%.]+)"))
check("LS2-01 ring transparency <= 0.3 (not half-invisible)", tr ~= nil and tr <= 0.3)
check("LS2-01 ring shown via constant when on", has(guard, "if on and pvpRing then SAFE_RING_TRANSPARENCY else 1"))
check("LS2-01 ring colour is bright cyan", has(guard, "COLOR_SAFE_RING = Color3.fromRGB(0, 235, 255)"))
check(
	"LS2-03 ring CanCollide false",
	has(guard, "parts.SafeRing.CanCollide = false") and has(guard, "p.CanCollide = false")
)
check("LS2-03 no fullscreen safe-zone overlay in Lobby", not has(lobby, "SafeRing") and not has(lobby, "SafeOverlay"))
check(
	"LS2-03 startButton ZIndex 20 > drawer 5",
	has(lobby, "startButton.ZIndex = 20") and has(lobby, "drawer.ZIndex = 5")
)

-- LS2-04 / 05 / 06 INC on/off
check("LS2-04 MVP_INCUBATOR default on", has(flagsSrc, "MVP_INCUBATOR = true"))
check(
	"LS2-04 StateView incubator.enabled follows flag",
	has(view, "flags.MVP_INCUBATOR ~= false") and has(view, "incubator.enabled = incubatorOn")
)
check(
	"LS2-04 renderIncubator shows strip when enabled",
	has(lobby, "local showInc = inc.enabled == true") and has(lobby, "incStrip.Visible = showInc or showNest")
)
check("LS2-04 Net incubate/claim gated by flag", select(2, string.gsub(net, "MVP_INCUBATOR == false", "")) >= 2)
check(
	"LS2-05 INC off: HatchEgg path not gated",
	not has(egg, "MVP_INCUBATOR")
		and not has(string.match(net, "remotes%.HatchEgg%.OnServerEvent.-remotes%.LevelPet") or "", "MVP_INCUBATOR")
)
check("LS2-05 INC off: rejection is a soft fail, not a hang", has(net, 'fail(profile, "incubator_disabled")'))
local pi = unlocked()
local offFlags: any = { MVP_STEAL_PVE = true, MVP_INCUBATOR = false, KIDS_MODE = false }
check("LS2-05 INC off does not touch nest visibility", S.view(S.newWorld(), pi, offFlags, false, 1).visible == true)
check("LS2-05 INC off: no strong world entry blocks CTA", Zones.ctaVisible(false, nil, true))
check("LS2-06 Waves.lua unchanged (2339B)", #fs.readFile("src/ReplicatedStorage/Config/Waves.lua") == 2339)
check(
	"LS2-06 INC code does not read drop/weight",
	not has(view, "weight")
		or not has(string.match(view, "local incubatorOn.-incubator.enabled = incubatorOn") or "", "weight")
)

-- LS2-07 / 08 more drawer + guide
local mStart = string.find(lobby, "moreSelected", 1, true) or 1
local mEnd = string.find(lobby, "local function clear", mStart, true) or #lobby
local more = string.sub(lobby, mStart, mEnd)
local push = false
for _, w in { "偷守卫巢", "偷蛋", "探险", "UnlockZ5", "解锁偷蛋", "stealBtn", "GuardNest" } do
	if has(more, w) then
		push = true
	end
end
check("LS2-07 more drawer has no steal/explore push", not push)
check(
	"LS2-07 locked view: nest hidden so no steal button",
	S.view(S.newWorld(), Factory.new(consts), pveOn, false, 1).visible == false
)
check("LS2-07 stealBtn follows nest.visible", has(lobby, "stealBtn.Visible = showNest"))
check(
	"LS2-08 locked: no guide, CTA visible",
	S.view(S.newWorld(), Factory.new(consts), pveOn, false, 1).guide == false and Zones.ctaVisible(false, nil, true)
)
local pg = unlocked()
check("LS2-08 guide skippable", Zones.guideVisible(S.view(S.newWorld(), pg, pveOn, false, 1), false) and (function()
	S.dismissGuide(pg)
	return S.view(S.newWorld(), pg, pveOn, false, 1).guide == false
end)())
check("LS2-08 知道了 dismiss button exists", has(lobby, '"知道了"'))

-- LS2-09 nav
check("LS2-09 NAV_MAX=4 and exactly 4 items", Zones.NAV_MAX == 4 and Zones.navCount() == 4)
local ids = ""
for _, e in Zones.NAV_ITEMS do
	ids ..= e[1] .. ","
end
check("LS2-09 nav ids egg,pets,fuse,more only", ids == "egg,pets,fuse,more,")

-- LS2-10/11: no UnlockZ5 final wiring
check(
	"LS2-10 only Debug writer of unlock_steal_pve in StealService",
	has(steal, "DebugUnlockStealPve") and not has(steal, "grantUnlockStealPve")
)
check(
	"LS2-11 no A/B/C UnlockZ5 option baked in",
	not has(steal, "UnlockZ5") and not has(net, "UnlockZ5") and not has(lobby, "UnlockZ5")
)

-- LS2-13 regression lock
local pk = unlocked()
pk.flags.kids_mode = true
local kids: any = { MVP_STEAL_PVE = true, MVP_STEAL_PVP = true, KIDS_MODE = true }
check("LS2-13 Kids does not hide unlocked Z5", S.view(S.newWorld(), pk, kids, false, 1).visible == true)
local nvStart = string.find(steal, "function StealService.nestVisible", 1, true) or 1
local nvEnd = string.find(steal, "function StealService.speedMult", 1, true) or #steal
local nvBody = string.sub(steal, nvStart, nvEnd - 1)
check("LS2-13 nestVisible has no Kids", not has(nvBody, "Kids") and not has(nvBody, "kids"))
check("LS2-13 one nestVisible only", select(2, string.gsub(steal, "function StealService.nestVisible", "")) == 1)
check(
	"LS2-13 client follows nestView.visible",
	has(zones, "nestView.visible == true") and not has(zones, "unlock_steal_pve")
)
for _, w in { "跑步机", "Treadmill", "treadmill", "Trail", "Reels", "训练垫" } do
	check("LS2-13 banned '" .. w .. "' absent", not (has(lobby, w) or has(guard, w) or has(zones, w) or has(boost, w)))
end
check("LS2-13 Z7 never spawned", not has(guard, "Z7") and not has(guard, "Training"))
check(
	"LS2-13 boost independent of Z7",
	not has(boost, "Z7") and not has(boost, "LobbyZones") and not has(boost, "GuardNest")
)

-- LS2-14 combat zero lobby
local pc = unlocked()
local vc = S.view(S.newWorld(), pc, pveOn, true, 1)
check("LS2-14 combat: nest false, no guide/egg", vc.visible == false and vc.guide == false and vc.nestHasEgg == false)
check(
	"LS2-14 combat: closeAllPanels + nav hidden + strip hidden",
	has(lobby, "closeAllPanels()")
		and has(lobby, "navBar.Visible = not combat")
		and has(lobby, "incStrip.Visible = false")
)
check("LS2-14 combat CTA hidden", not Zones.ctaVisible(true, nil))
check("LS2-14 IdleHang restores by formula", S.view(S.newWorld(), pc, pveOn, false, 1).visible == true)

print(failed == 0 and "LOBBY SAE 02: ALL PASS" or ("LOBBY SAE 02: " .. failed .. " FAIL"))
if failed > 0 then
	error("lobby_sae_02 failed")
end
