--!strict
-- M0 save + incubator. Run: lune run tests/m0_save_incubator.luau
local Factory = require("../src/ReplicatedStorage/Shared/ProfileFactory")
local Incubator = require("../src/ReplicatedStorage/Shared/Incubator")
local SaveStore = require("../src/Server/SaveStore")
local flags = require("../src/ReplicatedStorage/Config/FeatureFlags")

local failed = 0
local function check(name: string, cond: boolean)
	print((cond and "PASS " or "FAIL ") .. name)
	if not cond then
		failed += 1
	end
end

local function petsOf(d: any, id: string): number
	local n = 0
	for _, p in d.pets do
		if p.pet_id == id then
			n += 1
		end
	end
	return n
end

local consts = { STARTER_COINS = 10, STARTER_TOKENS = 5 }

-- fake DataStore with UpdateAsync semantics (nil return = cancel)
local function fakeDs()
	local t: any = {}
	local ds = {}
	function ds:GetAsync(k)
		return t[k]
	end
	function ds:UpdateAsync(k, fn)
		local r = fn(t[k] and table.clone(t[k]) or nil)
		if r ~= nil then
			t[k] = r
		end
		return r
	end
	return ds, t
end

-- 1 M0-01
local p = Factory.new(consts)
check("M0-01 new profile has 2 empty slots", p.incubator.slot_count == 2 and next(p.incubator.slots) == nil)
check("M0-01 carrying_egg placeholder nil", p.carrying_egg == nil)
check("flag MVP_INCUBATOR on", flags.MVP_INCUBATOR == true)

-- 2/3 pack <-> hydrate
local now = 1000
check("incubate ok", (Incubator.incubate(p, 1, "egg_starter", now, "starter")))
local packed = SaveStore.pack(p)
check("pack has incubator", packed.incubator ~= nil and packed.incubator.slots[1].egg_id == "egg_starter")
local h = SaveStore.hydrate(table.clone(packed))
local e = h.incubator.slots[1]
check(
	"roundtrip keeps slot fields",
	e.egg_id == "egg_starter" and e.pool_id == "starter" and e.placed_at == 1000 and e.ready_at == 1060
)
check(
	"hydrate of schema-less table gives empty incubator",
	#SaveStore.hydrate({ pets = {} }).incubator.slots == 0
		and SaveStore.hydrate({ pets = {} }).incubator.slot_count == 2
)

-- 4 SE-02/03: server time only; bad input rejected
check("ready_at server-derived", e.ready_at == now + Incubator.HATCH_SECONDS)
local ok = Incubator.claim(p, 1, now + 5)
check("early claim rejected", not ok and p.incubator.slots[1] ~= nil and #p.pets == 0)
-- forged client fields on the entry are not accepted via API (no params); sanitize drops unknown + type-bad
local forged =
	SaveStore.hydrate({ pets = {}, incubator = { slots = { [1] = { egg_id = "egg_starter", ready_at = "0" } } } })
check("forged non-number ready_at dropped", forged.incubator.slots[1] == nil)
check(
	"bad slot/egg rejected",
	not (Incubator.incubate(p, 3, "egg_starter", now))
		and not (Incubator.incubate(p, 2, "nope", now))
		and not (Incubator.incubate(p, 1, "egg_starter", now))
)

-- 5 claim
local ok2, _, pet = Incubator.claim(p, 1, now + 60)
check("claim at ready succeeds, adds pet", ok2 and pet ~= nil and #p.pets == 1 and p.incubator.slots[1] == nil)
local ok3, why = Incubator.claim(p, 1, now + 999)
check("no double claim", not ok3 and why == "empty_slot" and #p.pets == 1)

-- 6 session lock
local ds, raw = fakeDs()
local A = SaveStore.new(ds, "A", function()
	return 1
end)
local B = SaveStore.new(ds, "B", function()
	return 2
end)
local data = A.load("p_1")
check("fresh load -> nil data, ok", data == nil)
local prof = Factory.new(consts)
Incubator.incubate(prof, 1, "egg_starter", 0)
check("A saves", A.save("p_1", prof))
local da = A.load("p_1")
local db = B.load("p_1") -- takeover
check("both sessions saw the one egg", da.incubator.slots[1] ~= nil and db.incubator.slots[1] ~= nil)
-- A and B both claim in-memory, both try to save
Incubator.claim(da, 1, 9999)
Incubator.claim(db, 1, 9999)
local savedA = A.save("p_1", da)
local savedB = B.save("p_1", db)
check("stale session write refused, new owner ok", savedA == false and savedB == true)
local final = SaveStore.hydrate(raw.p_1.data)
check("exactly one pet from the egg, no dup", petsOf(final, "pet_01") == 1 and final.incubator.slots[1] == nil)
check("store without DataStore refuses save", SaveStore.new(nil, "C", os.time).save("p_1", prof) == false)

print(failed == 0 and "ALL PASS" or ("FAILED " .. failed))
if failed > 0 then
	error("m0 failed")
end
