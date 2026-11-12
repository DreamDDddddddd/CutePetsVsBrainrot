--!strict
-- Print-only hook so hatch / fuse / match events have one call site.
-- Replace the body with a real sink when the experience id exists.

local Analytics = {}

function Analytics.track(eventName: string, detail: any)
	local text = tostring(detail)
	if type(detail) == "table" then
		local parts = {}
		for _, key in
			{
				"user_id",
				"map_id",
				"match_duration_sec",
				"waves",
				"pet_id",
				"size_tier",
				"size_pity_forced",
				"rarity",
				"quality",
				"sell_value",
			}
		do
			if detail[key] ~= nil then
				table.insert(parts, key .. "=" .. tostring(detail[key]))
			end
		end
		text = table.concat(parts, " ")
	end
	print(string.format("[CutePetsVsBrainrot] %s %s", eventName, text))
end

return Analytics
