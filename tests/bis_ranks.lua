local GP = ...
local unpack = table.unpack or unpack
assert(shippedfile("GearPilotPro/Data/BiSRanks.lua"))("GearPilotPro", GP)
local data = GP.BiSData
local reference = GP.Profiles.Reference()
assert(#data.profiles == #reference and #reference == 28 and data.preRaidItems > 1000)
for i, row in ipairs(reference) do
    assert(data.profiles[i][1] == row.class and data.profiles[i][2] == row.profile.bisSpec)
end
assert(type(data.sims) == "table", "The WoWSims ranks ship with the GearPilot ranks")
for _, index in ipairs({data, data.sims}) do
    for _, faction in ipairs({"Alliance", "Horde"}) do
        local seen, heads = {}, {}
        for id, rows in pairs(index[faction]) do
            assert(id > 0)
            local profiles = {}
            for _, row in ipairs(rows) do
                local profile, slot, pre, raid = unpack(row)
                assert(reference[profile] and (GP.Planner.slotNames[slot] or slot == 19))
                assert(slot ~= 12 and slot ~= 14 and (pre > 0 or raid > 0))
                assert(pre >= 0 and pre <= 3 and raid >= 0 and raid <= 3)
                assert(raid == 0 or data.raidDrops > 0)
                assert(id ~= 18404 or pre == 0, "Onyxia's quest reward needs raid loot")
                local profileSlot = profile * 100 + slot
                assert(not profiles[profileSlot], "One record per item, spec and slot")
                profiles[profileSlot] = true
                for phase, rank in ipairs({pre, raid}) do
                    if rank > 0 then
                        local key = ("%d:%d:%d"):format(profileSlot, phase, rank)
                        assert(not seen[key], "One item per rank in each phase, spec and slot")
                        seen[key] = id
                    end
                end
                if slot == 1 and pre > 0 then heads[profile] = (heads[profile] or 0) + 1 end
            end
        end
        for i = 1, #reference do assert(heads[i] == 3, "All reference builds have a Pre-Raid top three") end
    end
end
print("PASS: BiS snapshot across all 28 profiles, both factions and both scorings")
