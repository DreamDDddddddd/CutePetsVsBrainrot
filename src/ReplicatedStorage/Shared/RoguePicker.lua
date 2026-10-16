--!strict

local RoguePicker = {}

local function live(flags: { [string]: any }, row: any): boolean
	if type(row) ~= "table" or row.enabled == false then
		return false
	end
	if row.flag ~= nil and flags[row.flag] ~= true then
		return false
	end
	return true
end

function RoguePicker.pick(cards: any, flags: { [string]: any }, rng: () -> number, count: number): { any }
	local pool = {}
	for _, card in cards.list do
		if live(flags, card) then
			table.insert(pool, card)
		end
	end
	local picked = {}
	local guard = 0
	while #picked < count and #pool > 0 and guard < 30 do
		guard += 1
		local index = math.clamp(math.floor(rng() * #pool) + 1, 1, #pool)
		table.insert(picked, pool[index])
		table.remove(pool, index)
	end
	return picked
end

return RoguePicker
