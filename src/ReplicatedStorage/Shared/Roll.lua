--!strict

local Roll = {}

function Roll.weighted(rng: () -> number, rows: { any }, weightOf: (any) -> number): any
	local total = 0
	for _, row in rows do
		local weight = weightOf(row)
		if weight > 0 then
			total += weight
		end
	end
	if total <= 0 then
		return nil
	end
	local ticket = rng() * total
	local acc = 0
	for _, row in rows do
		local weight = weightOf(row)
		if weight > 0 then
			acc += weight
			if ticket <= acc then
				return row
			end
		end
	end
	return rows[#rows]
end

return Roll
