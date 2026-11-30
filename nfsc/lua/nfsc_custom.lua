--@name NFSC customization helpers
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_custom.js (SPEC.md 20.2-20.4): the light-material blend 0x739AB0, the shader
-- constants 0x71E030 and the paint record 0x7D2E60 -> 0x7D2C00 (doubles with float32 stores, as tools/lightmat.py).
-- A record is its 32-bit words (w[k + 1] = the dword at byte offset 4k), read and written as f32.
-- (The JS's compositeRim, the rim paint's CPU pixel pass, has no Lua port: the chip paints rims with render-target
-- blends, nfsc_body.lua.)

local U = require("nfsc_util.lua")
local f32 = U.f32
local M = {}

local function rec(hex) for _ in next, NOJIT do end                                    -- record bytes -> words
    local w = {}
    for i = 1, #hex - 7, 8 do for _ in next, NOJIT do end
        local b0, b1, b2, b3 = tonumber(string.sub(hex, i, i + 1), 16), tonumber(string.sub(hex, i + 2, i + 3), 16),
            tonumber(string.sub(hex, i + 4, i + 5), 16), tonumber(string.sub(hex, i + 6, i + 7), 16)
        w[#w + 1] = b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
    end
    return w
end
local function g(r, o) for _ in next, NOJIT do end return U.bitsF32(r[o / 4 + 1] or 0) end
M.rec, M.g = rec, g

-- 0x739AB0(dst, a, b, t): t clamped to [0, 1]; plain fields lerped, colour triples premultiplied by their scale
function M.blend(a, b, t) for _ in next, NOJIT do end
    if not (t > 0) then t = 0 elseif 1 < t then t = 1 end
    local out = {}
    for i = 1, #a do for _ in next, NOJIT do end out[i] = a[i] end
    local function put(o, v) for _ in next, NOJIT do end out[o / 4 + 1] = U.f32Bits(v) end
    for _, o in ipairs({ 0x54, 0x58, 0x5C, 0x60, 0x84, 0x88, 0x8C, 0x90, 0x94, 0xB8, 0xBC, 0xC0, 0xE4, 0xE8 }) do for _ in next, NOJIT do end
        put(o, g(a, o) + (g(b, o) - g(a, o)) * t)
    end
    for _, sf in ipairs({ { 0x64, 0x68 }, { 0x74, 0x78 }, { 0x98, 0x9C }, { 0xA8, 0xAC }, { 0xC4, 0xC8 }, { 0xD4, 0xD8 } }) do for _ in next, NOJIT do end
        local sc, first = sf[1], sf[2]
        for k = 0, 2 do for _ in next, NOJIT do end
            local o = first + 4 * k
            local x, y = g(a, o) * g(a, sc), g(b, o) * g(b, sc)
            put(o, x + (y - x) * t)
        end
        put(sc, 1)
    end
    return out
end
-- 0x71E030: shader vectors of one record
function M.constants(r, k) for _ in next, NOJIT do end
    local function m(o) for _ in next, NOJIT do end return g(r, o) end
    local K = k.K
    local dmin = { f32(m(0x68) * m(0x64)), f32(m(0x6C) * m(0x64)), f32(m(0x70) * m(0x64)), m(0x84) }
    local drng = { f32(m(0x78) * m(0x74) - dmin[1]), f32(m(0x7C) * m(0x74) - dmin[2]), f32(m(0x80) * m(0x74) - dmin[3]), f32(m(0x88) - m(0x84)) }
    local smin = { f32(K * m(0x9C) * m(0x98)), f32(K * m(0xA0) * m(0x98)), f32(K * m(0xA4) * m(0x98)), 0 }
    local srng = { f32(K * m(0xAC) * m(0xA8) - smin[1]), f32(K * m(0xB0) * m(0xA8) - smin[2]), f32(K * m(0xB4) * m(0xA8) - smin[3]), 0 }
    local emin = { f32(m(0xC8) * m(0xC4) * k.half), f32(m(0xCC) * m(0xC4) * k.half), f32(m(0xD0) * m(0xC4) * k.half), 0 }
    local erng = { f32(m(0xD8) * m(0xD4) * k.half - emin[1]), f32(m(0xDC) * m(0xD4) * k.half - emin[2]), f32(m(0xE0) * m(0xD4) * k.half - emin[3]), 0 }
    local c58 = m(0x58) > k.lo and m(0x58) or k.lo
    local cbc = m(0xBC) > k.lo and m(0xBC) or k.lo
    return { cvDiffuseMin = dmin, cvDiffuseRange = drng, cvSpecularMin = smin, cvSpecularRange = srng,
        cvEnvmapMin = emin, cvEnvmapRange = erng, cfSpecularPower = m(0x8C),
        cvPowers = { m(0x54), m(0x8C), m(0xB8), 0 }, cvClampAndScales = { m(0x58), m(0xBC), f32(k.one / c58), f32(k.one / cbc) },
        cvFlakes = { m(0x5C), m(0x90), m(0xE4), f32(m(0xE8) - m(0xE4)) }, cvVinylScales = { m(0x60), m(0x94), m(0xC0), 0 } }
end
-- 0x7D2C00(group, swatch, t3, t4): nil when any of the four materials is missing (0x7D2E60 fails)
function M.paintRecord(body, group, swatch, t3, t4) for _ in next, NOJIT do end
    local P = body.options.paint
    local G, S
    for _, x in ipairs(P.groups) do for _ in next, NOJIT do end if x.part == group then G = x; break end end
    for _, x in ipairs(P.swatches) do for _ in next, NOJIT do end if x.part == swatch then S = x; break end end
    if not G or not S then return nil end
    local function mat(k) for _ in next, NOJIT do end return U.key(G.mats, k) end      -- keyed by the material name hash (hex text)
    local hs = { mat(P.mat0), mat(P.mat1), mat(S.a), mat(S.b) }
    for _, h in ipairs(hs) do for _ in next, NOJIT do end if not h or not U.key(body.materials, h) then return nil end end
    local R = {}
    for i, h in ipairs(hs) do for _ in next, NOJIT do end R[i] = rec(U.key(body.materials, h).record_hex) end
    local r = M.blend(R[3], R[4], S.blend)
    r = M.blend(R[1], r, t3)
    r = M.blend(R[2], r, t4)
    return r
end
-- 0x4AE930: the saved bytes -> blend weights
function M.tFromBytes(body, b4, b5) for _ in next, NOJIT do end
    local k = body.options.paint.t_bytes
    return f32(1 - f32(b4 * k.t3)), f32(1 - f32(b5 * k.t4))
end
return M
