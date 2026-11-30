--@name NFSC FE screens
--@shared
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_a.lua as nfsc_fescr_a.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_b.lua as nfsc_fescr_b.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_c.lua as nfsc_fescr_c.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_d.lua as nfsc_fescr_d.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_e.lua as nfsc_fescr_e.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_f.lua as nfsc_fescr_f.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_g.lua as nfsc_fescr_g.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_h.lua as nfsc_fescr_h.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_i.lua as nfsc_fescr_i.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_j.lua as nfsc_fescr_j.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_k.lua as nfsc_fescr_k.lua
--@include https://raw.githubusercontent.com/zaz969/scratchnfsc/main/nfsc/lua/nfsc_fescr_l.lua as nfsc_fescr_l.lua
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js (the game's C++ behind the FEng packages: state managers, screens,
-- the customize session, the FE camera, ExtendedCustomization, the host), SPEC.md 25.11-25.32. Split into parts a..l
-- (JS line ranges in each header) to stay inside Lua's local / upvalue limits; they fill one namespace table S.
-- Paths that are reached but not ported raise (no guessed behaviour), as in the JS.

local S = {}
S.U = require("nfsc_util.lua")
S.FE = require("nfsc_fengine.lua")
S.FP = require("nfsc_feparts.lua")
S.PERF = require("nfsc_perf.lua")
S.CAMM = require("nfsc_camera.lua").M
require("nfsc_fescr_a.lua")(S)
require("nfsc_fescr_b.lua")(S)
require("nfsc_fescr_c.lua")(S)
require("nfsc_fescr_d.lua")(S)
require("nfsc_fescr_e.lua")(S)
require("nfsc_fescr_f.lua")(S)
require("nfsc_fescr_g.lua")(S)
require("nfsc_fescr_h.lua")(S)
require("nfsc_fescr_i.lua")(S)
require("nfsc_fescr_j.lua")(S)
require("nfsc_fescr_k.lua")(S)
require("nfsc_fescr_l.lua")(S)
return S
