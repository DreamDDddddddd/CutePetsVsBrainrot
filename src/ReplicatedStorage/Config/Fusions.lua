--!strict
-- generation 1 = first fuse (MVP). generation 2 = second fuse (flag off).
-- trait_name = player-facing trait label (E-TRAIT-FUSE-01). Overwrite (rule D) replaces fusion_id; it never opens gen2.
-- pet_id "*" matches any pet. A specific pet_id would narrow the recipe.

local list = {
	{
		id = "fuse_spicy_1",
		pet_id = "*",
		brainrot_tag = "Spicy",
		trait_name = "灼烧",
		vfx = "vfx_fuse_spicy",
		passive = "burn_dot",
		generation = 1,
		stat_mod = { atk_percent = 0.05 },
		enabled = true,
		flag = "MVP_FUSE_SINGLE",
	},
	{
		id = "fuse_chill_1",
		pet_id = "*",
		brainrot_tag = "Chill",
		trait_name = "减速",
		vfx = "vfx_fuse_chill",
		passive = "slow_ring",
		generation = 1,
		stat_mod = { atk_percent = 0.04 },
		enabled = true,
		flag = "MVP_FUSE_SINGLE",
	},
	{
		id = "fuse_speedy_1",
		pet_id = "*",
		brainrot_tag = "Speedy",
		trait_name = "出手快",
		vfx = "vfx_fuse_speedy",
		passive = "haste",
		generation = 1,
		stat_mod = { atk_percent = 0.03 },
		enabled = true,
		flag = "MVP_FUSE_SINGLE",
	},
	{
		id = "fuse_spicy_2",
		pet_id = "*",
		brainrot_tag = "Spicy",
		trait_name = "灼烧",
		vfx = "vfx_fuse_spicy_2",
		passive = "burn_burst",
		generation = 2,
		stat_mod = { atk_percent = 0.08 },
		requires_generation = 1,
		enabled = true,
		flag = "MVP_FUSE_SECOND",
	},
	{
		id = "fuse_noisy_1",
		pet_id = "*",
		brainrot_tag = "Noisy",
		trait_name = "溅射",
		vfx = "vfx_fuse_noisy",
		passive = "noise_pulse",
		generation = 1,
		stat_mod = { atk_percent = 0.04 },
		enabled = false,
		flag = "MVP_FUSE_SINGLE",
		notes = "tag exists on enemies; recipe waits for a later content pass",
	},
	{
		id = "fuse_tanky_1",
		pet_id = "*",
		brainrot_tag = "Tanky",
		trait_name = "坚固",
		vfx = "vfx_fuse_tanky",
		passive = "taunt_pulse",
		generation = 1,
		stat_mod = { atk_percent = 0.02 },
		enabled = false,
		flag = "MVP_FUSE_SINGLE",
	},
	{
		id = "fuse_lucky_1",
		pet_id = "*",
		brainrot_tag = "Lucky",
		trait_name = "幸运",
		vfx = "vfx_fuse_lucky",
		passive = "coin_spark",
		generation = 1,
		stat_mod = { atk_percent = 0 },
		enabled = false,
		flag = "MVP_FUSE_SINGLE",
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
