--!strict
-- E-SIZE-VALUE-01 placeholder sell tables (not Studio-tuned, breakable).
-- sell = base_sell * rarity_sell * quality_sell * SizeTiers.value_mult
-- Economy only: never feeds BaseHp / DPS / shield / offline.

local rarity = {
	Common = 1.0,
	Rare = 2.5,
	Epic = 6.0,
	Legendary = 15.0,
	Mythic = 40.0,
}

local quality = {
	Normal = 1.0,
	Shiny = 1.5,
	Gold = 2.5,
}

return {
	schema_version = 1,
	base_sell = 10,
	rarity_sell = rarity,
	quality_sell = quality,
}
