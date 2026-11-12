--!strict
-- Level line and the upgrade button label. Layout stays in Lobby.

local LevelPresentation = {}

function LevelPresentation.levelText(level: number, maxLevel: number): string
	if type(level) ~= "number" or type(maxLevel) ~= "number" or maxLevel < 1 then
		error("level text needs a level and a max level")
	end
	if level >= maxLevel then
		return string.format("Lv %d/%d · MAX", level, maxLevel)
	end
	return string.format("Lv %d/%d", level, maxLevel)
end

function LevelPresentation.sameKindCount(pets: { any }, selected: any, opts: { requireMaxLevel: boolean? }?): number
	if selected == nil then
		return 0
	end
	local requireMax = opts == nil or opts.requireMaxLevel ~= false
	local count = 0
	for _, pet in pets do
		local band = if selected.quality == "Gold"
			then pet.quality == "Gold"
			else (pet.quality == "Normal" or pet.quality == "Shiny")
		if
			pet.petId == selected.petId
			and pet.element == selected.element
			and (not requireMax or pet.level >= pet.maxLevel)
			and band
		then
			count += 1
		end
	end
	return count
end

function LevelPresentation.upgradeControl(
	pet: any,
	coins: number,
	sameKindCount: number?
): { text: string, action: string, enabled: boolean }
	if type(coins) ~= "number" then
		error("upgrade control needs a coin count")
	end
	if pet == nil then
		return { text = "升级选中的宠物", action = "idle", enabled = true }
	end
	local maxLevel = pet.maxLevel
	if type(pet.level) ~= "number" or type(maxLevel) ~= "number" then
		error("upgrade control needs pet.level and pet.maxLevel")
	end
	if pet.level >= maxLevel then
		if sameKindCount ~= nil and sameKindCount < 4 then
			return { text = "需要4只同种", action = "need", enabled = false }
		end
		return { text = "出口", action = "exit", enabled = true }
	end
	local cost = pet.nextLevelCost
	if type(cost) ~= "number" then
		error("upgrade control needs nextLevelCost")
	end
	if coins < cost then
		return {
			text = string.format("再放 %d 金币", cost - coins),
			action = "short",
			enabled = false,
		}
	end
	return { text = "升级选中的宠物", action = "level", enabled = true }
end

return LevelPresentation
