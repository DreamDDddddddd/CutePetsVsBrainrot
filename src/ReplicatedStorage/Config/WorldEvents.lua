--!strict
-- Short combat / drop / egg modifiers. All gated by MVP_WORLD_EVENTS (off).
-- They never write permanent progression.

local list = {
	{
		id = "heatwave",
		display_name = "热浪",
		duration_sec = 1800,
		combat_modifiers = {
			{ element = "fire", damage_mult = 1.2 },
			{ element = "water", damage_mult = 0.85 },
		},
		drop_modifiers = {},
		egg_weight_modifiers = {
			{ element = "fire", weight_mult = 1.5 },
		},
		enabled = true,
		flag = "MVP_WORLD_EVENTS",
	},
	{
		id = "downpour",
		display_name = "暴雨",
		duration_sec = 1800,
		combat_modifiers = {
			{ element = "water", damage_mult = 1.2 },
			{ element = "fire", damage_mult = 0.85 },
		},
		drop_modifiers = {
			{ id = "mat_shard", chance_mult = 1.25 },
		},
		egg_weight_modifiers = {
			{ element = "water", weight_mult = 1.5 },
		},
		enabled = true,
		flag = "MVP_WORLD_EVENTS",
	},
	{
		id = "meme_storm",
		display_name = "迷因风暴",
		duration_sec = 900,
		combat_modifiers = {
			{ element = "*", knockback_mult = 1.4 },
		},
		drop_modifiers = {
			{ kind = "capture", chance_mult = 1.3 },
		},
		egg_weight_modifiers = {},
		enabled = true,
		flag = "MVP_WORLD_EVENTS",
	},
	{
		id = "boss_week",
		display_name = "首领周",
		duration_sec = 604800,
		combat_modifiers = {},
		drop_modifiers = {
			{ id = "egg_token", chance_mult = 1.2 },
		},
		egg_weight_modifiers = {},
		enabled = true,
		flag = "MVP_WORLD_EVENTS",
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
