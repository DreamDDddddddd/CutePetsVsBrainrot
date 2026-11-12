--!strict
-- E-BASE-03 placeholder (not Studio-tuned). Rarity -> pet HP multiplier.
-- Not the upgrade-cost ladder (Constants.RARITY_UPGRADE_MULT); do not mix them.

local list = {
	{ id = "Common", rarity_mult = 1.0 },
	{ id = "Rare", rarity_mult = 1.5 },
	{ id = "Epic", rarity_mult = 2.2 },
	{ id = "Legendary", rarity_mult = 3.2 },
	{ id = "Mythic", rarity_mult = 4.5 },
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
