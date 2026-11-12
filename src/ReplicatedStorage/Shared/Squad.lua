--!strict
-- Combat squad. Highest level first, then instance id. Capped at SQUAD_SIZE.
-- Display slots do not add or remove anyone here.

local Squad = {}

function Squad.resolve(profile: any, bundle: any): { any }
	local rows: { any } = {}
	if type(profile) ~= "table" or type(profile.pets) ~= "table" then
		return rows
	end
	for _, instance in profile.pets do
		local template = bundle.pets.byId[instance.pet_id]
		if template and template.enabled == true and template.reserved ~= true then
			table.insert(rows, instance)
		end
	end
	table.sort(rows, function(a: any, b: any): boolean
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.instance_id < b.instance_id
	end)
	local squad: { any } = {}
	local limit = math.min(bundle.constants.SQUAD_SIZE, #rows)
	for index = 1, limit do
		squad[index] = rows[index]
	end
	return squad
end

return Squad
