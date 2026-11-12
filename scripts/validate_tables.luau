--!strict
-- CSV checks. Run: lune run scripts/validate_tables.luau
--
-- design/tables/MVP-pets.csv is the pet table. range_class and attack_range
-- are the columns that are checked. base_range is obsolete and ignored.
-- Classes: Melee, Ranged, RangedAoE, RangedLong.
-- Melee attack_range is inclusive 6..10. The three ranged classes need
-- attack_range >= 22. The table must contain both a melee row and a ranged
-- row. Shared attack_range values are allowed.
--
-- design/tables/MVP-成长公式-给工程.csv supplies the growth parameters.
-- Attack at level n is base_atk * level_growth_mult^(n-1), for levels
-- 1..max_level. The same pet must be strictly increasing. Gold attack
-- (times gold_mult) must be >= normal attack at the same level.
-- The numbers below are the rule. The formula file has to match them.

local fs = require("@lune/fs")
local process = require("@lune/process")

local MELEE_RANGE_MIN = 6
local MELEE_RANGE_MAX = 10
local RANGED_RANGE_MIN = 22
local LEVEL_GROWTH_MULT = 1.18
local GOLD_MULT = 1.25
local NORMAL_MULT = 1
local MAX_LEVEL = 10

local PETS_CSV = "design/tables/MVP-pets.csv"
local FORMULA_CSV = "design/tables/MVP-成长公式-给工程.csv"

-- Rarity column in MVP-pets.csv. Must be one of these; Lua config
-- (Pets.lua) and Constants.RARITY_UPGRADE_MULT use the same names.
local KNOWN_RARITIES = { Common = true, Rare = true, Epic = true, Legendary = true }
local EXPECTED_RARITY = { pet_04 = "Rare", pet_05 = "Rare", pet_06 = "Epic", pet_07 = "Epic", pet_08 = "Legendary" }

local CLASS_MELEE = "Melee"
local RANGED_CLASSES = { Ranged = true, RangedAoE = true, RangedLong = true }
local PET_ID_COLUMN = "pet_id"
local RANGE_CLASS_COLUMN = "range_class"
local ATTACK_RANGE_COLUMN = "attack_range"
local BASE_ATK_COLUMN = "base_atk"

type Record = { [string]: string }

local function trim(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function parseNumber(raw: string): number?
	local value = tonumber(raw)
	if value == nil or value ~= value then
		return nil
	end
	return value
end

local function splitCsvLine(line: string): ({ string }?, string?)
	local fields = {}
	local i = 1
	local length = #line
	while i <= length do
		if string.sub(line, i, i) == '"' then
			i += 1
			local chunks = {}
			local closed = false
			while i <= length do
				local char = string.sub(line, i, i)
				if char == '"' then
					if string.sub(line, i + 1, i + 1) == '"' then
						table.insert(chunks, '"')
						i += 2
					else
						i += 1
						closed = true
						break
					end
				else
					table.insert(chunks, char)
					i += 1
				end
			end
			if not closed then
				return nil, "unclosed quote"
			end
			table.insert(fields, table.concat(chunks))
			if i <= length then
				if string.sub(line, i, i) ~= "," then
					return nil, "trailing characters after a quoted field"
				end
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
	return fields, nil
end

local function parseCsv(text: string): ({ string }?, { Record }?, { string })
	local errors = {}
	if string.sub(text, 1, 3) == "\239\187\191" then
		text = string.sub(text, 4)
	end
	text = string.gsub(text, "\r\n", "\n")
	text = string.gsub(text, "\r", "\n")

	local headers = nil
	local records = {}
	local lineNumber = 0
	for line in string.gmatch(text .. "\n", "(.-)\n") do
		lineNumber += 1
		if line == "" then
			continue
		end
		local fields, splitError = splitCsvLine(line)
		if fields == nil then
			table.insert(errors, "line " .. tostring(lineNumber) .. ": " .. (splitError or "bad csv"))
			return nil, nil, errors
		end
		if headers == nil then
			headers = {}
			local seen = {}
			for _, field in fields do
				local name = trim(field)
				if name == "" then
					table.insert(errors, "empty header column")
					return nil, nil, errors
				end
				if seen[name] then
					table.insert(errors, "duplicate header " .. name)
					return nil, nil, errors
				end
				seen[name] = true
				table.insert(headers, name)
			end
		elseif #fields ~= #headers then
			table.insert(
				errors,
				"line "
					.. tostring(lineNumber)
					.. " has "
					.. tostring(#fields)
					.. " fields, header has "
					.. tostring(#headers)
			)
		else
			local record: Record = {}
			for index, name in headers do
				record[name] = trim(fields[index])
			end
			table.insert(records, record)
		end
	end
	if headers == nil then
		table.insert(errors, "csv has no header")
		return nil, nil, errors
	end
	return headers, records, errors
end

local function hasColumn(headers: { string }, name: string): boolean
	for _, header in headers do
		if header == name then
			return true
		end
	end
	return false
end

local function isRangedClass(className: string): boolean
	return RANGED_CLASSES[className] == true
end

local function attackAtLevel(baseAtk: number, level: number, growth: number): number
	return baseAtk * (growth ^ (level - 1))
end

local function checkRange(label: string, headers: { string }, records: { Record }): { string }
	local errors = {}
	if not hasColumn(headers, RANGE_CLASS_COLUMN) then
		table.insert(errors, label .. ": missing column " .. RANGE_CLASS_COLUMN)
	end
	if not hasColumn(headers, ATTACK_RANGE_COLUMN) then
		table.insert(errors, label .. ": missing column " .. ATTACK_RANGE_COLUMN)
	end
	if not hasColumn(headers, RANGE_CLASS_COLUMN) or not hasColumn(headers, ATTACK_RANGE_COLUMN) then
		return errors
	end

	local meleeCount = 0
	local rangedCount = 0
	local seenId = {}
	for index, record in records do
		local petId = record[PET_ID_COLUMN]
		local where = label .. " row " .. tostring(index)
		if petId == nil or petId == "" then
			table.insert(errors, where .. ": missing " .. PET_ID_COLUMN)
		else
			where = label .. " " .. petId
			if seenId[petId] then
				table.insert(errors, where .. ": duplicate " .. PET_ID_COLUMN)
			end
			seenId[petId] = true
		end

		local className = record[RANGE_CLASS_COLUMN] or ""
		local rawRange = record[ATTACK_RANGE_COLUMN] or ""
		local rangeValue = parseNumber(rawRange)
		local melee = className == CLASS_MELEE
		local ranged = isRangedClass(className)
		if not melee and not ranged then
			table.insert(
				errors,
				where .. ": " .. RANGE_CLASS_COLUMN .. " must be Melee, Ranged, RangedAoE, or RangedLong"
			)
		end
		if rangeValue == nil then
			table.insert(errors, where .. ": " .. ATTACK_RANGE_COLUMN .. " is not a number (" .. rawRange .. ")")
		elseif melee and (rangeValue < MELEE_RANGE_MIN or rangeValue > MELEE_RANGE_MAX) then
			table.insert(
				errors,
				where
					.. ": Melee "
					.. ATTACK_RANGE_COLUMN
					.. "="
					.. rawRange
					.. " is outside "
					.. tostring(MELEE_RANGE_MIN)
					.. "-"
					.. tostring(MELEE_RANGE_MAX)
			)
		elseif ranged and rangeValue < RANGED_RANGE_MIN then
			table.insert(
				errors,
				where
					.. ": "
					.. className
					.. " "
					.. ATTACK_RANGE_COLUMN
					.. "="
					.. rawRange
					.. " is below "
					.. tostring(RANGED_RANGE_MIN)
			)
		end
		if melee then
			meleeCount += 1
		elseif ranged then
			rangedCount += 1
		end
	end
	if meleeCount == 0 or rangedCount == 0 then
		table.insert(
			errors,
			label
				.. ": need both Melee and a ranged class (Ranged, RangedAoE, or RangedLong); got melee="
				.. tostring(meleeCount)
				.. " ranged="
				.. tostring(rangedCount)
		)
	end
	return errors
end

local function checkGrowthSeries(
	label: string,
	baseAtk: number,
	growth: number,
	gold: number,
	normal: number,
	maxLevel: number
): { string }
	local errors = {}
	if gold < normal then
		table.insert(
			errors,
			label .. ": gold multiplier " .. tostring(gold) .. " is below normal multiplier " .. tostring(normal)
		)
	end
	if baseAtk <= 0 then
		table.insert(errors, label .. ": base_atk must be > 0 so attack strictly increases")
		return errors
	end
	local previous = nil
	for level = 1, maxLevel do
		local atk = attackAtLevel(baseAtk, level, growth)
		if previous ~= nil and not (atk > previous) then
			table.insert(
				errors,
				label
					.. " level "
					.. tostring(level)
					.. " atk "
					.. tostring(atk)
					.. " is not above level "
					.. tostring(level - 1)
					.. " atk "
					.. tostring(previous)
			)
		end
		local goldAtk = atk * gold
		local normalAtk = atk * normal
		if goldAtk < normalAtk then
			table.insert(
				errors,
				label
					.. " level "
					.. tostring(level)
					.. ": gold atk "
					.. tostring(goldAtk)
					.. " is below normal atk "
					.. tostring(normalAtk)
			)
		end
		previous = atk
	end
	return errors
end

local function formulaParams(records: { Record }): ({ [string]: string }?, { string })
	local errors = {}
	local params = {}
	for index, record in records do
		local name = record.param
		if name == nil or name == "" then
			table.insert(errors, FORMULA_CSV .. " row " .. tostring(index) .. ": missing param")
		elseif params[name] ~= nil then
			table.insert(errors, FORMULA_CSV .. ": duplicate param " .. name)
		else
			params[name] = record.value or ""
		end
	end
	if #errors ~= 0 then
		return nil, errors
	end
	return params, errors
end

local function requireParam(params: { [string]: string }, name: string, expected: number): (number?, { string })
	local raw = params[name]
	if raw == nil then
		return nil, { FORMULA_CSV .. ": missing param " .. name }
	end
	local value = parseNumber(raw)
	if value == nil then
		return nil, { FORMULA_CSV .. ": " .. name .. " is not a number (" .. raw .. ")" }
	end
	if value ~= expected then
		return nil,
			{
				FORMULA_CSV .. ": " .. name .. "=" .. raw .. " does not match the pinned rule " .. tostring(expected),
			}
	end
	return value, {}
end

local function assertEmpty(errors: { string }, label: string): { string }
	if #errors == 0 then
		return {}
	end
	local messages = { "self-test " .. label .. " expected no errors, got " .. tostring(#errors) }
	for _, message in errors do
		table.insert(messages, "  " .. message)
	end
	return messages
end

local function assertHas(errors: { string }, label: string, needle: string): { string }
	for _, message in errors do
		if string.find(message, needle, 1, true) ~= nil then
			return {}
		end
	end
	return { "self-test " .. label .. " expected an error containing '" .. needle .. "'" }
end

local function runSelfTest(): { string }
	local messages = {}
	local headers = { "pet_id", "range_class", "attack_range", "base_range", "base_atk" }
	local okRows = {
		{ pet_id = "pet_01", range_class = "Melee", attack_range = "8", base_range = "1", base_atk = "8" },
		{ pet_id = "pet_02", range_class = "Ranged", attack_range = "28", base_range = "1", base_atk = "14" },
		{ pet_id = "pet_03", range_class = "Ranged", attack_range = "28", base_range = "99", base_atk = "9" },
		{ pet_id = "pet_04", range_class = "RangedAoE", attack_range = "22", base_range = "1", base_atk = "12" },
		{ pet_id = "pet_05", range_class = "Melee", attack_range = "6", base_range = "1", base_atk = "10" },
		{ pet_id = "pet_06", range_class = "RangedLong", attack_range = "36", base_range = "1", base_atk = "16" },
		{ pet_id = "pet_07", range_class = "Melee", attack_range = "10", base_range = "1", base_atk = "13" },
	}
	for _, message in assertEmpty(checkRange("shared", headers, okRows), "shared attack_range") do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("low-melee", headers, {
				{ pet_id = "a", range_class = "Melee", attack_range = "5", base_atk = "8" },
				{ pet_id = "b", range_class = "Ranged", attack_range = "28", base_atk = "8" },
			}),
			"melee below 6",
			"outside"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("high-melee", headers, {
				{ pet_id = "a", range_class = "Melee", attack_range = "11", base_atk = "8" },
				{ pet_id = "b", range_class = "Ranged", attack_range = "28", base_atk = "8" },
			}),
			"melee above 10",
			"outside"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("low-ranged", headers, {
				{ pet_id = "a", range_class = "Melee", attack_range = "8", base_atk = "8" },
				{ pet_id = "b", range_class = "Ranged", attack_range = "21", base_atk = "8" },
			}),
			"ranged below 22",
			"below"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("bad-class", headers, {
				{ pet_id = "a", range_class = "近战", attack_range = "8", base_atk = "8" },
				{ pet_id = "b", range_class = "Ranged", attack_range = "28", base_atk = "8" },
			}),
			"bad class",
			"must be Melee"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("only-melee", headers, {
				{ pet_id = "a", range_class = "Melee", attack_range = "8", base_atk = "8" },
			}),
			"missing ranged",
			"need both"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkRange("only-ranged", headers, {
				{ pet_id = "a", range_class = "RangedAoE", attack_range = "22", base_atk = "8" },
			}),
			"missing melee",
			"need both"
		)
	do
		table.insert(messages, message)
	end

	for _, message in
		assertEmpty(
			checkGrowthSeries("grow", 8, LEVEL_GROWTH_MULT, GOLD_MULT, NORMAL_MULT, MAX_LEVEL),
			"strict growth and gold"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkGrowthSeries("flat", 8, 1, GOLD_MULT, NORMAL_MULT, 3),
			"multiplier 1 is not strict",
			"is not above"
		)
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(checkGrowthSeries("zero", 0, LEVEL_GROWTH_MULT, GOLD_MULT, NORMAL_MULT, 3), "zero atk", "base_atk")
	do
		table.insert(messages, message)
	end
	for _, message in
		assertHas(
			checkGrowthSeries("cheap-gold", 8, LEVEL_GROWTH_MULT, 0.9, NORMAL_MULT, 2),
			"gold below normal",
			"gold"
		)
	do
		table.insert(messages, message)
	end
	return messages
end

local function formatAtk(value: number): string
	return string.format("%.4f", value)
end

local function main(): number
	local errors = runSelfTest()
	if #errors == 0 then
		print("self-test ok")
	end

	if not fs.isFile(PETS_CSV) then
		table.insert(errors, "missing " .. PETS_CSV)
	else
		local headers, records, parseErrors = parseCsv(fs.readFile(PETS_CSV))
		for _, message in parseErrors do
			table.insert(errors, PETS_CSV .. ": " .. message)
		end
		if headers ~= nil and records ~= nil then
			if hasColumn(headers, "base_range") then
				print(PETS_CSV .. ": base_range is present and was not checked")
			end
			for _, message in checkRange(PETS_CSV, headers, records) do
				table.insert(errors, message)
			end
			if not hasColumn(headers, "rarity") then
				table.insert(errors, PETS_CSV .. ": missing column rarity")
			else
				for _, record in records do
					local petId = record[PET_ID_COLUMN] or "?"
					local rarity = record["rarity"] or ""
					if not KNOWN_RARITIES[rarity] then
						table.insert(errors, PETS_CSV .. " " .. petId .. ": unknown rarity '" .. rarity .. "'")
					end
					local expected = EXPECTED_RARITY[petId] or "Common"
					if rarity ~= expected then
						table.insert(errors, PETS_CSV .. " " .. petId .. ": rarity " .. rarity .. ", expected " .. expected)
					end
				end
			end
			if not hasColumn(headers, BASE_ATK_COLUMN) then
				table.insert(errors, PETS_CSV .. ": missing column " .. BASE_ATK_COLUMN)
			else
				local growth = LEVEL_GROWTH_MULT
				local gold = GOLD_MULT
				local maxLevel = MAX_LEVEL
				if not fs.isFile(FORMULA_CSV) then
					table.insert(errors, "missing " .. FORMULA_CSV)
				else
					local formulaHeaders, formulaRows, formulaParseErrors = parseCsv(fs.readFile(FORMULA_CSV))
					for _, message in formulaParseErrors do
						table.insert(errors, FORMULA_CSV .. ": " .. message)
					end
					if formulaHeaders ~= nil and formulaRows ~= nil then
						if not hasColumn(formulaHeaders, "param") or not hasColumn(formulaHeaders, "value") then
							table.insert(errors, FORMULA_CSV .. ": need param and value columns")
						else
							local params, paramErrors = formulaParams(formulaRows)
							for _, message in paramErrors do
								table.insert(errors, message)
							end
							if params ~= nil then
								local growthValue, growthErrors =
									requireParam(params, "level_growth_mult", LEVEL_GROWTH_MULT)
								local goldValue, goldErrors = requireParam(params, "gold_mult", GOLD_MULT)
								local levelValue, levelErrors = requireParam(params, "max_level", MAX_LEVEL)
								for _, message in growthErrors do
									table.insert(errors, message)
								end
								for _, message in goldErrors do
									table.insert(errors, message)
								end
								for _, message in levelErrors do
									table.insert(errors, message)
								end
								if growthValue ~= nil and goldValue ~= nil and levelValue ~= nil then
									growth = growthValue
									gold = goldValue
									maxLevel = levelValue
									print(
										FORMULA_CSV
											.. ": level_growth_mult="
											.. tostring(growth)
											.. " gold_mult="
											.. tostring(gold)
											.. " max_level="
											.. tostring(maxLevel)
									)
								end
							end
						end
					end
				end
				if
					growth == LEVEL_GROWTH_MULT
					and gold == GOLD_MULT
					and maxLevel == MAX_LEVEL
					and fs.isFile(FORMULA_CSV)
				then
					for _, record in records do
						local petId = record[PET_ID_COLUMN] or "?"
						local rawAtk = record[BASE_ATK_COLUMN] or ""
						local baseAtk = parseNumber(rawAtk)
						if baseAtk == nil then
							table.insert(
								errors,
								PETS_CSV .. " " .. petId .. ": base_atk is not a number (" .. rawAtk .. ")"
							)
						else
							for _, message in
								checkGrowthSeries(
									PETS_CSV .. " " .. petId,
									baseAtk,
									growth,
									gold,
									NORMAL_MULT,
									maxLevel
								)
							do
								table.insert(errors, message)
							end
							local levelOne = attackAtLevel(baseAtk, 1, growth)
							local levelLast = attackAtLevel(baseAtk, maxLevel, growth)
							print(
								PETS_CSV
									.. ": "
									.. petId
									.. " base_atk="
									.. rawAtk
									.. " level1="
									.. formatAtk(levelOne)
									.. " level"
									.. tostring(maxLevel)
									.. "="
									.. formatAtk(levelLast)
									.. " gold"
									.. tostring(maxLevel)
									.. "="
									.. formatAtk(levelLast * gold)
							)
						end
					end
				end
			end
		end
	end

	for _, message in errors do
		print(message)
	end
	print("csv errors: " .. tostring(#errors))
	if #errors == 0 then
		return 0
	end
	return 1
end

process.exit(main())
