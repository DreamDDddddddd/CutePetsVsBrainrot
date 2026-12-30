--!strict
-- Keep lobby tutorial / egg-pool lines out of the combat info strip.
-- Stored profile.log stays a string array so save and hatch tests keep working.

local SceneLog = {}

local COMBAT_MARKERS = {
	"第 ",
	"本局强化",
	"Boss",
	"精英",
	"草地关隘清空",
	"基地被突破",
	"战斗中断",
	"没有可上场",
}

function SceneLog.isCombatLine(line: any): boolean
	if type(line) ~= "string" then
		return false
	end
	for _, marker in COMBAT_MARKERS do
		if string.find(line, marker, 1, true) ~= nil then
			return true
		end
	end
	return false
end

function SceneLog.isLobbyOnlyLine(line: any): boolean
	return type(line) == "string" and not SceneLog.isCombatLine(line)
end

function SceneLog.visibleLines(log: { any }?, sceneMode: string?): { string }
	local shown: { string } = {}
	if type(log) ~= "table" then
		return shown
	end
	local combat = sceneMode == "combat"
	for _, line in log do
		if type(line) == "string" then
			if (not combat) or SceneLog.isCombatLine(line) then
				table.insert(shown, line)
			end
		end
	end
	return shown
end

return SceneLog
