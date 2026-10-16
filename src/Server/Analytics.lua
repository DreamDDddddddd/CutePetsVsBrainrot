--!strict
-- Print-only hook so hatch / fuse / match events have one call site.
-- Replace the body with a real sink when the experience id exists.

local Analytics = {}

function Analytics.track(eventName: string, detail: any)
	print(string.format("[CutePetsVsBrainrot] %s %s", eventName, tostring(detail)))
end

return Analytics
