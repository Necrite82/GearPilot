-- Small hand-made sample in the shape of GearPilotPro/Data/SimRanks.lua.
local _, GP = ...
GP.SimRanks = {
    version = "v0.0.0", date = "2026-12-20",
    trees = {
        ["SHAMAN:Enhancement"] = {
            Horde = {
                pre = { style = { two = 0, one = -2.5 },
                    [1] = { 901,0.6, 902,0, 903,-1, 904,-2, 905,-3 },
                    [11] = { 911,0, 912,0, 913,-0.4 },
                    [16] = { 921,0, 922,-2.5 },
                },
                raid = { style = { two = 0, one = -2.5 },
                    [1] = { 906,0, 902,-1.5 },
                },
            },
        },
    },
    gates = {
        [901] = { "wear", 202, 225 },
        [906] = { "craft", 165, 300 },
    },
}
