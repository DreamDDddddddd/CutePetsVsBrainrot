--!strict
-- 4-in-1 quality craft. MVP runs Normal/Shiny → Gold only.
-- Same pet_id and same element.
-- level_rule is the level gate. ANY_LEVEL (rule 1): any level may combine,
-- output level = max(input levels). CombineService still reads
-- require_max_level; this file only chooses that boolean.

local LEVEL_RULE = "ANY_LEVEL"

local function requireMaxLevel(ruleName: string): boolean
	if ruleName == "ALL_MAX" then
		return true
	end
	if ruleName == "ANY_LEVEL" then
		return false
	end
	error("combine level_rule must be ALL_MAX or ANY_LEVEL")
end

local requireMax = requireMaxLevel(LEVEL_RULE)

local list = {
	{
		id = "combine_to_gold",
		from_quality = { "Normal", "Shiny" },
		count = 4,
		require_same_pet_id = true,
		require_same_element = true,
		require_max_level = requireMax,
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
		require_max_level = requireMax,
		to_quality = "Diamond",
		enabled = true,
		flag = "MVP_COMBINE_DIAMOND",
	},
}

local byId = {}
for _, rule in list do
	byId[rule.id] = rule
end

return {
	schema_version = 1,
	level_rule = LEVEL_RULE,
	list = list,
	byId = byId,
}
