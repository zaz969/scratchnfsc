--@name NFSC car sound (sim side)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_carsound.js (SPEC.md 26.8.2): the sim -> sound data path of one car (SoundRacer's
-- packet filler 0x6E54A0, CarSoundConn 0x51EA70, the car struct 0x51DC80). f32 per op. The JS's comments cite every
-- rule. Lua lists: the car struct's vectors / matrix (x10, x50, x70, x90) and C.wheels are 1-based (the JS's [k] is
-- [k + 1]); the packet's per-wheel arrays keep the game's 0-based j.

local U = require("nfsc_util.lua")
local f32, trunc = U.f32, U.trunc
local band = bit.band
local sqrt = math.sqrt

local M = {}
local K
function M.setConsts(all) for _ in next, NOJIT do end
    K = {}
    for k, v in pairs(all.carsound) do for _ in next, NOJIT do end K[k] = U.bitsF32(v) end
end

-- 0x401FB0 ramp(x, a, b)
local function ramp(x, a, b) for _ in next, NOJIT do end
    local d = f32(b - a)
    if not (d > K.RAMP_EPS) then return K.ZERO end
    local t = f32(f32(x - a) / d)
    if not (t < K.ONE) then return K.ONE end
    if K.ZERO > t then return K.ZERO end
    return t
end
M.ramp = ramp
local function clampHi1(x, lo) for _ in next, NOJIT do end if not (x < K.ONE) then return K.ONE end if lo > x then return lo end return x end
local function fabs(x) for _ in next, NOJIT do end if K.ZERO > x then return -x end return x end

-- 0x4FDFC0: wheel record reset
local function wheelRecord(rec, surf) for _ in next, NOJIT do end
    rec = rec or { x24 = nil }
    rec.x00 = 0; rec.x04 = 0; rec.x08 = 0; rec.x0C = 0; rec.x10 = 1; rec.x14 = surf; rec.x34 = 0; rec.x38 = 0; rec.x39 = 0
    return rec
end
local function z4(v) for _ in next, NOJIT do end return { [0] = v, v, v, v } end

local Conn = {}
Conn.__index = Conn
M.CarSoundConn = Conn
function Conn.new(car, opts) for _ in next, NOJIT do end
    opts = opts or {}
    if not K then error("nfsc_carsound.lua: setConsts(consts) first") end
    local self = setmetatable({ car = car }, Conn)
    local E = car.E
    self.b = { x74 = 0, x78 = f32(E.IDLE), x7C = f32(E.RED_LINE), x80 = 0, x88 = 0 }
    self.nis = 0; self.b25 = 0
    self.x28 = 0; self.x2C = 0
    self.x11 = 1
    local surf = car.SURF
    local C = {
        x10 = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 },
        x50 = { 0, 0, 0 }, x70 = { 0, 0, 0 }, x90 = { 0, 0, 0 },
        x80 = 0, xA0 = 0, xA4 = 0, xAC = 0,
        wheels = { wheelRecord(nil, surf), wheelRecord(nil, surf), wheelRecord(nil, surf), wheelRecord(nil, surf) },
        x1A8 = 0, x1AC = 0, x1B0 = 0, x1B4 = 0, x1B8 = 0, x1BC = 0, x1C0 = 0, x1C4 = 0,
        x1C8 = 0, x1CC = 1, x1D0 = -1, x1D4 = 0,
        x21C = opts.kind == nil and 2 or opts.kind, x220 = 0, x221 = 1,
        x230 = 0, x234 = 0, x238 = 0, x23C = 0, x240 = 0, x244 = 0, x248 = 0, x24C = -1,
        x250 = 0, x254 = 2,
    }
    self.C = C
    self.kind = C.x21C
    return self
end
-- 0x501910: request packet with its defaults
function Conn:newPacket() for _ in next, NOJIT do end
    local s = self.car.SURF
    return {
        x04 = 0, x08 = 0, x0C = 0, x10 = 0, x14 = 0, x18 = 1,
        x1C = z4(1), x2C = -1, x30 = 0, x34 = 0, x38 = 0, x3C = 0, x40 = 0, x44 = 1,
        x48 = z4(s), x88 = self.C.x244, x8C = z4(0), x90 = z4(0), xAC = z4(0), xBC = z4(0), xCC = z4(0), xD0 = 0, xD4 = 0, xD8 = 0,
        xDC = 0, xE0 = z4(0), xE4 = 0, xE8 = 0, xEC = 0, xF0 = 1,
    }
end
function Conn:frontSlide() for _ in next, NOJIT do end                                 -- vf5C 0x6DE5E0
    local car = self.car
    local W = car.wheels
    local a = f32(f32(W[1].vLat + W[2].vLat) * K.HALF)
    local b = f32(f32(f32(car.ackR * K.TURN) + f32(car.ackL * K.TURN)) * K.HALF)
    local sp = f32(car:speedAbs())
    if not (car.pvSpeedFwd > K.ZERO) or not (sp > K.ONE) or not (f32(b * a) < K.ZERO) then return K.ZERO end
    local q = f32(fabs(a) / sp)
    if q < K.ONE then return q end
    return K.ONE
end
function Conn:rearSlide() for _ in next, NOJIT do end                                  -- vf60 0x6DE7E0
    local car = self.car
    local W = car.wheels
    local sp = f32(car:speedAbs())
    if not (car.pvSpeedFwd > K.ZERO) or not (sp > K.ONE) then return K.ZERO end
    local c = f32(f32(W[4].vLat + W[3].vLat) * K.HALF)
    local q = f32(fabs(c) / sp)
    if q < K.ONE then return q end
    return K.ONE
end
-- vf28 0x6E5A70 -> 0x6E54A0
function Conn:fill(p) for _ in next, NOJIT do end
    local car, b = self.car, self.b
    local eng, inp = car.engine, car.inp
    b.x88 = 0
    p.xF0 = b.x88
    if b.x80 == K.ZERO then b.x80 = f32(car.E.MAX_RPM) end
    local top = car.automatic and b.x7C or b.x80
    b.x74 = f32(f32(f32(top - b.x78) * p.x88) + b.x78)
    p.x04 = ramp(eng.rpmDisp, b.x78, top)
    local nos = eng.nosOn >= 1 and 1 or 0
    p.xD4 = nos ~= 0 and 1 or 0
    p.xD8 = f32(eng.nosAmount)
    p.x18 = eng.gear
    p.x08 = clampHi1(inp.throttle, K.ZERO)
    p.x0C = clampHi1(inp.brake, K.ZERO)
    p.x10 = inp.handbrake ~= K.ZERO and K.ONE or K.ZERO
    p.x14 = clampHi1(inp.steer, K.NEG1)
    p.xEC = 1
    p.x44 = K.ONE
    p.x3C = f32(car.pvSlip * K.TWO_PI)
    p.x40 = K.ZERO
    for i = 0, 3 do for _ in next, NOJIT do end
        local W = car.wheels[i + 1]
        local tr = W.traction
        local j = i < 2 and band(i, 1) or bit.bor(band(bit.bnot(i), 1), 2)
        local s = W.slip
        local t = f32(W.A * K.SLIP_T)
        local sl
        if s > t then sl = f32(s - t)
        elseif -t > s then sl = f32(t + s)
        else sl = K.ZERO end
        p.x48[j] = car.SURF
        p.xCC[j] = W.comp > 0 and 1 or 0
        p.x1C[j] = tr
        p.x34 = self:rearSlide()
        p.x38 = self:frontSlide()
        p.x8C[j] = sl
        p.x90[j] = f32(-W.vLat)
        p.xAC[j] = W.load
        p.xBC[j] = W.comp
        p.xE0[j] = 0
    end
    p.xD0 = 0
end
function Conn:pull(p) for _ in next, NOJIT do end
    if self.nis ~= 0 or self.b25 ~= 0 then return false end
    self:fill(p)
    return true
end
-- 0x504FA0(dt); wb = the world body {M (1-based 16), vel (1-based 3)} (CarRender.wb)
function Conn:update(dt, wb) for _ in next, NOJIT do end
    local C = self.C
    if not wb or self.x11 == 0 or C.x221 == 0 then return end
    local p = self:newPacket()
    self.pkt = p
    for k = 1, 16 do for _ in next, NOJIT do end C.x10[k] = wb.M[k] end
    if not self:pull(p) then
        C.x220 = 0
        C.x90 = { 0, 0, 0 }; C.x70 = { 0, 0, 0 }; C.x50[1] = 0; C.x50[2] = 0; C.x50[3] = 0
        C.xA4 = 0
        for _, r in ipairs(C.wheels) do for _ in next, NOJIT do end wheelRecord(r, self.car.SURF) end
        C.x1AC = 0; C.x1B0 = 0; C.x1B4 = 0; C.x1B8 = 0; C.x1BC = 0; C.x1C0 = 0; C.x1C4 = 0
        return
    end
    C.x220 = 1
    C.x70 = { C.x50[1], C.x50[2], C.x50[3] }
    for k = 1, 3 do for _ in next, NOJIT do end C.x50[k] = f32(wb.vel[k]) end
    local inv = f32(K.ONE / dt)
    C.x90 = { f32(f32(C.x50[1] - C.x70[1]) * inv), f32(f32(C.x50[2] - C.x70[2]) * inv), f32(f32(C.x50[3] - C.x70[3]) * inv) }
    local r, r1 = p.x04, self.x28
    local d1, d0 = f32(f32(r - r1) * inv), f32(f32(r1 - self.x2C) * inv)
    local avg = f32(f32(d0 + d1) * K.HALF)
    local smooth = false
    if f32(d0 * d1) < K.ZERO then
        local a1, a0 = fabs(d1), fabs(d0)
        if a1 < a0 and avg > K.ZERO then smooth = true
        elseif a0 < a1 and avg < K.ZERO then smooth = true end
    end
    if not smooth and f32(fabs(d0) * K.HALF) > fabs(d1) then smooth = true end
    C.x1B8 = smooth and f32(f32(avg * dt) + r1) or r
    self.x2C = r1; self.x28 = r
    C.x1B0 = p.xD4; C.x1B4 = p.xD8; C.x1BC = p.x08; C.x1C4 = p.xD0
    C.x80 = p.x0C; C.xA0 = p.x10
    C.x1A8 = band(U.toi32(f32(p.x14 * K.ANG16)), 0xFFFF)
    C.x1D0 = p.x2C; C.x1D4 = p.x30; C.x234 = p.x34; C.x238 = p.x38
    C.x23C = f32(-p.x3C); C.x240 = p.x40; C.xAC = p.x44
    local v = wb.vel
    C.xA4 = f32(sqrt(f32(f32(f32(v[1] * v[1]) + f32(v[2] * v[2])) + f32(v[3] * v[3]))))
    C.x230 = p.xDC; C.x248 = p.xE4; C.x250 = p.xE8; C.x254 = p.xEC; C.x21C = p.xF0
    for j = 0, 3 do for _ in next, NOJIT do end
        local w, c = C.wheels[j + 1], p.xCC[j]
        w.x10 = c ~= 0 and 1 or 0
        w.x00 = c ~= 0 and p.x8C[j] or K.ZERO
        w.x04 = c ~= 0 and p.x90[j] or K.ZERO
        w.x0C = f32(K.ONE - p.x1C[j])
        w.x24 = w.x14
        w.x14 = p.x48[j]
        w.x34 = p.xAC[j]
        w.x39 = w.x38
        w.x38 = p.xE0[j]
        w.x08 = p.xBC[j]
    end
    if C.x1CC ~= p.x18 then C.x1CC = p.x18; C.x1C8 = 1 else C.x1C8 = 0 end
end
return M
