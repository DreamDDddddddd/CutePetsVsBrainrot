--!strict
local LobbyPolish = require("../src/ReplicatedStorage/Shared/LobbyPolish")

local function check(c: boolean, m: string)
	if not c then
		error(m, 2)
	end
end

local empty = LobbyPolish.emptySlotLabel("S3")
check(empty ~= "" and empty ~= "S3", "empty label readable")
check(string.find(empty, "3", 1, true) ~= nil, "empty label keeps slot")
check(LobbyPolish.occupiedSlotLabel("火焰猫", "S3") == "火焰猫", "occupied uses name")
check(LobbyPolish.occupiedSlotLabel(nil, "S3") == "S3", "fallback slot")
check(LobbyPolish.occupiedSlotLabel("", "S3") == "S3", "fallback empty name")
check(LobbyPolish.occupiedSlotLabel("火焰猫", "S3") ~= empty, "empty ~= occupied")
check(#LobbyPolish.ctaHintIdle() > 0, "cta hint non-empty")
check(#LobbyPolish.EMPTY_COLOR_RGB == 3, "empty rgb")
print("lobby polish ok")
