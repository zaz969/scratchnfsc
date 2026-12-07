--@name NFSC look (client)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The customize record's LOOK (what every client shows of it): its wire form and its application to the body. Split from
-- nfsc_menucl.lua so a client that never opens the G menu does not load the menu / FE code (CPU time, user 2026-12-06).
local U = require("nfsc_util.lua")
local f32 = U.f32
local band = bit.band

local M = {}
local function u8(v) for _ in next, NOJIT do end return string.char(band(v, 255)) end
local function u16(v) for _ in next, NOJIT do end return string.char(band(v, 255), band(bit.rshift(v, 8), 255)) end
local function i32(v) for _ in next, NOJIT do end v = bit.tobit(v); return string.char(band(v, 255), band(bit.rshift(v, 8), 255), band(bit.rshift(v, 16), 255), band(bit.rshift(v, 24), 255)) end
local function fl(v) for _ in next, NOJIT do end return i32(U.f32Bits(v)) end

-- 1178 bytes + the layers: i32 tint part, i32 swatch, i32 group, u8 b4, u8 b5, f32 ride height, 7 x (u8 level, u8 code),
-- 106 x u16 part per slot 0..0x69 (0xFFFF = none), paint entry 1 (i32 swatch, i32 group, u8 b4, u8 b5),
-- 21 x 11 f32 Autosculpt values; u8 layer count, per layer as M.encode writes it (37 bytes)
local NONE = 0xFFFF
function M.encodeLook(L) for _ in next, NOJIT do end
    local o = { i32(L.tint), i32(L.swatch), i32(L.group), u8(L.b4), u8(L.b5), fl(L.h468) }
    for t = 0, 6 do for _ in next, NOJIT do end o[#o + 1] = u8(L.pairs[t][1]); o[#o + 1] = u8(L.pairs[t][2]) end
    for s = 0, 0x69 do for _ in next, NOJIT do end local p = L.slots and L.slots[s]; o[#o + 1] = u16(p or NONE) end
    local e = L.paint1 or { swatch = -1, group = -1, b4 = 0, b5 = 0 }
    o[#o + 1] = i32(e.swatch); o[#o + 1] = i32(e.group); o[#o + 1] = u8(e.b4); o[#o + 1] = u8(e.b5)
    for r = 0, 20 do for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end o[#o + 1] = fl(L.sculpt and L.sculpt[r][z] or 0) end end
    local V = L.vinyl or {}
    o[#o + 1] = u8(#V)
    for _, Ly in ipairs(V) do for _ in next, NOJIT do end
        o[#o + 1] = i32(Ly.part or -1); o[#o + 1] = u16(Ly.x); o[#o + 1] = u16(Ly.y)
        o[#o + 1] = u8(Ly.a); o[#o + 1] = u8(Ly.b); o[#o + 1] = u8(Ly.sx); o[#o + 1] = u8(Ly.sy); o[#o + 1] = u8(Ly.mirror)
        for _, c in ipairs(Ly.colours) do for _ in next, NOJIT do end o[#o + 1] = i32(c.part or -1); o[#o + 1] = u8(c.b1); o[#o + 1] = u8(c.b2) end
    end
    return table.concat(o)
end
function M.decodeLook(s) for _ in next, NOJIT do end
    local L = { tint = U.i32(s, 0), swatch = U.i32(s, 4), group = U.i32(s, 8), b4 = string.byte(s, 13), b5 = string.byte(s, 14),
        h468 = U.rf32(s, 14), pairs = {}, slots = {} }
    for t = 0, 6 do for _ in next, NOJIT do end L.pairs[t] = { string.byte(s, 19 + 2 * t), string.byte(s, 20 + 2 * t) } end
    for k = 0, 0x69 do for _ in next, NOJIT do end local p = U.u16(s, 32 + 2 * k); if p ~= NONE then L.slots[k] = p end end
    L.paint1 = { swatch = U.i32(s, 244), group = U.i32(s, 248), b4 = string.byte(s, 253), b5 = string.byte(s, 254) }
    L.sculpt = {}
    local o = 254
    for r = 0, 20 do for _ in next, NOJIT do end local t = {}; for z = 0, 10 do for _ in next, NOJIT do end t[z] = U.rf32(s, o); o = o + 4 end; L.sculpt[r] = t end
    L.vinyl = {}
    if #s > o then
        local nl = string.byte(s, o + 1); o = o + 1
        local function opt(v) for _ in next, NOJIT do end if v < 0 then return nil end return v end
        for k = 1, nl do for _ in next, NOJIT do end
            local Ly = { part = opt(U.i32(s, o)), x = U.i16(s, o + 4), y = U.i16(s, o + 6), a = string.byte(s, o + 9),
                b = string.byte(s, o + 10), sx = string.byte(s, o + 11), sy = string.byte(s, o + 12), mirror = string.byte(s, o + 13), colours = {} }
            o = o + 13
            for c = 1, 4 do for _ in next, NOJIT do end Ly.colours[c] = { part = opt(U.i32(s, o)), b1 = string.byte(s, o + 5), b2 = string.byte(s, o + 6) }; o = o + 6 end
            L.vinyl[k] = Ly
        end
    end
    return L
end
-- the look onto the body (body.json of the chip body): returns colours changed, ride height changed
function M.applyLook(body, L, custom) for _ in next, NOJIT do end
    local changed, recoloured = false, false
    local T = body.options and body.options.tint
    if T and L.tint >= 0 then
        for _, o in ipairs(T.parts) do for _ in next, NOJIT do end
            if o.part == L.tint then
                if U.key(body.cri_materials, "408") ~= o.material then body.cri_materials["408"] = o.material; changed = true end
                break
            end
        end
    end
    if L.swatch >= 0 and L.group >= 0 and body.options and body.options.paint then
        local k = L.group .. ":" .. L.swatch .. ":" .. L.b4 .. ":" .. L.b5
        if body._paintKey ~= k then
            local t3, t4 = f32(1.0 - f32(L.b4 * 0.0714285746216774)), f32(1.0 - f32(L.b5 * 0.1111111119389534))
            local r = custom.paintRecord(body, L.group, L.swatch, t3, t4)
            if r then
                body._paintKey = k
                if body.cri_materials["400"] ~= "ride+0x280" or not body.ride_paint then changed = true end   -- (another source: a rebuild)
                body.ride_paint = body.ride_paint or {}
                body.ride_paint.constants = custom.constants(r, body.lightmat_k)
                body.cri_materials["400"] = "ride+0x280"
                recoloured = true
            end
        end
    end
    local rideChanged = (body.ride480 or 0) ~= L.h468
    body.ride480 = L.h468
    return changed, rideChanged, recoloured
end
-- the pairs differ from the ones the car was built with
function M.samePairs(a, b) for _ in next, NOJIT do end
    for t = 0, 6 do for _ in next, NOJIT do end
        local x, y = a and a[t] or { 0, 0 }, b and b[t] or { 0, 0 }
        if x[1] ~= y[1] or x[2] ~= y[2] then return false end
    end
    return true
end

return M
