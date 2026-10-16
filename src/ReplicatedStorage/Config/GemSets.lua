--!strict
-- Set resonance. The only row is off (MVP_GEM_SETS). Empty bonuses must not leak into combat.

local list = {
	{
		id = "set_ember",
		display_name = "余烬套",
		pieces = { "gem_atk_white", "gem_burn_blue" },
		bonus = { atk_percent = 0.06 },
		enabled = true,
		flag = "MVP_GEM_SETS",
		notes = "disabled by feature flag until set resonance is designed",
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
