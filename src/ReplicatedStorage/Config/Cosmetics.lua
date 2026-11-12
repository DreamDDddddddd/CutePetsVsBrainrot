--!strict
-- Clothes / hats. Off in the prototype. stat_tiny is capped later by design; the pipeline
-- also requires MVP_COSMETIC_STATS, which ships false.

-- E-GEM-ATK-02 GT-14: source notes only. Final upgrade values are not cut here, and
-- MVP_COSMETIC_STATS stays false.
--   source=equip: growth base (hits harder), comes later. Not a targeting menu.
--   source=gem:   traits (changes how you fight), see Config/Gems.lua.
local list = {
	{
		id = "cos_straw_hat",
		display_name = "草帽",
		slot = "hat",
		rarity = "Common",
		stat_tiny = { atk_percent = 0.02 },
		tradeable = false,
		enabled = true,
		flag = "MVP_COSMETICS",
	},
	{
		id = "cos_cape_plain",
		display_name = "素披风",
		slot = "cape",
		rarity = "Common",
		stat_tiny = { atk_percent = 0.01 },
		tradeable = false,
		enabled = true,
		flag = "MVP_COSMETICS",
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
	slots = { "hat", "face", "cape", "back", "footstep" },
}
