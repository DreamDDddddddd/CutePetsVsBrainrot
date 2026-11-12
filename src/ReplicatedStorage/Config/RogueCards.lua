--!strict
-- Fixed in-run pick-3 deck. Twelve cards. Tilt / reroll is a later flag, not a column here.

local list = {
	{
		id = "card_atk",
		display_name = "尖牙打磨",
		detail = "攻击 +12%",
		stat = { atk_percent = 0.12 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_speed",
		display_name = "轻爪",
		detail = "攻击间隔 ×0.9",
		stat = { cooldown_mult = 0.9 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_range",
		display_name = "远眺",
		detail = "远程射程 +3",
		stat = { range_add = 3 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_crit",
		display_name = "找破绽",
		detail = "暴击率 +10%",
		stat = { crit_chance = 0.1 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_burn",
		display_name = "余烬",
		detail = "灼烧 +4",
		stat = { burn_flat = 4 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_slow",
		display_name = "粘液",
		detail = "减速更黏",
		stat = { slow_bonus = 0.1 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_aoe",
		display_name = "溅射",
		detail = "溅射系数 +0.12",
		stat = { aoe_bonus = 0.12 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_coin",
		display_name = "捡硬币",
		detail = "本局金币 ×1.25",
		stat = { coin_mult = 1.25 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_heal",
		display_name = "补墙",
		detail = "基地立即 +18 血",
		stat = { base_heal = 18 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_summon",
		display_name = "小跟班",
		detail = "召唤补刀 +15%",
		stat = { summon_bonus = 0.15 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_thorns",
		display_name = "荆棘墙",
		detail = "漏怪反伤 +4",
		stat = { thorns = 4 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
	{
		id = "card_fusion",
		display_name = "融合共鸣",
		detail = "已融合的宠物攻击 +10%",
		stat = { fusion_atk = 0.1 },
		enabled = true,
		flag = "MVP_ROGUE",
	},
}

local byId = {}
for _, row in list do
	byId[row.id] = row
end

return {
	schema_version = 1,
	list = list,
	byId = byId,
}
