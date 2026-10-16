--!strict
-- One map, ten waves. Enemy stats come from Enemies, not from this table.

local map = {
	id = "map_01",
	display_name = "草地关隘",
	display_name_en = "Meadow Gate",
	enabled = true,
	flag = "MVP_WAVES",
	waves = {
		{ index = 1, boss = false, enemies = { { enemy_id = "br_sprout_lump", count = 5 } } },
		{
			index = 2,
			boss = false,
			enemies = {
				{ enemy_id = "br_sprout_lump", count = 3 },
				{ enemy_id = "br_moss_blob", count = 3 },
			},
		},
		{ index = 3, boss = false, enemies = { { enemy_id = "br_puddle_hop", count = 6 } } },
		{
			index = 4,
			boss = false,
			enemies = {
				{ enemy_id = "br_cinder_tot", count = 3 },
				{ enemy_id = "br_pepper_roll", count = 3 },
			},
		},
		{
			index = 5,
			boss = false,
			enemies = {
				{ enemy_id = "br_static_puff", count = 3 },
				{ enemy_id = "br_zap_mite", count = 4 },
			},
		},
		{
			index = 6,
			boss = false,
			enemies = {
				{ enemy_id = "br_bubble_drum", count = 3 },
				{ enemy_id = "br_puddle_hop", count = 3 },
			},
		},
		{
			index = 7,
			boss = false,
			enemies = {
				{ enemy_id = "br_mud_skip", count = 2 },
				{ enemy_id = "br_cinder_tot", count = 3 },
				{ enemy_id = "br_sprout_lump", count = 3 },
			},
		},
		{
			index = 8,
			boss = false,
			enemies = {
				{ enemy_id = "br_pepper_roll", count = 5 },
				{ enemy_id = "br_static_puff", count = 3 },
			},
		},
		{
			index = 9,
			boss = false,
			enemies = {
				{ enemy_id = "br_bubble_drum", count = 3 },
				{ enemy_id = "br_mud_skip", count = 2 },
				{ enemy_id = "br_zap_mite", count = 4 },
			},
		},
		{
			index = 10,
			boss = true,
			enemies = {
				{ enemy_id = "br_kiln_king", count = 1 },
				{ enemy_id = "br_cinder_tot", count = 3 },
			},
		},
	},
}

return {
	schema_version = 1,
	list = { map },
	byId = { map_01 = map },
}
