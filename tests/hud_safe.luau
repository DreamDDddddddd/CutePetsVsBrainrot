--!strict
local HudSafe = require("../src/ReplicatedStorage/Shared/HudSafe")

local function check(c: boolean, m: string)
	if not c then
		error(m, 2)
	end
end

check(HudSafe.DRAWER_WIDTH_SCALE <= 0.36, "drawer scale")
check(HudSafe.SCREEN_INSETS == "CoreUISafeInsets", "screen insets")
check(HudSafe.usesCoreSafeInsets == true, "core safe insets")
check(HudSafe.currencyTopOffsetY() >= 0, "currency offset")
check(HudSafe.touchOk(44) and not HudSafe.touchOk(43), "touchOk")
check(HudSafe.drawerWidthOk(0.36) and not HudSafe.drawerWidthOk(0.5), "drawerWidthOk")
local s = HudSafe.formatTopCurrency(10, 2, 3, 50, "  ·  VIP")
check(string.find(s, "金币", 1, true) ~= nil, "coins label")
check(string.find(s, "蛋币", 1, true) ~= nil, "egg label")
check(string.find(s, "3/50", 1, true) ~= nil, "pity")
check(string.find(s, "稀有保底", 1, true) ~= nil, "rare pity label")
print("hud safe ok")
