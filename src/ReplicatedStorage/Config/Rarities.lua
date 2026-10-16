--!strict
-- Rarity ladder. Pity treats rare_plus as the "Rare or better" band.
-- Mythic is reserved for the six-month pool; no MVP pet uses it.

local list = {
	{ id = "Common", sort = 1, rare_plus = false },
	{ id = "Rare", sort = 2, rare_plus = true },
	{ id = "Epic", sort = 3, rare_plus = true },
	{ id = "Legendary", sort = 4, rare_plus = true },
	{ id = "Mythic", sort = 5, rare_plus = true },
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
