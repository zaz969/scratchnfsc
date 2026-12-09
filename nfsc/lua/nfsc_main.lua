--@name NFSC main
--@shared
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_util.lua as nfsc_util.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_chassis.lua as nfsc_chassis.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_camera.lua as nfsc_camera.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_render.lua as nfsc_render.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_draw.lua as nfsc_draw.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_body.lua as nfsc_body.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sculpt.lua as nfsc_sculpt.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_parts.lua as nfsc_parts.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fengine.lua as nfsc_fengine.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_hud.lua as nfsc_hud.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_hudcl.lua as nfsc_hudcl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_feparts.lua as nfsc_feparts.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_perf.lua as nfsc_perf.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_custom.lua as nfsc_custom.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescreens.lua as nfsc_fescreens.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_look.lua as nfsc_look.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_menucl.lua as nfsc_menucl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sfxutil.lua as nfsc_sfxutil.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_carsound.lua as nfsc_carsound.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sfx3d.lua as nfsc_sfx3d.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sfxstate.lua as nfsc_sfxstate.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sfxctl.lua as nfsc_sfxctl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sfxdrv.lua as nfsc_sfxdrv.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sound.lua as nfsc_sound.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_post.lua as nfsc_post.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_particles.lua as nfsc_particles.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_dl.lua as nfsc_dl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_cl.lua as nfsc_cl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_sv.lua as nfsc_sv.lua
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Need for Speed: Carbon's car on a Starfall chip (PORTING_PLAYBOOK.md, CHASSIS_PORT_HANDOFF.md). The game's rules are
-- the JS web port's, ported line for line (nfsc_chassis / camera / render / draw.lua; tools/parity.py checks them).
-- Data per car: <car>.json (tools/export_car.py) and <car>.dat (tools/export_chip.py), read from the chip owner's
-- data/sf_filedata/nfsc/ or downloaded from CONFIG.BASE; the HUD's FEng data hud.dat and the G menu's menu.dat
-- (tools/export_chip_fe.py hud / menu) the same way; the sound files under snd/ (web/bake_sound.js).
-- The chip file (nfsc.lua locally, nfsc_chip.lua when shared: tools/sf_build.py --remote) passes only its choices;
-- everything it leaves out comes from DEFAULTS here, so a data change (BASE) ships with the code that reads it.

local DEFAULTS = {
    CAR = "240sx",                                         -- the car type's export name (web/data/cars.json)
    BASE = "https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/data/",   -- hosted data: one folder updated in place (git keeps the history)
    UNITS = 41.99,                                         -- Source units per metre: a scale choice (playbook Phase 3)
    SEATS = 2,
    SEAT_MODEL = "models/nova/airboat_seat.mdl",
    SEAT_OFFSET = { -0.1, 0.37, 0.15 },                    -- the seat from the car's origin, W metres (forward, left, up): a choice
    GROUND = "trace",                                      -- "trace": Source's world (ground and walls, DEVIATION); "flat": the plane at the chip
    ALL_WHEELS = true,                                     -- all four wheels and brakes always drawn (PORT_EXCEPTIONS 26)
    -- the cubemap the car's paint, chrome and glass reflect: a cubemap texture path. Starfall's materials can't use the
    -- map's nearest cubemap ("env_cubemap" needs the material's load + $flags2), so a fixed one. GMod's own
    -- engine/defaultcubemap is black (32 x 32); HL2's base content has hlmv/cubemap (256, desert sky + horizon: visible
    -- reflections) and matsys_regressiontest/cubemap (512, bright overcast). A map's own: "maps/<map>/c<x>_<y>_<z>"
    -- (gm_construct's are 32 x 32, gm_flatgrass's 256). Look choices tuned in web/gmodsim (2026-12-07):
    CUBEMAP = "matsys_regressiontest/cubemap",             -- (HL2 base, 512: neutral overcast sky, black floor. shadertest_env
                                                           -- / hlmv / editor are one brown dusk desert: streaky orange paint)
    REFLECT = 0.12,                                        -- cubemap reflection strength of chrome / glass (finishes without gloss), x the
                                                           -- game's (this cube is ~10x the desert's light)
    PAINT_REFLECT = 0.25,                                  -- the same for paint (finishes with gloss), on the brightest colours: the
                                                           -- reflection follows each pixel's lightness (nfsc_body.lua paintRect mask), as
                                                           -- an added reflection reads as chrome on black and vanishes on white
    REFLECT_FLOOR = 0.25,                                  -- the share of PAINT_REFLECT black keeps (0.06: dark paint stays dark; GMod
                                                           -- ignores $envmapfresnel, seen 2026-12-08, so no face-on / edge difference)
    RIM = 1,                                               -- $rimlightboost on paint: Source's Fresnel rim (the map's ambient light at grazing
                                                           -- angles) stands in for the edge reflection
    RIM_EXP = 8,                                           -- $rimlightexponent (the lights' rim highlight)
    GLOSS = 5,                                             -- highlight (phong) strength, x the first guess
    FRESNEL = { 0.25, 0.6, 1.0 },                          -- $phongfresnelranges: x facing, y middle, z grazing (1 1 1 = none). The
                                                           -- old 1.1 / 0.6 / 1.0 meant 1.1 x FACING: dark paint read as chrome
    ENV_FRESNEL = 1,
    -- metallic flakes (the game's flake volume as a normal map, tools/export_chip_flakes.py; tuned in web/gmodsim
    -- 2026-12-08):
    FLAKE_STYLE = "sparkle",                               -- "sparkle": smooth clear coat + an additive pass of single flake
                                                           -- glints (a material and hologram more per flaked paint); "game":
                                                           -- the game's way, every flake jitters the paint's one highlight
                                                           -- (in Source it reads as grain, and its flakes can't be scaled:
                                                           -- the page's texel size)
    FLAKE = 4,                                             -- flake tilt x the game's per paint (cvFlakes.y); 0 = none
    FLAKE_MM = 1.6,                                        -- flake size in mm (the game's: 1/20 m over 32 voxels); bigger stays
                                                           -- visible farther away (the mips flatten them), coarser
    FLAKE_SPARK = 1,                                       -- "sparkle": glint strength x the paint's highlight colour
    FLAKE_SPARK_EXP = 4,                                   -- "sparkle": glint exponent x the paint's (sharper, fewer glints)                                       -- $envmapfresnel: the reflection follows FRESNEL too (0 = flat; no effect in GMod)
}

return function(choices) for _ in next, NOJIT do end
    local CONFIG = {}
    for k, v in pairs(DEFAULTS) do for _ in next, NOJIT do end CONFIG[k] = v end
    for k, v in pairs(choices or {}) do for _ in next, NOJIT do end CONFIG[k] = v end
    if SERVER then require("nfsc_sv.lua")(CONFIG) else require("nfsc_cl.lua")(CONFIG) end
end
