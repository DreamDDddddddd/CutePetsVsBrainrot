--!strict
-- Rebuild the 1024 RGBA buffer from palette + RLE. Same pixels as the derived PNG.

local AlbedoRle = {}

function AlbedoRle.decode(albedo: any): buffer
	local width = albedo.width
	local height = albedo.height
	local expected = width * height
	local pixels = buffer.create(expected * 4)
	local palette = albedo.palette
	local runs = albedo.runs
	local written = 0
	for r = 1, albedo.runCount do
		local o = (r - 1) * 2
		local count = runs[o + 1]
		local pid = runs[o + 2]
		local p = (pid - 1) * 4
		local cr = palette[p + 1]
		local cg = palette[p + 2]
		local cb = palette[p + 3]
		local ca = palette[p + 4]
		for _ = 1, count do
			local di = written * 4
			buffer.writeu8(pixels, di, cr)
			buffer.writeu8(pixels, di + 1, cg)
			buffer.writeu8(pixels, di + 2, cb)
			buffer.writeu8(pixels, di + 3, ca)
			written += 1
		end
	end
	if written ~= expected then
		error("[Pet02Cc0] albedo RLE length mismatch: " .. tostring(written))
	end
	return pixels
end

return AlbedoRle
