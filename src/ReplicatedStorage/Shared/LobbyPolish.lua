--!strict
-- LobbyPolish: pure readability helpers for lobby display pedestals + IdleHang CTA hint.
-- No DataModel required (lune-safe).

local LobbyPolish = {}

LobbyPolish.EMPTY_COLOR_RGB = { 150, 120, 80 }
LobbyPolish.CTA_IDLE = "点这里开始防守"
LobbyPolish.CTA_PULSE_TRANSPARENCY = 0.15

function LobbyPolish.emptySlotLabel(slotId: string): string
	local letter = string.match(slotId, "(%d+)$") or slotId
	return "空位 · " .. letter
end

function LobbyPolish.occupiedSlotLabel(displayName: string?, slotId: string): string
	if displayName == nil or displayName == "" then
		return slotId
	end
	return displayName
end

function LobbyPolish.ctaHintIdle(): string
	return LobbyPolish.CTA_IDLE
end

return LobbyPolish
