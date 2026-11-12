--!strict
-- Design CSVs. Lune reads design/tables from disk. Studio reads the
-- StringValues Rojo syncs into ReplicatedStorage.DesignTables.
-- base_range is not applied here.

local PETS_DISK = "design/tables/MVP-pets.csv"
local GROWTH_DISK = "design/tables/MVP-成长公式-给工程.csv"
local UPGRADE_DISK = "design/tables/MVP-upgrade-costs.csv"
local PETS_VALUE = "PetsCsv"
local GROWTH_VALUE = "GrowthCsv"
local UPGRADE_VALUE = "UpgradeCsv"
-- Finite on purpose. WaitForChild with no timeout yields forever when Rojo
-- did not sync the csv StringValue, which used to hang Pets.lua and Constants.lua.
local WAIT_SECONDS = 5

local RANGED_CLASSES = { Ranged = true, RangedAoE = true, RangedLong = true }

local petsCache = nil
local growthCache = nil
local upgradeCache = nil

local function trim(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function splitCsvLine(line: string): { string }
	local fields = {}
	local i = 1
	local length = #line
	while i <= length do
		if string.sub(line, i, i) == '"' then
			i += 1
			local chunks = {}
			while i <= length do
				local char = string.sub(line, i, i)
				if char == '"' then
					if string.sub(line, i + 1, i + 1) == '"' then
						table.insert(chunks, '"')
						i += 2
					else
						i += 1
						break
					end
				else
					table.insert(chunks, char)
					i += 1
				end
			end
			table.insert(fields, table.concat(chunks))
			if string.sub(line, i, i) == "," then
				i += 1
				if i > length then
					table.insert(fields, "")
				end
			end
		else
			local comma = string.find(line, ",", i, true)
			if comma == nil then
				table.insert(fields, string.sub(line, i))
				break
			end
			table.insert(fields, string.sub(line, i, comma - 1))
			i = comma + 1
			if i > length then
				table.insert(fields, "")
			end
		end
	end
	return fields
end

local function parseCsv(text: string): { { [string]: string } }
	if string.sub(text, 1, 3) == "\239\187\191" then
		text = string.sub(text, 4)
	end
	text = string.gsub(text, "\r\n", "\n")
	text = string.gsub(text, "\r", "\n")
	local headers = nil
	local records = {}
	for line in string.gmatch(text .. "\n", "(.-)\n") do
		if line ~= "" then
			local fields = splitCsvLine(line)
			if headers == nil then
				headers = {}
				for _, field in fields do
					table.insert(headers, trim(field))
				end
			elseif #fields ~= #headers then
				error("csv row has " .. tostring(#fields) .. " fields, header has " .. tostring(#headers))
			else
				local record = {}
				for index, name in headers do
					record[name] = trim(fields[index])
				end
				table.insert(records, record)
			end
		end
	end
	if headers == nil then
		error("csv has no header")
	end
	return records
end

local function readDisk(path: string): string?
	local ok, fs = pcall(require, "@lune/fs")
	if not ok or type(fs) ~= "table" or type(fs.isFile) ~= "function" then
		return nil
	end
	if not fs.isFile(path) then
		error("design table not found: " .. path)
	end
	return fs.readFile(path)
end

local DesignTables = {}
DesignTables.WAIT_SECONDS = WAIT_SECONDS

local function stringValue(value: any, name: string): string
	local raw = nil
	local ok, contents = pcall(function()
		return (value :: any).Value
	end)
	if ok then
		raw = contents
	end
	if type(raw) ~= "string" or raw == "" then
		error(
			"DesignTables."
				.. name
				.. " is not a non-empty StringValue (syncRules *.csv must use text; a LocalizationTable will not load). Got "
				.. tostring(type(raw))
		)
	end
	return raw
end

-- parent is a Roblox instance in Studio and a test double under Lune.
-- The timeout argument is always passed through, so a missing child cannot wait forever.
function DesignTables.readInstance(parent: any, name: string, timeout: number?): any
	local limit = if timeout == nil then WAIT_SECONDS else timeout
	if type(limit) ~= "number" or limit < 0 or limit ~= limit then
		error("DesignTables wait timeout must be a non-negative number")
	end
	local value = nil
	if parent ~= nil and type(parent.FindFirstChild) == "function" then
		local foundOk, found = pcall(function()
			return parent:FindFirstChild(name)
		end)
		if foundOk then
			value = found
		end
	end
	if value == nil then
		if parent == nil or type(parent.WaitForChild) ~= "function" then
			error("DesignTables." .. name .. " is missing and cannot be waited for")
		end
		local waitedOk, waited = pcall(function()
			return parent:WaitForChild(name, limit)
		end)
		if waitedOk then
			value = waited
		else
			error("DesignTables." .. name .. " wait failed after " .. tostring(limit) .. "s: " .. tostring(waited))
		end
	end
	if value == nil then
		error(
			"DesignTables."
				.. name
				.. " missing after "
				.. tostring(limit)
				.. "s. Check default.project.json: ReplicatedStorage.DesignTables."
				.. name
				.. " must be a StringValue, and syncRules must map *.csv to text. Pets.lua and Constants.lua will not wait longer than this."
		)
	end
	return value
end

function DesignTables.readText(parent: any, name: string, timeout: number?): string
	return stringValue(DesignTables.readInstance(parent, name, timeout), name)
end

local function readRoblox(name: string): string
	local replicated = game:GetService("ReplicatedStorage")
	local folder = DesignTables.readInstance(replicated, "DesignTables", WAIT_SECONDS)
	return DesignTables.readText(folder, name, WAIT_SECONDS)
end

local function textFor(diskPath: string, instanceName: string): string
	if script == nil then
		local text = readDisk(diskPath)
		if text == nil then
			error("could not read " .. diskPath)
		end
		return text
	end
	return readRoblox(instanceName)
end

function DesignTables.petRows(): { { [string]: string } }
	if petsCache == nil then
		petsCache = parseCsv(textFor(PETS_DISK, PETS_VALUE))
	end
	return petsCache
end

function DesignTables.growth(): { level_growth_mult: number, gold_mult: number, max_level: number }
	if growthCache ~= nil then
		return growthCache
	end
	local params = {}
	for _, row in parseCsv(textFor(GROWTH_DISK, GROWTH_VALUE)) do
		local name = row.param
		if name == nil or name == "" then
			error("growth csv row is missing param")
		end
		if params[name] ~= nil then
			error("duplicate growth param " .. name)
		end
		params[name] = row.value
	end
	local function must(name: string): number
		local raw = params[name]
		local value = if raw == nil then nil else tonumber(raw)
		if value == nil or value ~= value then
			error("growth csv missing number " .. name)
		end
		return value
	end
	growthCache = {
		level_growth_mult = must("level_growth_mult"),
		gold_mult = must("gold_mult"),
		max_level = must("max_level"),
	}
	return growthCache
end

function DesignTables.overlayPets(list: { any }, byId: { [string]: any })
	local seen = {}
	for _, row in DesignTables.petRows() do
		local petId = row.pet_id
		if petId == nil or petId == "" then
			error("pet csv row is missing pet_id")
		end
		if seen[petId] then
			error("duplicate pet csv id " .. petId)
		end
		seen[petId] = true
		local pet = byId[petId]
		if pet == nil then
			error("pet csv id is not in Pets.lua: " .. petId)
		end
		local className = row.range_class
		local ranged = RANGED_CLASSES[className] == true
		if className ~= "Melee" and not ranged then
			error(petId .. " range_class is not Melee or a ranged class")
		end
		local reach = tonumber(row.attack_range)
		if reach == nil then
			error(petId .. " attack_range is not a number")
		end
		pet.range_class = className
		pet.attack_range = reach
	end
	for _, pet in list do
		if pet.enabled == true and pet.attack_range == nil then
			error(pet.id .. " is enabled but missing from the pet csv")
		end
	end
end

local function roundTo10(value: number): number
	return math.floor(value / 10 + 0.5) * 10
end

-- cost(level) for level >= 2 is base * factor^(level-2), rounded to 10.
-- Level 1 is 0. The factor is whichever value in 1.25..1.35 reproduces the csv.
function DesignTables.upgrade(): {
	level_cost_factor: number,
	max_level: number,
	cost: (number) -> number,
	costWithMult: (number, number) -> number,
	cumulative: (number) -> number,
}
	if upgradeCache ~= nil then
		return upgradeCache
	end
	local costs: { [number]: number } = {}
	local listedCum: { [number]: number } = {}
	local highest = 0
	for _, row in parseCsv(textFor(UPGRADE_DISK, UPGRADE_VALUE)) do
		local level = tonumber(row.level)
		local cost = tonumber(row.cost_gold)
		local cum = tonumber(row.cum_gold)
		if level == nil or cost == nil or cum == nil or level ~= math.floor(level) or level < 1 then
			error("upgrade csv row needs integer level, cost_gold, and cum_gold")
		end
		if costs[level] ~= nil then
			error("duplicate upgrade level " .. tostring(level))
		end
		costs[level] = cost
		listedCum[level] = cum
		if level > highest then
			highest = level
		end
	end
	if highest < 2 or costs[1] ~= 0 then
		error("upgrade csv must start at level 1 with cost 0")
	end
	for level = 1, highest do
		if costs[level] == nil then
			error("upgrade csv is missing level " .. tostring(level))
		end
	end
	local base = costs[2]
	if type(base) ~= "number" or base <= 0 then
		error("upgrade csv level 2 cost must be the formula base")
	end
	local matched = nil
	for step = 125, 135 do
		local factor = step / 100
		local ok = true
		for level = 2, highest do
			local expected = roundTo10(base * (factor ^ (level - 2)))
			if expected ~= costs[level] then
				ok = false
				break
			end
		end
		if ok then
			if matched ~= nil then
				error("more than one LEVEL_COST_FACTOR matches the upgrade csv")
			end
			matched = factor
		end
	end
	if matched == nil then
		error("upgrade csv does not match base * F^(level-2) rounded to 10 for F in 1.25..1.35")
	end
	local running = 0
	local cumulative: { [number]: number } = {}
	for level = 1, highest do
		running += costs[level]
		if listedCum[level] ~= running then
			error("upgrade csv cum_gold at level " .. tostring(level) .. " is not the running total")
		end
		cumulative[level] = running
	end
	upgradeCache = {
		level_cost_factor = matched,
		max_level = highest,
		cost = function(level: number): number
			local value = costs[level]
			if value == nil then
				error("no upgrade cost for level " .. tostring(level))
			end
			return value
		end,
		-- Multiplier hits the unrounded value, then rounds to 10. For mult 1.0
		-- this is the csv cost (the csv was checked against that formula above).
		costWithMult = function(level: number, mult: number): number
			local value = costs[level]
			if value == nil then
				error("no upgrade cost for level " .. tostring(level))
			end
			if mult == 1 or level == 1 then
				return value
			end
			return roundTo10(base * (matched ^ (level - 2)) * mult)
		end,
		cumulative = function(level: number): number
			local value = cumulative[level]
			if value == nil then
				error("no upgrade total for level " .. tostring(level))
			end
			return value
		end,
	}
	return upgradeCache
end

return DesignTables
