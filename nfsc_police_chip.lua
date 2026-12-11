--@name NFSC police
--@author
--@shared
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_body.lua as nfsc_body.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_camera.lua as nfsc_camera.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_chassis.lua as nfsc_chassis.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_dl.lua as nfsc_dl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_draw.lua as nfsc_draw.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_ai.lua as nfsc_police_ai.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_cl.lua as nfsc_police_cl.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_draw.lua as nfsc_police_draw.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_main.lua as nfsc_police_main.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_nav.lua as nfsc_police_nav.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_police_sv.lua as nfsc_police_sv.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_render.lua as nfsc_render.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_util.lua as nfsc_util.lua
-- Need for Speed: Carbon's police on a Starfall chip: the chip file (its choices only; the code and every default live in
-- nfsc_police_main.lua). Place it anywhere: it needs no NFSC car chip. Its police cars patrol around the chip and
-- chase drivers (any vehicle, NFSC car chips included) as Carbon's cops do. Only the chip owner's client runs their AI
-- and physics; everyone else just draws them. tools/sf_build.py --remote turns this file into nfsc_police_chip.lua.
-- Owner chat: !cops (help), !cops chase <name>, !cops heat <1-5>, !cops spawn, !cops rhino, !cops clear, !cops stop.
-- "The user materials limit has been reached"? Each viewer can raise their own in their console (saved; default
-- 40, -1 = no limit), then restart the chip: sf_render_usermaterials_max_cl 128

local CONFIG = {                                           -- any key of nfsc_police_main.lua's DEFAULTS can be set here
    -- CAR = "copmidsize",                                 -- one model only (copmidsize, copsporthench, copsuv, ...); unset: by the heat
    -- COP_HEALTH = 1,                                     -- damage the police cars stand before they are disabled
    -- RHINO = true,                                       -- heat 3+: the head-on SUV
    -- MAX_COPS = 4,
    -- TARGET = "drivers",                                 -- "drivers": players in a vehicle; "all": everyone
    -- CHASE_OWNER = true,
}

require("nfsc_police_main.lua")(CONFIG)
