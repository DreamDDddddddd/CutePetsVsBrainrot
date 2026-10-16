--!strict
-- 4-in-1 quality craft. MVP runs Normal/Shiny → Gold only.
-- Same pet_id and same element. Inputs must be max level.

local list = {
	{
		id = "combine_to_gold",
		from_quality = { "Normal", "Shiny" },
		count = 4,
		require_same_pet_id = true,
		require_same_element = true,
		require_max_level = true,
		to_quality = "Gold",
		enabled = true,
		flag = "MVP_COMBINE_GOLD",
	},
	{
		id = "combine_to_diamond",
		from_quality = { "Gold" },
		count = 4,
		require_same_pet_id = true,
		require_same_element = true,
		require_max_level = true,
		to_quality = "Diamond",
		enabled = true,
		flag = "MVP_COMBINE_DIAMOND",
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
