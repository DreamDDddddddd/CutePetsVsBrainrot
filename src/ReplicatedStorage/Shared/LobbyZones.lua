--!strict
-- M3 lobby zone rules shared by the client and lune tests (pure, no `game`).
-- Z1 Pen + Z8 CTA + bottom bar are always on; Z5/Z6 (guard nest + safe ring) follow the server's
-- nest view; Z7 (training) is NOT part of this package: it never spawns and has no name here.
-- E-LOBBY-SAE-01 (2026-11-02): LSA/LST P0 reconciliation lock — do NOT open a second visibility formula;
-- Kids/PVP only via pvpKeysVisible; nestZonesVisible stays unlock×PVE×¬Combat (server nestVisible).

local LobbyZones = {}

-- Resident bottom bar entries. Steal / expedition must never be one of them (U6, max 4).
LobbyZones.NAV_ITEMS = { { "egg", "抽蛋" }, { "pets", "宠物" }, { "fuse", "融合" }, { "more", "更多" } }
LobbyZones.NAV_MAX = 4

function LobbyZones.navCount(): number
	return #LobbyZones.NAV_ITEMS
end

-- Start-defense CTA: hidden only in Combat. Drawers and the steal guide never hide it (U3).
function LobbyZones.ctaVisible(inCombat: boolean, _openPanel: string?, _guideOpen: boolean?): boolean
	return not inCombat
end

-- Z5/Z6 shown iff the server says the nest is visible (PVE on ∧ unlocked ∧ not Combat).
function LobbyZones.nestZonesVisible(nestView: any): boolean
	return nestView ~= nil and nestView.visible == true
end

-- Skippable one-shot guide: only while the zones are visible and not yet dismissed.
function LobbyZones.guideVisible(nestView: any, inCombat: boolean): boolean
	return not inCombat and LobbyZones.nestZonesVisible(nestView) and nestView.guide == true
end

-- PvP key / "抢他" hint: only when the server says PVP is live for this player (Kids / flag off -> none).
function LobbyZones.pvpKeysVisible(pvpView: any, inCombat: boolean): boolean
	return not inCombat and pvpView ~= nil and pvpView.enabled == true
end

return LobbyZones
