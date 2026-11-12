--!strict
-- Double-track switches. See design v1.5.
-- A row is live only when row.enabled ~= false AND (row.flag == nil or this map is true).
-- Combat code must not special-case quality names; it reads Qualities and these flags.

local FeatureFlags = {
	-- Playable prototype
	MVP_PETS = true,
	MVP_EGGS = true,
	MVP_EGG_STARTER = true,
	MVP_QUALITY_NORMAL_GOLD = true,
	MVP_COMBINE_GOLD = true,
	MVP_ELEMENTS_MAIN4 = true,
	MVP_GEMS = true,
	MVP_GEM_MORPHS = true,
	MVP_FUSE_SINGLE = true,
	MVP_DROPS = true,
	MVP_CAPTURE = true,
	MVP_WAVES = true,
	MVP_ROGUE = true,
	MVP_BASE_SKIN_SHIELD = true, -- E-SHIELD-SKIN-01: shield reduce/invuln read equipped base skin; off = 1.00, no window
	MVP_FRONTLINE_BOOST = true, -- E-FRONTLINE-BOOST-01: Combat HUD active charge; off = no button, no fields, no mult
	MVP_VIP = true,
	MVP_INCUBATOR = true,
	MVP_STEAL_PVE = true, -- M1: guard nest steal (PvE)
	MVP_STEAL_PVP = false, -- M2: player trip-and-drop; default off (Kids default). Tests may turn on.
	KIDS_MODE = false, -- M2 placeholder: true forces PVP unavailable (same as MVP_STEAL_PVP=false). Per-profile: profile.flags.kids_mode
	MVP_PVP_RETURN_WINDOW = false, -- M2 SE-24 placeholder: return window NOT implemented (flag only)

	-- In the tables, off until a later milestone
	MVP_QUALITY_SHINY = false,
	MVP_QUALITY_DIAMOND = false,
	MVP_QUALITY_RAINBOW = false,
	MVP_COMBINE_DIAMOND = false,
	MVP_ELEMENTS_LIGHT_DARK = false,
	MVP_DUAL_ELEMENT = false,
	MVP_GEM_SETS = false,
	MVP_GEM_REROLL = false,
	MVP_FUSE_SECOND = false,
	MVP_FUSE_CODEX = false,
	MVP_COSMETICS = false,
	MVP_COSMETIC_STATS = false, -- source=equip growth, held back (GT-14)
	MVP_WORLD_EVENTS = false,
	MVP_SEASON = false,
	MVP_SOCIAL = false,
	MVP_TRADE = false,
	MVP_PASS_SPEED = false,
	MVP_PASS_EXTRA_FUSE = false,
}

return FeatureFlags
