--!strict
-- Scheme B: fire / water / grass / electric are the main ring.
-- Cycle: fire → grass → electric → water → fire.
-- Light and dark stay in the table for rare qualities later.
-- Chaos is an unused id so "no element" does not get bolted on as a boolean.

local list = {
	{
		id = "fire",
		display_name = "火",
		display_name_en = "Fire",
		beats = { "grass" },
		beaten_by = { "water" },
		color = { 0.95, 0.42, 0.18 },
		enabled = true,
		flag = "MVP_ELEMENTS_MAIN4",
		rare = false,
	},
	{
		id = "water",
		display_name = "水",
		display_name_en = "Water",
		beats = { "fire" },
		beaten_by = { "electric" },
		color = { 0.25, 0.55, 0.95 },
		enabled = true,
		flag = "MVP_ELEMENTS_MAIN4",
		rare = false,
	},
	{
		id = "grass",
		display_name = "草",
		display_name_en = "Grass",
		beats = { "electric" },
		beaten_by = { "fire" },
		color = { 0.32, 0.72, 0.38 },
		enabled = true,
		flag = "MVP_ELEMENTS_MAIN4",
		rare = false,
	},
	{
		id = "electric",
		display_name = "电",
		display_name_en = "Electric",
		beats = { "water" },
		beaten_by = { "grass" },
		color = { 0.95, 0.82, 0.22 },
		enabled = true,
		flag = "MVP_ELEMENTS_MAIN4",
		rare = false,
	},
	{
		id = "light",
		display_name = "光",
		display_name_en = "Light",
		beats = { "dark" },
		beaten_by = { "dark" },
		color = { 0.95, 0.95, 0.85 },
		enabled = true,
		flag = "MVP_ELEMENTS_LIGHT_DARK",
		rare = true,
	},
	{
		id = "dark",
		display_name = "暗",
		display_name_en = "Dark",
		beats = { "light" },
		beaten_by = { "light" },
		color = { 0.35, 0.28, 0.55 },
		enabled = true,
		flag = "MVP_ELEMENTS_LIGHT_DARK",
		rare = true,
	},
	{
		id = "chaos",
		display_name = "混沌",
		display_name_en = "Chaos",
		beats = {},
		beaten_by = {},
		color = { 0.45, 0.45, 0.45 },
		enabled = false,
		reserved = true,
		rare = true,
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
	-- secondary_element is stored on the pet instance, not on this row.
	-- It stays nil until MVP_DUAL_ELEMENT is on.
	secondary_element = nil,
	relations = {
		advantage = 1.25,
		disadvantage = 0.8,
		same = 0.9,
		neutral = 1.0,
	},
}
