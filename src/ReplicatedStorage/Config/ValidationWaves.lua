--!strict
-- E-VALID-LV-01: independent validation-level wave tables (h_*).
-- Formal map_01 w1-5 live in Waves.lua and must NOT be edited by validation tips.
-- enemyHp formula stays in WaveRunner; these rows only supply which enemies/mults to read.

local function shell(id: string, displayName: string, displayEn: string, waves: { any }): any
	return {
		id = id,
		display_name = displayName,
		display_name_en = displayEn,
		enabled = true,
		flag = "MVP_WAVES",
		validation = true,
		waves = waves,
	}
end

-- Short shells: 2 waves each, mild early enemies. Numbers are local to h_*; never written into Waves.lua.
local mild = {
	{
		index = 1,
		boss = false,
		hp_mult = 1.0,
		minion_count_mult = 1,
		enemies = { { enemy_id = "br_sprout_lump", count = 4 } },
	},
	{
		index = 2,
		boss = false,
		hp_mult = 1.2,
		minion_count_mult = 1,
		enemies = {
			{ enemy_id = "br_sprout_lump", count = 2 },
			{ enemy_id = "br_moss_blob", count = 2 },
		},
	},
}

local function cloneWaves(): { any }
	local out = {}
	for _, w in mild do
		local enemies = {}
		for _, g in w.enemies do
			table.insert(enemies, { enemy_id = g.enemy_id, count = g.count })
		end
		table.insert(out, {
			index = w.index,
			boss = w.boss,
			hp_mult = w.hp_mult,
			minion_count_mult = w.minion_count_mult,
			enemies = enemies,
		})
	end
	return out
end

local list = {
	shell("h_skin_pve", "外皮·守卫蛋", "Skin Guard Egg", cloneWaves()),
	shell("h_skin_pvp", "外皮·互抢", "Skin PvP Trip", cloneWaves()),
	shell("h_fuse41", "合成·4合1", "Fuse 4-in-1", cloneWaves()),
	shell("h_trait", "特点融合", "Trait Fuse", cloneWaves()),
	shell("h_shield", "护盾·基地皮", "Shield Base Skin", cloneWaves()),
	shell("h_boost", "前线鼓舞", "Frontline Boost", cloneWaves()),
}

local byId: { [string]: any } = {}
for _, map in list do
	byId[map.id] = map
end

return {
	schema_version = 1,
	list = list,
	byId = byId,
}
