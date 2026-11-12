--!strict
-- Pet templates.
-- Playable rows pet_01..pet_08 are copied from design/tables/MVP-pets.csv
-- (planner handoff: uploads/MVP-pets-___6201.csv). Do not renumber pet_id.
-- pet_09..pet_36 reserve the soft-launch pool. sixMonthCapacity is the id ceiling
-- (pet_37..pet_80 are not materialized until a producer fills them).

export type HitProfile = {
	mode: string,
	aoe_factor: number,
	pierce_count: number,
	summon_factor: number,
	support_heal: number,
	slow_mul: number,
	slow_time: number,
	tank_bonus: number,
}

export type PetTemplate = {
	id: string,
	display_name: string,
	display_name_en: string,
	rarity: string,
	role: string,
	base_skill: string,
	skill_placeholder: string,
	egg_pool: string,
	element_default: string,
	secondary_element: string?,
	base_atk: number,
	base_range: number,
	attack_range: number?,
	range_class: string?,
	base_cooldown: number,
	base_projectile: string,
	gem_slots_max: number,
	hit: HitProfile,
	enabled: boolean,
	flag: string?,
	reserved: boolean?,
	notes: string?,
}

local function hit(mode: string, extra: HitProfile?): HitProfile
	local row: HitProfile = {
		mode = mode,
		aoe_factor = 1,
		pierce_count = 1,
		summon_factor = 0,
		support_heal = 0,
		slow_mul = 1,
		slow_time = 0,
		tank_bonus = 0,
	}
	if extra then
		for key, value in pairs(extra :: any) do
			(row :: any)[key] = value
		end
	end
	return row
end

local list: { PetTemplate } = {
	{
		id = "pet_01",
		display_name = "棉花羊",
		display_name_en = "CottonLamb",
		rarity = "Common",
		role = "Support",
		base_skill = "skill_ally_energy",
		skill_placeholder = "友方小幅回能",
		egg_pool = "starter",
		element_default = "grass",
		secondary_element = nil,
		base_atk = 8,
		base_range = 12,
		base_cooldown = 1.2,
		base_projectile = "pulse",
		gem_slots_max = 3,
		hit = hit("support", { support_heal = 4 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "首发暖场",
	},
	{
		id = "pet_02",
		display_name = "火花狐",
		display_name_en = "SparkFox",
		rarity = "Common",
		role = "DPS",
		base_skill = "skill_fire_bolt",
		skill_placeholder = "单体火弹",
		egg_pool = "starter",
		element_default = "fire",
		secondary_element = nil,
		base_atk = 14,
		base_range = 10,
		base_cooldown = 0.9,
		base_projectile = "fire_bolt",
		gem_slots_max = 3,
		hit = hit("single"),
		enabled = true,
		flag = "MVP_PETS",
		notes = "基础输出",
	},
	{
		id = "pet_03",
		display_name = "泡泡鸭",
		display_name_en = "BubbleDuck",
		rarity = "Common",
		role = "Slow",
		base_skill = "skill_slow_bubble",
		skill_placeholder = "减速水泡",
		egg_pool = "starter",
		element_default = "water",
		secondary_element = nil,
		base_atk = 9,
		base_range = 11,
		base_cooldown = 1.1,
		base_projectile = "bubble",
		gem_slots_max = 3,
		hit = hit("slow", { slow_mul = 0.55, slow_time = 1.5 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "控场入门",
	},
	{
		id = "pet_04",
		display_name = "雷豆鼠",
		display_name_en = "ZapBean",
		rarity = "Rare",
		role = "AoE",
		base_skill = "skill_zap_aoe",
		skill_placeholder = "小范围电击",
		egg_pool = "starter",
		element_default = "electric",
		secondary_element = nil,
		base_atk = 12,
		base_range = 9,
		base_cooldown = 1.0,
		base_projectile = "zap_burst",
		gem_slots_max = 3,
		hit = hit("aoe", { aoe_factor = 0.72 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "清杂",
	},
	{
		id = "pet_05",
		display_name = "蘑菇卫",
		display_name_en = "ShroomGuard",
		rarity = "Rare",
		role = "Tank",
		base_skill = "skill_taunt",
		skill_placeholder = "嘲讽短时",
		egg_pool = "starter",
		element_default = "grass",
		secondary_element = nil,
		base_atk = 10,
		base_range = 8,
		base_cooldown = 1.3,
		base_projectile = "slam",
		gem_slots_max = 3,
		hit = hit("tank", { tank_bonus = 0.08 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "前排占位",
	},
	{
		id = "pet_06",
		display_name = "蜜獾炮",
		display_name_en = "HoneyBadger",
		rarity = "Epic",
		role = "DPS",
		base_skill = "skill_pierce_honey",
		skill_placeholder = "穿透蜜弹",
		egg_pool = "starter",
		element_default = "fire",
		secondary_element = nil,
		base_atk = 18,
		base_range = 11,
		base_cooldown = 0.85,
		base_projectile = "pierce_bolt",
		gem_slots_max = 3,
		hit = hit("pierce", { pierce_count = 3 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "中坚",
	},
	{
		id = "pet_07",
		display_name = "冰喵",
		display_name_en = "FrostKitten",
		rarity = "Epic",
		role = "Slow",
		base_skill = "skill_ice_slow",
		skill_placeholder = "冰锥减速",
		egg_pool = "starter",
		element_default = "water",
		secondary_element = nil,
		base_atk = 13,
		base_range = 13,
		base_cooldown = 1.0,
		base_projectile = "ice_shard",
		gem_slots_max = 3,
		hit = hit("slow", { slow_mul = 0.45, slow_time = 1.8 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "远程控",
	},
	{
		id = "pet_08",
		display_name = "星云鸦",
		display_name_en = "NebulaCrow",
		rarity = "Legendary",
		role = "Summon",
		base_skill = "skill_summon_crow",
		skill_placeholder = "召唤小鸦1只",
		egg_pool = "starter",
		element_default = "electric",
		secondary_element = nil,
		base_atk = 16,
		base_range = 14,
		base_cooldown = 1.4,
		base_projectile = "summon_mark",
		gem_slots_max = 3,
		hit = hit("summon", { summon_factor = 0.45 } :: any),
		enabled = true,
		flag = "MVP_PETS",
		notes = "展示高稀有手感",
	},
}

local SOFT_LAUNCH_CAPACITY = 36
local SIX_MONTH_CAPACITY = 80

for index = 9, SOFT_LAUNCH_CAPACITY do
	table.insert(list, {
		id = string.format("pet_%02d", index),
		display_name = "预留",
		display_name_en = "Reserved",
		rarity = "Common",
		role = "DPS",
		base_skill = "skill_none",
		skill_placeholder = "",
		egg_pool = "starter",
		element_default = "fire",
		secondary_element = nil,
		base_atk = 0,
		base_range = 0,
		base_cooldown = 1,
		base_projectile = "bolt",
		gem_slots_max = 3,
		hit = hit("single"),
		enabled = false,
		flag = "MVP_PETS",
		reserved = true,
		notes = "capacity slot — fill the row, then set enabled = true",
	})
end

local byId: { [string]: PetTemplate } = {}
for _, row in list do
	if byId[row.id] ~= nil then
		error("duplicate pet id " .. row.id)
	end
	byId[row.id] = row
end

local DesignTables
if script ~= nil then
	DesignTables = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("DesignTables"))
else
	DesignTables = require("../Shared/DesignTables")
end
DesignTables.overlayPets(list, byId)

return {
	schema_version = 1,
	list = list,
	byId = byId,
	softLaunchCapacity = SOFT_LAUNCH_CAPACITY,
	sixMonthCapacity = SIX_MONTH_CAPACITY,
	mvpPlayableCount = 8,
}
