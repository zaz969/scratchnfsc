--@name NFSC SFX helpers
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sfxutil.js (SPEC.md 26.8.3 "Helpers" / "Curve"): the small objects and functions
-- the SFXCTL_* controllers share. x87 at 24-bit precision: f32 per op in the disassembly's order. The JS's comments
-- cite every rule. Arrays the JS indexes from 0 keep 0-based keys here (curve tables T / T2 / T3, BEZ, windows).

local U = require("nfsc_util.lua")
local f32, trunc = U.f32, U.trunc
local band, bor, bxor, lshift, rshift, arshift, tobit = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift, bit.arshift, bit.tobit
local abs, floor, fmod = math.abs, math.floor, math.fmod

local M = {}
local K, T, T2, T3, BEZ
local function zeroBased(list, f) for _ in next, NOJIT do end local t = {}; for i, v in ipairs(list) do for _ in next, NOJIT do end t[i - 1] = f(v) end; return t end
local function i32(u) for _ in next, NOJIT do end return tobit(u) end
function M.setConsts(all) for _ in next, NOJIT do end
    local s = all.sfx
    K = {}
    for k, v in pairs(s.f) do for _ in next, NOJIT do end K[k] = U.bitsF32(v) end
    T = zeroBased(s.T_A5CBF0, i32); T2 = zeroBased(s.T2_A5C3F0, i32); T3 = zeroBased(s.T3_A5BA88, i32)
    BEZ = zeroBased(s.BEZ_9D79D8, U.bitsF32)
    K.SHIFT_K = zeroBased(s.SHIFT_K_9CAC70, U.bitsF32); K.SHIFT_N = zeroBased(s.SHIFT_N_9CAC80, i32)
    K.GEAR_TABLE = {}                                      -- {y0, y1, x0, x1} for linMap (1-based)
    for i, v in ipairs(s.GEAR_TABLE_A5A184) do for _ in next, NOJIT do end K.GEAR_TABLE[i] = U.bitsF32(v) end
    K.DOWN_MS = i32(s.DOWN_MS_A59FB0); K.DOWN_TH = U.bitsF32(s.DOWN_TH_A59FAC)
    K.DUR_001 = U.bitsF32(0x3C23D70A)
end
function M.K() for _ in next, NOJIT do end return K end

-- _ftol 0x87EAC0: truncation toward zero, low 32 bits; NaN / |x| >= 2^63 -> 0
local function ftol(x) for _ in next, NOJIT do end
    if not (abs(x) < 9223372036854775808) then return 0 end
    local t = trunc(x)
    if abs(t) < 4294967296 then return tobit(t) end
    return tobit(fmod(t, 4294967296))                      -- exact for integer doubles
end
M.ftol = ftol
-- fild of a u32 field (+ 2^32 when negative: that fadd rounds)
function M.u32f(i) for _ in next, NOJIT do end i = tobit(i); if i >= 0 then return i end return f32(i + 4294967296) end
-- f32(a * b) rounded once from the exact product
local function mulRound(a, b) for _ in next, NOJIT do end
    local p = a * b
    local r = f32(p)
    if p ~= p or p == math.huge or p == -math.huge or p == r then return r end
    local function sp(x) for _ in next, NOJIT do end local c = 134217729 * x; local h = c - (c - x); return h, x - h end
    local ah, al = sp(a)
    local bh, bl = sp(b)
    local e = ((ah * bh - p) + ah * bl + al * bh) + al * bl
    local n = 2 * p - r
    if e == 0 or f32(n) ~= n then return r end
    if e > 0 then if n > r then return n end return r end
    if n < r then return n end
    return r
end
M.mulRound = mulRound
local function durOf(ms) for _ in next, NOJIT do end
    local d = f32(ms * K.MS)
    if d <= 0 then return K.DUR_001 end
    return d
end
M.durOf = durOf

-- 0x6AB630 average window
local AW = {}
AW.__index = AW
function M.AvgWindow(n) for _ in next, NOJIT do end
    local b = {}
    for i = 0, n - 1 do for _ in next, NOJIT do end b[i] = 0 end
    return setmetatable({ n = n, count = 0, idx = 0, sum = 0, avg = 0, buf = b }, AW)
end
function AW:add(x) for _ in next, NOJIT do end                                         -- 0x6A2050
    x = f32(x)
    if self.count < self.n then self.count = self.count + 1 end
    local s = f32(x + self.sum)
    self.sum = f32(s - self.buf[self.idx])
    self.buf[self.idx] = x
    self.avg = f32(self.sum / self.count)
    self.idx = self.idx + 1
    if not (self.idx < self.n) then self.idx = 0 end
end
function AW:reset(x) for _ in next, NOJIT do end                                       -- 0x6A20F0
    x = f32(x)
    for i = 0, self.n - 1 do for _ in next, NOJIT do end self.buf[i] = x end
    self.count = self.n; self.avg = x; self.sum = f32(self.n * x)
end
function AW:recompute() for _ in next, NOJIT do end                                    -- vf4 0x6A1FF0
    local s = f32(self.sum * 0)
    for i = 0, self.n - 1 do for _ in next, NOJIT do end s = f32(self.buf[i] + s) end
    self.sum = s
    local c = self.count < 1 and 1 or self.count
    self.avg = f32(f32(1 / c) * s)
end

local curve
local function shape5(t, dur) for _ in next, NOJIT do end
    local v = ftol(f32(f32(t / dur) * K.S_32767))
    if v > 0 then if v > 0x7FFF then v = 0x7FFF end else v = 0 end
    return f32(curve(3, v, 0) * K.INV_32767)
end
local function interp(shape, t, dur, from, to) for _ in next, NOJIT do end
    if shape == 1 then
        local q = f32(t / dur)
        return f32(f32(f32(f32(to - from) * q) * q) + from)
    end
    if shape == 2 then
        local r = f32(f32(t * f32(K.ONE / dur)) - K.ONE)
        return f32(f32(f32(to - from) * f32(K.ONE - f32(r * r))) + from)
    end
    local d = f32(to - from)
    if shape == 5 then return f32(f32(shape5(t, dur) * d) + from) end
    return f32(f32(d * f32(t / dur)) + from)
end
M.interp = interp

-- 0x5039E0 / 0x503A50 ramp
local RP = {}
RP.__index = RP
function M.Ramp() for _ in next, NOJIT do end return setmetatable({ t = 0, dur = 0, from = 0, to = 0, shape = 0, out = 0, done = 0 }, RP) end
function RP:start(from, to, ms, shape) for _ in next, NOJIT do end
    self.dur = durOf(ms)
    self.to = f32(to); self.from = f32(from); self.shape = shape; self.done = 0; self.out = self.from; self.t = 0
end
function RP:set(t, dur, from, to, shape, out, done) for _ in next, NOJIT do end
    self.t = f32(t); self.dur = f32(dur); self.from = f32(from); self.to = f32(to); self.shape = shape
    self.out = f32(out); self.done = done
end
function RP:step(dt) for _ in next, NOJIT do end
    if self.done ~= 0 then return end
    local t = f32(dt + self.t)
    self.t = t
    if t > self.dur then self.out = self.to; self.done = 1; return end
    self.out = interp(self.shape, t, self.dur, self.from, self.to)
end
function RP:track(dt, live) for _ in next, NOJIT do end
    live = f32(live)
    self.to = live
    self:step(dt)
    if self.done ~= 0 then self.out = live end
end

-- 0x503740 / 0x503770 / 0x503850 key-frame ramp (5 segments, 0-based)
local KR = {}
KR.__index = KR
function M.KeyRamp() for _ in next, NOJIT do end local s = setmetatable({}, KR); s:reset(); return s end
function KR:reset() for _ in next, NOJIT do end
    self.t = 0
    self.dur, self.from, self.to, self.flag, self.shape = {}, {}, {}, {}, {}
    for i = 0, 4 do for _ in next, NOJIT do end self.dur[i] = 0; self.from[i] = 0; self.to[i] = 0; self.flag[i] = 0; self.shape[i] = 0 end
    self.count = 0; self.cur = 0; self.out = 0; self.done = 0
end
function KR:add(from, to, msInt, shape) for _ in next, NOJIT do end
    local n = self.count
    if n == 5 then return -1 end
    self.dur[n] = durOf(msInt)
    self.to[n] = f32(to); self.from[n] = f32(from); self.shape[n] = shape; self.flag[n] = 0; self.done = 0
    if n == 0 then self.out = self.from[0] end
    self.count = n + 1
    return n + 1
end
function KR:step(dt) for _ in next, NOJIT do end
    if self.done ~= 0 or self.count == 0 then return end
    local c = self.cur
    local t = f32(dt + self.t)
    self.t = t
    if t > self.dur[c] then
        self.out = self.to[c]
        if c < self.count - 1 then
            self.t = f32(t - self.dur[c])
            self.cur = c + 1
            if self.flag[c + 1] ~= 0 then self.from[c + 1] = self.to[c] end
        else self.done = 1 end
        return
    end
    self.out = interp(self.shape[c], t, self.dur[c], self.from[c], self.to[c])
end

function M.rateLimit(x, target, step) for _ in next, NOJIT do end                     -- 0x50AA90
    local a = f32(x + step)
    if target > a then return a end
    local b = f32(x - step)
    if target < b then return b end
    return f32(target)
end
function M.clamp(x, lo, hi) for _ in next, NOJIT do end                                -- 0x4010E0
    local v = lo < x and x or lo
    if hi < v then v = hi end
    return f32(v)
end
function M.linMap(tb, x) for _ in next, NOJIT do end                                   -- 0x503E50 {y0, y1, x0, x1} (1-based list)
    local u = f32(f32(x - tb[3]) / f32(tb[4] - tb[3]))
    if not (u > 0) then u = K.ZERO elseif not (K.ONE > u) then u = K.ONE end
    return f32(f32(f32(tb[2] - tb[1]) * u) + tb[1])
end

-- 0x46DAA0 / 0x46DAE0 sound RNG (seed object {s})
local function u32(v) for _ in next, NOJIT do end return v % 4294967296 end
local function rngStep(R) for _ in next, NOJIT do end
    local s = u32(R.s)
    local a = u32(bxor(s, 0x1D872B41))
    local b = u32(bxor(a, rshift(a, 5)))
    R.s = u32(bxor(lshift(b, 27), b, a))
    return s
end
M.rngStep = rngStep
function M.randInt(n, R) for _ in next, NOJIT do end if n == 0 then return 0 end local s = rngStep(R); return s % u32(n) end
function M.randFloat(scale, R) for _ in next, NOJIT do end
    local s = rngStep(R)
    local r = s % 0x7FFFFFFF
    return f32(mulRound(r, scale) * K.RNG_SCALE)
end

function M.sin16(a) for _ in next, NOJIT do end                                        -- 0x46DC30
    local x = f32(band(a, 0xFFFF) * K.SIN_K)
    local sg = K.ONE
    if not (x < K.SIN_3PI2) then x = f32(x - K.SIN_2PI)
    elseif not (x < K.SIN_PI2) then x = f32(x - K.SIN_PI); sg = K.NEG1 end
    local x2 = f32(x * x)
    local x3 = f32(x2 * x)
    local x5 = f32(x3 * x2)
    local x7 = f32(x5 * x2)
    local s = f32(x - f32(x3 * K.SIN_C3))
    s = f32(s + f32(x5 * K.SIN_C5))
    s = f32(s - f32(x7 * K.SIN_C7))
    s = f32(s + f32(f32(x7 * x2) * K.SIN_C9))
    return f32(s * sg)
end

local function linToMb(v) for _ in next, NOJIT do end                                  -- 0x53A450
    if v == 0 then return -10000 end
    local k = 0
    if band(v, 0x4000) == 0 then
        while true do for _ in next, NOJIT do end
            if k == 16 then return -10000 end
            k = k + 1
            if band(v, rshift(0x4000, k)) ~= 0 then break end
        end
    end
    local m = v - rshift(0x4000, k)
    local base = U.imul(-1 - k, 602)
    if k >= 5 then m = bor(lshift(m, k - 5), lshift(1, k - 5) - 1) else m = arshift(m, 5 - k) end
    local r = base + T2[m]
    if r < -10000 then return -10000 end
    return r
end
M.linToMb = linToMb
function M.mbToLin(v) for _ in next, NOJIT do end                                      -- 0x53A3F0
    if v == 0 then return 0x7FFF end
    local q = tobit(trunc(-v / 602))
    local r = math.fmod(v, 602)
    local i = 601 + r
    local e = arshift(i <= 601 and T3[i] or T2[i - 602], band(q, 31))
    if e < 0x32 then return 0 end
    return e
end
curve = function(ty, x, dB) for _ in next, NOJIT do end                                -- 0x53A570
    dB = dB ~= nil and dB ~= false and dB ~= 0
    if ty == 0 or ty == 4 then
        local y
        if ty == 0 then
            local i = arshift(x, 6)
            local a = T[i]
            y = a ~= 0 and a + arshift(U.imul(T[i + 1] - a, bor(lshift(band(x, 0x1E), 9), 0x3FF)), 15) or 0
        else
            local i = 0x1FF - arshift(x, 6)
            local a = 0x7FFF - T[i]
            y = a + arshift(U.imul((0x7FFF - T[i + 1]) - a, bor(lshift(band(x, 0x1E), 9), 0x3FF)), 15)
        end
        if not dB then return y end
        y = linToMb(y)
        if y < -9600 then return -10000 end
        return y
    elseif ty == 2 or ty == 6 then
        local b = ty == 2 and 0 or 4
        if dB then local y = lshift(curve(b, x, 1), 1); if y < -9600 then return -10000 end return y end
        local y = curve(b, x, 0)
        return arshift(U.imul(y, y), 15)
    elseif ty == 8 then
        if dB then return linToMb(0x7FFF - x) end
        return 0x7FFF - x
    elseif ty == 1 or ty == 3 or ty == 5 or ty == 7 or ty == 9 then
        if dB then return -curve(ty - 1, x, 1) end
        return curve(ty - 1, 0x7FFF - x, 0)
    end
    return 0
end
M.curve = curve

-- 0x7B8D70 cubic Bezier (p 0-based [0..3])
function M.bezier1(t, p) for _ in next, NOJIT do end
    local s = f32(K.ONE - t)
    local a = f32(f32(f32(s * p[1]) + f32(t * p[2])) * s)
    a = f32(f32(a * t) * K.THREE)
    a = f32(a + f32(f32(f32(s * s) * s) * p[0]))
    return f32(a + f32(f32(f32(t * t) * t) * p[3]))
end
-- 0x607D90 curve(P 4x4 rows (0-based [row][col]), t) -> {x, y, z, 1} (0-based)
local function curve4(P, t) for _ in next, NOJIT do end
    local Mx = {}
    for i = 0, 3 do for _ in next, NOJIT do end
        local function B(c) for _ in next, NOJIT do end return BEZ[4 * i + c] end
        local row = {}
        for c = 0, 3 do for _ in next, NOJIT do end
            local v
            if c == 0 or c == 3 then v = f32(f32(f32(f32(P[3][c] * B(3)) + f32(P[1][c] * B(1))) + f32(P[2][c] * B(2))) + f32(B(0) * P[0][c]))
            else v = f32(f32(f32(f32(B(0) * P[0][c]) + f32(B(3) * P[3][c])) + f32(P[2][c] * B(2))) + f32(B(1) * P[1][c])) end
            row[c] = v
        end
        Mx[i] = row
    end
    local t2 = f32(t * t)
    local t3 = f32(t2 * t)
    local v = { [0] = t3, t2, f32(t), K.ONE }
    local out = {}
    for c = 0, 3 do for _ in next, NOJIT do end out[c] = f32(f32(f32(f32(v[3] * Mx[3][c]) + f32(v[2] * Mx[2][c])) + f32(v[1] * Mx[1][c])) + f32(v[0] * Mx[0][c])) end
    out[3] = K.ONE
    return out
end
M.curve4 = curve4
-- 0x507AE0: n graph points {x, y} (1-based list of 1-based pairs)
function M.graphFromCurve(P, n, xs, ys) for _ in next, NOJIT do end
    local pts = {}
    for i = 0, n - 1 do for _ in next, NOJIT do end
        local v = curve4(P, f32(f32(i) / f32(n - 1)))
        pts[#pts + 1] = { f32(v[0] * xs), f32(v[1] * ys) }
    end
    return pts
end
function M.graphAt(pts, x) for _ in next, NOJIT do end                                 -- 0x6A1CE0
    local n = #pts
    if n > 1 then
        if x <= pts[1][1] then return pts[1][2] end
        if pts[n][1] <= x then return pts[n][2] end
        for i = 1, n - 1 do for _ in next, NOJIT do end
            if pts[i][1] <= x and x < pts[i + 1][1] then
                local dx, dy = f32(pts[i + 1][1] - pts[i][1]), f32(pts[i + 1][2] - pts[i][2])
                if abs(dx) <= K.GRAPH_EPS then return f32(f32(dy * K.HALF) + pts[i][2]) end
                return f32(f32(f32(f32(x - pts[i][1]) / dx) * dy) + pts[i][2])
            end
        end
    end
    return pts[1][2]
end
return M
