--@name NFSC police main
--@shared
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_util.lua as nfsc_util.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_chassis.lua as nfsc_chassis.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_camera.lua as nfsc_camera.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_render.lua as nfsc_render.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_draw.lua as nfsc_draw.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_body.lua as nfsc_body.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_post.lua as nfsc_post.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_dl.lua as nfsc_dl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_ai.lua as nfsc_police_ai.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_draw.lua as nfsc_police_draw.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_cl.lua as nfsc_police_cl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_sv.lua as nfsc_police_sv.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_nav.lua as nfsc_police_nav.lua
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Carbon's police cars on a chip of their own (nfsc_police.lua passes only its choices). Reuses the NFSC chip's
-- libraries: the chassis (nfsc_chassis), render state and car draw (nfsc_render / nfsc_draw), the body (nfsc_body,
-- one shared build per model), the lightbar flares (nfsc_post) and the downloads (nfsc_dl) of the same hosted data.
-- New: the pursuit AI (nfsc_police_ai), navmesh routes (nfsc_police_nav, server), the shared-body instances and sirens (nfsc_police_draw), the client / server.

local DEFAULTS = {
    CAR = "copmidsize",
    BASE = "https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/data/",
    UNITS = 41.99,                                         -- Source units per metre (as the NFSC chip)
    GROUND = "trace",
    MAX_COPS = 4,                                          -- police cars at once (the owner's CPU: a chassis each; holograms)
    PATROL = 1,                                            -- cars patrolling round the chip while nobody is chased
    PATROL_RADIUS = 120,                                   -- m round the chip
    TARGET = "drivers",                                    -- "drivers": players in a vehicle (NFSC cars included); "all": everyone
    CHASE_OWNER = true,                                    -- the chip owner can be chased too
    SPEED_LIMIT = 22,                                      -- m/s (~80 km/h): a driver seen above this starts a pursuit
    SIGHT = 90,                                            -- m: how far a police car notices a speeder
    HEAT = 1,                                              -- the first pursuit's heat level (1..5)
    MAX_HEAT = 5,                                          -- the heat stops rising here (the game's 1..5 tables are ported)
    NAVMESH = true,                                        -- routes over the map's navmesh when it has one (false: straight + wall avoidance)
    FLARES_PER_CAR = 16,                                   -- light flare holograms per car at most (200 holograms per owner)
    -- the look (as the NFSC chip's DEFAULTS)
    CUBEMAP = "matsys_regressiontest/cubemap",
    REFLECT = 0.12, PAINT_REFLECT = 0.25, REFLECT_FLOOR = 0.25, RIM = 1, RIM_EXP = 8, GLOSS = 5,
    FRESNEL = { 0.25, 0.6, 1.0 }, ENV_FRESNEL = 1,
}

return function(choices) for _ in next, NOJIT do end
    local CONFIG = {}
    for k, v in pairs(DEFAULTS) do for _ in next, NOJIT do end CONFIG[k] = v end
    for k, v in pairs(choices or {}) do for _ in next, NOJIT do end CONFIG[k] = v end
    if SERVER then require("nfsc_police_sv.lua")(CONFIG) else require("nfsc_police_cl.lua")(CONFIG) end
end
