--!strict
-- quality_mutation ladder. Extend by adding a row; do not branch on the name in combat.
-- Galaxy / Mirage are reserved ids from the depth doc (not a live sixth tier).

local list = {
	{
		id = "Normal",
		display_name = "普通",
		display_name_en = "Normal",
		stat_multiplier = 1.0,
		egg_weight = 92,
		from_egg = true,
		from_event_egg = true,
		enabled = true,
		flag = "MVP_QUALITY_NORMAL_GOLD",
	},
	{
		id = "Shiny",
		display_name = "闪光",
		display_name_en = "Shiny",
		stat_multiplier = 1.1,
		egg_weight = 12,
		from_egg = true,
		from_event_egg = true,
		enabled = true,
		flag = "MVP_QUALITY_SHINY",
	},
	{
		id = "Gold",
		display_name = "金",
		display_name_en = "Gold",
		stat_multiplier = 1.25,
		egg_weight = 8,
		from_egg = true,
		from_event_egg = true,
		enabled = true,
		flag = "MVP_QUALITY_NORMAL_GOLD",
	},
	{
		id = "Diamond",
		display_name = "钻",
		display_name_en = "Diamond",
		stat_multiplier = 1.4,
		egg_weight = 1,
		from_egg = false,
		from_event_egg = true,
		enabled = true,
		flag = "MVP_QUALITY_DIAMOND",
	},
	{
		id = "Rainbow",
		display_name = "彩虹",
		display_name_en = "Rainbow",
		stat_multiplier = 1.55,
		egg_weight = 1,
		from_egg = false,
		from_event_egg = true,
		enabled = true,
		flag = "MVP_QUALITY_RAINBOW",
	},
	{
		id = "Galaxy",
		display_name = "星河",
		display_name_en = "Galaxy",
		stat_multiplier = 1.7,
		egg_weight = 0,
		from_egg = false,
		from_event_egg = false,
		enabled = false,
		reserved = true,
	},
	{
		id = "Mirage",
		display_name = "蜃景",
		display_name_en = "Mirage",
		stat_multiplier = 1.7,
		egg_weight = 0,
		from_egg = false,
		from_event_egg = false,
		enabled = false,
		reserved = true,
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
