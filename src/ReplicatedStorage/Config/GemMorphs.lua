--!strict
-- Projectile morphs. Morph gems point here via morph_id.
-- Boomerang is reserved so exclusive groups have somewhere to grow.
-- rules feed CombatPipeline hit (pierce_extra, pellets, aoe_*); they never touch targeting.

local list = {
	{
		id = "morph_split",
		display_name = "散射",
		projectile_type = "split_shot",
		vfx = "vfx_morph_split",
		rules = { pellets = 3, spread_deg = 18, damage_mult = 0.55 },
		enabled = true,
		flag = "MVP_GEM_MORPHS",
	},
	{
		id = "morph_bounce",
		display_name = "弹跳球",
		projectile_type = "bounce_orb",
		vfx = "vfx_morph_bounce",
		rules = { bounces = 2, damage_mult = 0.8 },
		enabled = true,
		flag = "MVP_GEM_MORPHS",
	},
	{
		id = "morph_pierce",
		display_name = "贯穿",
		projectile_type = "pierce_shot",
		vfx = "vfx_morph_pierce",
		rules = { pierce_extra = 2, damage_mult = 0.85 },
		enabled = true,
		flag = "MVP_GEM_MORPHS",
	},
	{
		id = "morph_aoe",
		display_name = "溅射",
		projectile_type = "aoe_orb",
		vfx = "vfx_morph_aoe",
		rules = { aoe_factor = 0.6, aoe_radius_studs = 6, damage_mult = 1 },
		enabled = true,
		flag = "MVP_GEM_MORPHS",
	},
	{
		id = "morph_boomerang",
		display_name = "回旋刃",
		projectile_type = "boomerang",
		vfx = "vfx_morph_boomerang",
		rules = { damage_mult = 0.75 },
		enabled = false,
		reserved = true,
		flag = "MVP_GEM_MORPHS",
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
