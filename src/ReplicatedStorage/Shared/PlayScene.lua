--!strict
-- The lobby is the only play scene. Display mode shows showcase slots.
-- Combat mode hides pets that are not deployed and shows at most
-- COMBAT_VISIBLE_MAX deployed pets. It does not open a second map.

local PlayScene = {}

PlayScene.COMBAT_VISIBLE_MAX = 6

function PlayScene.mode(match: any): string
	if type(match) ~= "table" then
		return "display"
	end
	if match.active == true then
		return "combat"
	end
	local status = match.status
	if status == "fighting" or status == "rogue" or status == "victory" or status == "defeat" then
		return "combat"
	end
	return "display"
end

function PlayScene.combatSquad(squad: { any }): { any }
	local shown: { any } = {}
	local cap = math.min(PlayScene.COMBAT_VISIBLE_MAX, #squad)
	for index = 1, cap do
		shown[index] = squad[index]
	end
	return shown
end

function PlayScene.shownIds(mode: string, displayIds: { string }, squad: { any }): { string }
	local ids: { string } = {}
	if mode == "combat" then
		for _, pet in PlayScene.combatSquad(squad) do
			if type(pet.instance_id) == "string" then
				table.insert(ids, pet.instance_id)
			end
		end
		return ids
	end
	for _, id in displayIds do
		table.insert(ids, id)
	end
	return ids
end

return PlayScene
