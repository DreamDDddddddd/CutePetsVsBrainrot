--!strict
-- Fake but explicit odds. Soft pity ramps Rare+ weight from pull 50 and
-- zeroes Common weight at pull 80. Numbers are tunable, not a promise.

local starter = {
	id = "starter",
	display_name = "日常蛋",
	display_name_en = "Starter Egg",
	cost = { currency = "egg_token", amount = 10 },
	element_bias_to_default = 0.55,
	-- Daily pool. Light/Dark stay in the element table as rare, weight 0 here.
	element_weights = {
		fire = 1,
		water = 1,
		grass = 1,
		electric = 1,
		light = 0,
		dark = 0,
	},
	allows_event_qualities = false,
	pity = {
		rare_plus_start = 50,
		rare_plus_ceiling = 80,
		rare_plus_boost = 6,
	},
	entries = {
		{ pet_id = "pet_01", weight = 300 },
		{ pet_id = "pet_02", weight = 300 },
		{ pet_id = "pet_03", weight = 300 },
		{ pet_id = "pet_04", weight = 140 },
		{ pet_id = "pet_05", weight = 140 },
		{ pet_id = "pet_06", weight = 60 },
		{ pet_id = "pet_07", weight = 60 },
		{ pet_id = "pet_08", weight = 20 },
	},
	enabled = true,
	flag = "MVP_EGG_STARTER",
}

local eventRainbow = {
	id = "event_rainbow",
	display_name = "活动彩虹蛋",
	display_name_en = "Rainbow Event Egg",
	cost = { currency = "egg_token", amount = 40 },
	element_bias_to_default = 0.4,
	allows_event_qualities = true,
	pity = {
		rare_plus_start = 40,
		rare_plus_ceiling = 70,
		rare_plus_boost = 6,
	},
	entries = {
		{ pet_id = "pet_06", weight = 40 },
		{ pet_id = "pet_07", weight = 40 },
		{ pet_id = "pet_08", weight = 20 },
	},
	enabled = true,
	flag = "MVP_QUALITY_RAINBOW",
}

local list = { starter, eventRainbow }
local byId = {
	starter = starter,
	event_rainbow = eventRainbow,
}

return {
	schema_version = 1,
	list = list,
	byId = byId,
}
