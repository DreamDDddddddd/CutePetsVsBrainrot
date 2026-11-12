--!strict
-- HUD safe-area constants and pure helpers (lune-testable).

local HudSafe = {}

HudSafe.DRAWER_WIDTH_SCALE = 0.36
HudSafe.MIN_TOUCH_PX = 44
HudSafe.TOP_BAR_HEIGHT = 52
HudSafe.SCREEN_INSETS = "CoreUISafeInsets"
-- ScreenGui uses CoreUISafeInsets, so Y = 0 is already below the system bar.
HudSafe.usesCoreSafeInsets = true

function HudSafe.currencyTopOffsetY(): number
	return 0
end

function HudSafe.drawerWidthOk(scale: number): boolean
	return scale <= HudSafe.DRAWER_WIDTH_SCALE
end

function HudSafe.touchOk(px: number): boolean
	return px >= HudSafe.MIN_TOUCH_PX
end

-- GST-08: label rare pity clearly so it is not read as the size bar.
function HudSafe.formatTopCurrency(
	coins: number,
	eggTokens: number,
	pityPulls: number,
	pityCeiling: number,
	vipSuffix: string?
): string
	return string.format(
		"金币 %d    蛋币 %d    稀有保底 %d/%d%s",
		coins,
		eggTokens,
		pityPulls,
		pityCeiling,
		vipSuffix or ""
	)
end

return HudSafe
