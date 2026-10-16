--!strict
-- Per-enemy drop summary. Rolls themselves live in LootTables (loot_table_id).
-- capture_id is nil when the enemy is not capturable.

local list = {
	{
		enemy_id = "br_sprout_lump",
		coin = 8,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = "cap_sprout_lump",
		loot_table_id = "loot_br_sprout_lump",
	},
	{
		enemy_id = "br_moss_blob",
		coin = 6,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 1 } },
		capture_id = nil,
		loot_table_id = "loot_br_moss_blob",
	},
	{
		enemy_id = "br_puddle_hop",
		coin = 8,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = "cap_puddle_hop",
		loot_table_id = "loot_br_puddle_hop",
	},
	{
		enemy_id = "br_bubble_drum",
		coin = 9,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = "cap_bubble_drum",
		loot_table_id = "loot_br_bubble_drum",
	},
	{
		enemy_id = "br_cinder_tot",
		coin = 10,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = "cap_cinder_tot",
		loot_table_id = "loot_br_cinder_tot",
	},
	{
		enemy_id = "br_pepper_roll",
		coin = 6,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 1 } },
		capture_id = nil,
		loot_table_id = "loot_br_pepper_roll",
	},
	{
		enemy_id = "br_static_puff",
		coin = 8,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = "cap_static_puff",
		loot_table_id = "loot_br_static_puff",
	},
	{
		enemy_id = "br_zap_mite",
		coin = 5,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 1 } },
		capture_id = nil,
		loot_table_id = "loot_br_zap_mite",
	},
	{
		enemy_id = "br_mud_skip",
		coin = 7,
		egg_token = 1,
		gem_mat = { { id = "mat_shard", min = 1, max = 2 } },
		capture_id = nil,
		loot_table_id = "loot_br_mud_skip",
	},
	{
		enemy_id = "br_kiln_king",
		coin = 40,
		egg_token = 2,
		gem_mat = { { id = "mat_shard", min = 4, max = 6 } },
		capture_id = "cap_kiln_king",
		loot_table_id = "loot_br_kiln_king",
	},
}

local byEnemy = {}
for _, row in list do
	byEnemy[row.enemy_id] = row
end

return {
	schema_version = 1,
	list = list,
	byEnemy = byEnemy,
}
