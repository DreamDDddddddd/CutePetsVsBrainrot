--!strict
-- Keep lobby tutorial / egg-pool lines out of the combat info strip.
-- Stored profile.log stays a string array so save and hatch tests keep working.
-- Combat view uses the current-match combatLog, not a keyword scan of the whole log.

local SceneLog = {}

-- Exact combat writers from WaveRunner / Net. Prefix match only where the suffix varies.
local COMBAT_EXACT = {
	["草地关隘开始。"] = true,
	["草地关隘清空。"] = true,
	["基地被突破了，带回了一点金币。"] = true,
	["战斗中断了。"] = true,
	["没有可上场的宠物"] = true,
	["近战位只有2个"] = true,
	["Boss 来袭！"] = true,
	["精英出现"] = true,
	["重踏 未命中"] = true,
}

local COMBAT_PREFIX = {
	"第 ",
	"本局强化：",
	"Boss击杀：",
	"Boss 技能：",
	"验证关开始：",
	"近战位只有2个，已替换为",
	"重踏 命中：",
}

function SceneLog.isCombatLine(line: any): boolean
	if type(line) ~= "string" then
		return false
	end
	if COMBAT_EXACT[line] == true then
		return true
	end
	for _, prefix in COMBAT_PREFIX do
		if string.sub(line, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

function SceneLog.isLobbyOnlyLine(line: any): boolean
	return type(line) == "string" and not SceneLog.isCombatLine(line)
end

local COMBAT_TOP_HINT = {
	["选一张本局强化。"] = true,
	["防守进行中。"] = true,
	["草地关隘清空。"] = true,
	["基地被突破了，带回了一点金币。"] = true,
	["战斗中断了。"] = true,
}

-- Combat and settlement tops may show only combat copy or a dedicated failHint.
function SceneLog.combatTopHint(inCombat: boolean, status: any, failHint: any, stateHint: any): string
	if inCombat ~= true then
		if type(stateHint) == "string" then
			return stateHint
		end
		return ""
	end
	if status == "defeat" and type(failHint) == "string" and failHint ~= "" then
		return failHint
	end
	if type(stateHint) == "string" and COMBAT_TOP_HINT[stateHint] == true then
		return stateHint
	end
	return ""
end

function SceneLog.visibleLines(log: { any }?, sceneMode: string?, combatLog: { any }?): { string }
	local shown: { string } = {}
	if sceneMode == "combat" then
		local source = if type(combatLog) == "table" then combatLog else log
		if type(source) ~= "table" then
			return shown
		end
		for _, line in source do
			if type(line) == "string" and SceneLog.isCombatLine(line) then
				table.insert(shown, line)
			end
		end
		return shown
	end
	if type(log) ~= "table" then
		return shown
	end
	for _, line in log do
		if type(line) == "string" then
			table.insert(shown, line)
		end
	end
	return shown
end

return SceneLog
