--@name NFSC render state
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_render.js: what the game computes each frame between the sim and the car draw
-- (0x7DE460), SPEC.md 21. The JS is the reference (tools/parity.py --render compares them).
--  - WorldBodyConn (0x814380, update 0x7F0570): the world copy of the rigid body (Pkt_Body_Service 0x6C0E90).
--  - The vehicle's light task (PVehicle 0x6C6380) and the render packet Pkt_Car_Service (DrawCar 0x700E10 +
--    0x701410 + DrawRaceCar 0x7015B0).
--  - CarRenderConn (ctor 0x7E66C0, 0x7CCE30; update 0x7D62D0 -> 0x7D60E0): body matrix 0x7AF0F0, visual steer
--    0x7C01F0, wheel matrices 0x7C1090, slip shake 0x7C0480, lean 0x7C0C80, engine shake 0x7C0730, body lean
--    applied 0x7C1B10; the shift kick (conn vf1C 0x7AEDD0) from the engine's shift message.
-- Frames: W is the game's z-up world (x forward, y left, z up); physics (x right, y up, z forward) maps to it as
-- W = (z, -x, y) (0x46E340). Matrices are D3D row-major 16-arrays, 1-based here (translation at [13..15]).
-- Stored members are float (fstp DWORD): f32() on stores, doubles in between.

local U = require("nfsc_util.lua")
local CH = require("nfsc_chassis.lua")
local f32, trunc = U.f32, U.trunc
local abs, sqrt, sin = math.abs, math.sqrt, math.sin
local band, bor, bnot, rshift, lshift, tobit = bit.band, bit.bor, bit.bnot, bit.rshift, bit.lshift, bit.tobit
local function fv(v) for _ in next, NOJIT do end return { f32(v[1]), f32(v[2]), f32(v[3]) } end

-- ------------------------------------------------------------- matrices (W space)
local function ident() for _ in next, NOJIT do end return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
local function copy16(m) for _ in next, NOJIT do end local o = {}; for i = 1, 16 do for _ in next, NOJIT do end o[i] = m[i] end; return o end
local function mmul(a, b) for _ in next, NOJIT do end                                  -- 0x70E040 -> D3DXMatrixMultiply(out, a, b) = a*b, stored f32
    local o = {}
    for r = 0, 3 do for _ in next, NOJIT do end
        local r4 = r * 4
        local a0, a1, a2, a3 = a[r4 + 1], a[r4 + 2], a[r4 + 3], a[r4 + 4]
        for c = 1, 4 do for _ in next, NOJIT do end o[r4 + c] = f32(a0 * b[c] + a1 * b[4 + c] + a2 * b[8 + c] + a3 * b[12 + c]) end
    end
    return o
end
local function xvec(p, m) for _ in next, NOJIT do end                                  -- 0x70E060: D3DXVec4Transform, w = 0
    return { p[1] * m[1] + p[2] * m[5] + p[3] * m[9],
             p[1] * m[2] + p[2] * m[6] + p[3] * m[10],
             p[1] * m[3] + p[2] * m[7] + p[3] * m[11] }
end
local function invAffine(m) for _ in next, NOJIT do end                                -- 0x46E6E0: 3x3 cofactor inverse + translation
    local a0, a1, a2, a4, a5, a6, a8, a9, a10 = m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11]
    local c17, c14, c13 = a5 * a10 - a9 * a6, a10 * a4 - a8 * a6, a9 * a4 - a8 * a5
    local k = 1 / (c13 * a2 + (c17 * a0 - c14 * a1))
    local o = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    o[1] = f32(c17 * k); o[2] = f32(-((a10 * a1 - a9 * a2) * k)); o[3] = f32((a6 * a1 - a5 * a2) * k)
    o[5] = f32(-(c14 * k)); o[6] = f32((a10 * a0 - a8 * a2) * k); o[7] = f32(-((a6 * a0 - a4 * a2) * k))
    o[9] = f32(c13 * k); o[10] = f32(-((a9 * a0 - a8 * a1) * k)); o[11] = f32((a5 * a0 - a4 * a1) * k)
    o[13] = f32(-(o[1] * m[13] + o[5] * m[14] + o[9] * m[15]))
    o[14] = f32(-(o[2] * m[13] + o[6] * m[14] + o[10] * m[15]))
    o[15] = f32(-(o[3] * m[13] + o[7] * m[14] + o[11] * m[15]))
    o[16] = 1
    return o
end
-- 0x46E340: physics 4x4 -> W, r -> (r.z, -r.x, r.y); W row0 = row2, row1 = -row0, row2 = row1, row3 = row3
local function conv(r) for _ in next, NOJIT do end return { r[3], -r[1], r[2] } end
local function toWMatrix(rows, pos) for _ in next, NOJIT do end
    local r0, r1, r2, t = conv(rows[3]), conv(rows[1]), conv(rows[2]), conv(pos)
    return { f32(r0[1]), f32(r0[2]), f32(r0[3]), 0, f32(-r1[1]), f32(-r1[2]), f32(-r1[3]), 0,
             f32(r2[1]), f32(r2[2]), f32(r2[3]), 0, f32(t[1]), f32(t[2]), f32(t[3]), 1 }
end

-- ------------------------------------------------------------- 16-bit trig (camera export constants)
local S                                                    -- data.camera.exe.consts: the 0x46DC30 constants
local function sin16(a) for _ in next, NOJIT do end                                    -- 0x46DC30
    local x, sg = band(a, 0xffff) * S.SIN_K, 1
    if not (x < S.SIN_R3) then x = x - S.SIN_2PI
    elseif not (x < S.SIN_R1) then x = x - S.SIN_PI; sg = S.SIN_NEG1 end
    local x2 = x * x
    local x3 = x2 * x
    local x5 = x3 * x2
    local x7 = x5 * x2
    local r = x - x3 * S.SIN_C3
    r = r + x5 * S.SIN_C5
    r = r - x7 * S.SIN_C7
    r = r + x7 * x2 * S.SIN_C9
    return r * sg
end
local function cos16(a) for _ in next, NOJIT do end return sin16(tobit(a + 0x4000)) end   -- 0x46DCF0
local C                                                    -- data.render.consts
local function ang16(rad) for _ in next, NOJIT do end return trunc(rad * C.ANG16) end  -- _ftol(x * 10430.378) (0x9C5838)
local function sinRad(rad) for _ in next, NOJIT do end return sin16(ang16(rad)) end    -- 0x46DCD0
local function rotX(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[6] = c; m[7] = s; m[10] = -s; m[11] = c; return m end   -- 0x70E2F0
local function rotY(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[3] = -s; m[9] = s; m[11] = c; return m end    -- 0x70E3A0
local function rotZ(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[2] = s; m[5] = -s; m[6] = c; return m end     -- 0x70E460 -> 0x70E290
local function ramp(x, a, b) for _ in next, NOJIT do end                               -- 0x401FB0
    local d = b - a
    if not (C.RAMP_EPS < d) then return 0 end
    local t = (x - a) / d
    if t >= 1 then return 1 end
    if t < 0 then return 0 end
    return t
end
local function ecarField(tbl, k) for _ in next, NOJIT do end local v = U.key(tbl, k); if v == nil then return 0 end return v end   -- 0x463A80, missing -> 0x678410 zero block

-- light list 0xA7ABC0 (static init 0x9BC510): {bit, marker}; entries with marker 0 are skipped (0x700E10)
local LIGHTS_WITH_MARKER = { 0x1, 0x2, 0x4, 0x8, 0x10, 0x20, 0x40, 0x80, 0x1000, 0x2000, 0x4000 }

local CarRender = {}
CarRender.__index = CarRender
function CarRender.new(data, car) for _ in next, NOJIT do end
    if not data.render or not data.ecar then error("car data has no render/ecar data: re-export with tools/export_car.py") end
    local r = setmetatable({}, CarRender)
    C = data.render.consts
    S = data.camera.exe.consts
    r.car = car
    local lay = U.hexBytes(data.ecar.layout_hex)
    local function F(o) for _ in next, NOJIT do end return U.rf32(lay, o) end
    r.E = { F = F }                                        -- ecar layout (CarRenderConn +0x18)
    r.ET = data.ecar.table                                 -- ecar table fields (0x463A80)
    if not data.render.bound then error("car type has no collision bound: the game uses the model bbox centre (CarRenderInfo +0x390), not exported yet") end
    r.boundOff = fv(data.render.bound.offset)              -- +0x50 (0x7BF630)
    -- 0x7E66C0 wheel loop: +0x90+16j = ecar +0x10+16j with w := 0; +0xD0+4j = max(w, 0.1) radius;
    -- +0xE0+4j = 0.5 * 0x6C2B00(tires, j < 2) = tyre height from RIM_SIZE/ASPECT_RATIO/SECTION_WIDTH
    local T = data.attrs.tires
    r.wheelPos, r.wheelR, r.tyreH = {}, {}, {}
    for j = 0, 3 do for _ in next, NOJIT do end
        local o = 0x10 + 16 * j
        r.wheelPos[j + 1] = fv({ F(o), F(o + 4), F(o + 8) })
        local w = F(o + 12)
        r.wheelR[j + 1] = f32(C.WHEEL_R_MIN < w and w or C.WHEEL_R_MIN)
        local a = j < 2 and 1 or 2
        r.tyreH[j + 1] = f32((T.RIM_SIZE[a] * C.IN2M + T.ASPECT_RATIO[a] * C.PCT * T.SECTION_WIDTH[a] * C.MM2) * C.HALF)
    end
    r.spinMax = f32(data.render.spin_limit.value)         -- +0x15C (0x7E66C0 / 0x7CCE30)
    -- wheel render objects +0x8C = their surface layout; without a world every wheel keeps the default simsurface
    -- (0x7BFC00 -> 0x7AEB50(0xB4D920)); 0x7C0480 reads its vec4 at +0xD0 (field 0x940B79C4)
    local sr = U.hexBytes(data.attrs.simsurface_raw)
    r.surfShake = { U.rf32(sr, 0xD0), U.rf32(sr, 0xD4), U.rf32(sr, 0xD8), U.rf32(sr, 0xDC) }
    r.STATIC_SHAKE = data.render.static_shake              -- 0xA7A5B0 (second 0x7AEE60 call)
    r.spin = { f32(0), f32(0), f32(0), f32(0) }            -- wheel render objects +0x80
    r.steerVis = { f32(0), f32(0) }                        -- +0x184 / +0x188
    r.clock = f32(0)                                       -- +0x144
    r.t30DC = f32(0); r.b3258 = 0                          -- CRI +0x30DC (ctor 0x7E57AB), +0x3258
    r.frameDt = f32(0)                                     -- [0xA99A5C], set by the caller (FrameTimer)
    r.roll = f32(0); r.pitch = f32(0)                      -- +0x114 / +0x118 (0x7C0C80)
    r.flat = fv({ 0, 0, 0 }); r.shake = fv({ 0, 0, 0 })    -- +0x11C..+0x124 / +0x128..+0x130 (0x7C1090)
    r.flatByte = { 0, 0, 0, 0 }                            -- CarRenderInfo bytes +0x3259+j (0x7C1090)
    r.slip = fv({ 0, 0, 0 })                               -- +0x134..+0x13C (0x7C0480)
    r.eng = { thr = f32(0), kickAmp = f32(0), rev = f32(0), idle = f32(0), d8 = f32(0) }   -- +0x140 +0x148 +0x14C +0x150 +0x154
    r.kick = f32(0); r.kickT = f32(0)                      -- +0x17C / +0x180
    -- particle effects (SPEC 29): +0x1A8 flags, the node lists +0x18C (exhaust) and +0x194 (engine), the
    -- ParticleSystem and the ecar's effect keys (the JS's notes; attachEffects)
    r.fxFlags = 0
    r.fxExhaust, r.fxEngine = {}, {}
    r.particles, r.fxKeys, r.PX = nil, nil, nil
    -- world body (0x7F0570): +0 matrix, +0x40 velocity, +0x50 acceleration, +0x60 time
    r.wb = { M = ident(), vel = fv({ 0, 0, 0 }), acc = fv({ 0, 0, 0 }), t = f32(0) }
    r.lights = 0                                           -- PVehicle +0x150 (light task 0x6C6380)
    r.ride = nil                                           -- CarRenderInfo +0x3F0 (the ride), set by the caller
    r.brakeTimer = f32(0)                                  -- PVehicle +0x158
    r.block = { M = ident(), M1 = {}, M2 = {}, M3 = {} }   -- [+0x110] (0x7AC910): body + 3 x 4 wheel matrices
    for j = 1, 4 do for _ in next, NOJIT do end r.block.M1[j] = ident(); r.block.M2[j] = ident(); r.block.M3[j] = ident() end
    r.lastGear = car.engine.gear
    r.events = {}                                          -- deferred shift messages (0x670DC0)
    r.pkt = nil
    return r
end

function CarRender:constsANG16() for _ in next, NOJIT do end return C.ANG16 end      -- 10430.378 ([0x9C5838])

-- ---------------------------------------------------------------- sim side, once per sim step
-- PVehicle task 0x6C6380(dT): headlights 7 on; braking = input vf8 > 0; with a player attached brake lights 0x38
-- on exactly while braking, else after +0x158 > 0.05; reverse lights 0xC0 when the engine gear (+0x7C) is 0.
function CarRender:simStep(dt) for _ in next, NOJIT do end
    local car = self.car
    local L = bor(self.lights, 7)
    local braking = car.inp.brake > 0
    self.brakeTimer = f32(braking and self.brakeTimer + dt or 0)
    local on
    if car.player then on = braking else on = self.brakeTimer > C.BRAKE_T end
    if on then L = bor(L, 0x38) else L = band(L, bnot(0x38)) end
    if car.engine.gear == 0 then L = bor(L, 0xC0) else L = band(L, bnot(0xC0)) end
    self.lights = L
    -- EngineRacer shift 0x6F1680: an accepted shift on a player car queues 0x670DC0 {old, new gear}; its handler
    -- 0x685D90 sends conn vf1C(old < new ? 3 : 4) unless the new gear is N (1).
    local g = car.engine.gear
    if g ~= self.lastGear and car.player then self.events[#self.events + 1] = { old = self.lastGear, now = g } end
    self.lastGear = g
end

-- ---------------------------------------------------------------- 0x7F0570(dT): world body update
function CarRender:worldUpdate(dT) for _ in next, NOJIT do end
    local b = self.car.body
    -- Pkt_Body_Service (0x6C0E90): V+0x70 rows with translation V+0x10, velocity V+0x20
    self.wb.M = toWMatrix(b.M, b.pos)
    local prev = self.wb.vel
    local v = fv(conv(b.vel))
    self.wb.vel = v
    if C.ZERO < self.wb.t then
        local k = C.ONE / dT
        self.wb.acc = fv({ (v[1] - prev[1]) * k, (v[2] - prev[2]) * k, (v[3] - prev[3]) * k })
    end
    self.wb.t = f32(dT + self.wb.t)
end

-- ---------------------------------------------------------------- Pkt_Car_Service (0x7BD680 + 0x700E10 + 0x701410 + 0x7015B0)
function CarRender:fillPacket() for _ in next, NOJIT do end
    local car = self.car
    local eng, RC = car.engine, C
    local p = {
        h = { 0, 0, 0, 0 }, spinV = { 0, 0, 0, 0 }, lat = { 0, 0, 0, 0 }, slip = { 0, 0, 0, 0 }, steer = { 0, 0 },
        contact = 0, flat = 0, lightsOn = 0, lightsBroken = 0, near = 1, speedBreaker = 0, ac = 0,
        dist = 0, b4 = 0, nos = 0, b6 = 0, peakTq = 1, gear = 1, power = 0, rpm = 0, rmLat = 0, rmLon = 0,
        d4 = 1, d8 = 0, dc = 0, e0 = 0, mask = { 0, 0, 0 },
    }
    -- pkt +0xB4 = 1 only during a car reset (ResetCar 0x6F3E50): the port has none, the state stays 0
    -- lights (0x700E10): enabled entries; no damage interface writes broken bits off-world
    for _, bt in ipairs(LIGHTS_WITH_MARKER) do for _ in next, NOJIT do end if band(self.lights, bt) == bt then p.lightsOn = bor(p.lightsOn, bt) end end
    -- pkt +0xC8 / +0xCC = chassis RENDER_MOTION (S vf74 0x6DE5B0); no hitch pair (trailers excluded)
    p.rmLat = car.C.RENDER_MOTION; p.rmLon = car.C.RENDER_MOTION
    -- wheels (0x700E10 loop): j = i for the front, (~i & 1) | 2 for the rear
    for i = 0, 3 do for _ in next, NOJIT do end
        local W = car.wheels[i + 1]
        local j = i < 2 and i or (i == 2 and 3 or 2)
        local A = (i == 0 and car.ackL or (i == 1 and car.ackR or 0)) * RC.TURN * RC.TWO_PI_P   -- vf58 0x6F8A70 * 2pi
        if not (A < RC.PI_P) then A = RC.PI_P
        elseif A < RC.PI_N then A = RC.PI_N end
        if i < 2 then p.steer[i + 1] = -A end
        if W.comp > 0 then                                 -- vf24 0x6F89F0
            p.lat[j + 1] = abs(W.vLat)                     -- vf30: |W+0x130|
            local s = abs(W.slip)                          -- vf34: |W+0xEC| - W+0x118
            p.slip[j + 1] = W.A < s and s - W.A or 0
            p.contact = bor(p.contact, lshift(1, j))
        end
        p.spinV[j + 1] = W.r * car:wSpeed(i)               -- vf68 * vf50
        p.h[j + 1] = W.r + (W.comp - car.C.RIDE_HEIGHT[(i < 2) and 1 or 2] * car.K.IN2M)   -- vf68 + (vf28 - vf64)
    end
    -- DrawCar 0x701410: engine interfaces IID 0x403C80 (+0x44) / 0x403CB0 (+0x4C)
    p.gear = eng.gear                                      -- vf4 0x6F11E0
    p.peakTq = eng.peakTq                                  -- vf28 0x6F1210
    p.nos = eng.nosOn >= 1 and 1 or 0                      -- vf20 0x6F1050 (no touge goal)
    if eng.gear <= 1 then                                  -- or staging (vf24, 0 here)
        local E, rpm = car.E, eng.rpmDisp
        p.rpm = ramp(rpm, E.IDLE, E.MAX_RPM)               -- ramp(vf4, vf10, vfC)
        local pw = eng:torqueAt(rpm) * eng.throttle * rpm * RC.NM2FTLB * RC.HP_K   -- vf3C 0x6E3150
        local idle = eng:torqueCurve(E.IDLE) * E.IDLE * RC.HP_K   -- vf38 0x6F0FB0
        p.power = ramp(pw, idle, eng.peakPow)              -- ramp(vf3C, vf38, vf34)
    end
    self.pkt = p
    return p
end

-- ---------------------------------------------------------------- 0x7D62D0(dT) -> 0x7D60E0(pkt, dT)
function CarRender:update(dT) for _ in next, NOJIT do end
    -- deferred shift messages run before the render update (FIFO queue, 0x67E280 order)
    for _, ev in ipairs(self.events) do for _ in next, NOJIT do end if ev.now ~= 1 then self:vf1C(ev.old < ev.now and 3 or 4) end end
    self.events = {}
    local p = self:fillPacket()
    -- 0x7D612E..0x7D613C: CRI +0x3258 = pkt +0xB4, then 0x7AD1A0: while set, +0x30DC += [0xA99A5C]; above 0.05 -0.12
    self.b3258 = p.b4
    if self.b3258 ~= 0 then
        local t = f32(self.frameDt + self.t30DC)
        self.t30DC = C.BLINK_HI < t and f32(t - C.BLINK_STEP) or t
    end
    local vel = self.wb.vel
    local speed = sqrt(vel[2] * vel[2] + vel[1] * vel[1] + vel[3] * vel[3])
    local t = f32(dT + self.clock)                         -- +0x144 clock
    self.clock = C.CLOCK_WRAP <= t and f32(t - C.CLOCK_WRAP) or t
    self:bodyMatrix()                                      -- 0x7AF0F0
    self:visualSteer(dT, p)                                -- 0x7C01F0
    self:wheelMatrices(dT, speed, p)                       -- 0x7C1090
    -- lite (the chip's watchers and passengers: CHIP DEVIATION, cost): the car's place and its wheels only; the slip
    -- shake, lean and engine shake stay at their zero start, so 0x7C1B10 adds just the ride height
    if not self.lite then
        self:slipShake(speed, p)                           -- 0x7C0480
        self:lean(dT, p)                                   -- 0x7C0C80
        self:engineShake(dT, p)                            -- 0x7C0730
    end
    self:applyLean()                                       -- 0x7C1B10
    self:effects(p, dT)                                    -- 0x7D5DF0
    return self.block
end

-- 0x7E6A38 (ctor tail) and 0x7CCE30 (attach CarRenderInfo): the node lists are copied once, while empty.
-- PX = the particle module (nfsc_particles.lua: nodeSet / nodeOneShot / nodeStop)
function CarRender:attachEffects(P, keys, info, engine, PX) for _ in next, NOJIT do end
    self.particles = P; self.fxKeys = keys; self.PX = PX
    local kind = 0
    self.fxFlags = band(self.fxFlags, bnot(0x10))
    if (kind == 0 or kind == 2) and (engine.level ~= 0 or engine.max == 0) then self.fxFlags = bor(self.fxFlags, 0x10) end
    local function node(L) for _ in next, NOJIT do end return { L = L, group = nil, key = 0 } end
    if #self.fxExhaust == 0 and info then
        for _, f in ipairs(info.fx) do for _ in next, NOJIT do end self.fxExhaust[#self.fxExhaust + 1] = node(copy16(f.matrix)) end   -- marker matrix (0x44B400)
    end
    if #self.fxEngine == 0 then
        -- list 9 (0x7CC944): (w0 + w1) * 0.5, z + 0.2 * (w0 - w1).y, the ecar wheel positions (+0x90, w = 0)
        local w0, w1 = self.wheelPos[1], self.wheelPos[2]
        local m = { f32(f32(w0[1] + w1[1]) * 0.5), f32(f32(w0[2] + w1[2]) * 0.5), f32(f32(w0[3] + w1[3]) * 0.5) }
        local dy = f32(w0[2] - w1[2])
        local L = ident(); L[13] = m[1]; L[14] = m[2]; L[15] = f32(dy * 0.20000000298023224 + m[3])
        self.fxEngine[#self.fxEngine + 1] = node(L)
    end
end
-- 0x7D5DF0(pkt, dT): the visibility gate passes (one drawn player car, as for the other render helpers)
function CarRender:effects(p, dT) for _ in next, NOJIT do end
    local P, K, X = self.particles, self.fxKeys, self.PX
    if not P or not K or not X then return end
    local xf, vel = self.block.M, self.wb.vel
    for _, n in ipairs(self.fxExhaust) do for _ in next, NOJIT do end
        if p.nos ~= 0 then X.nodeSet(P, n, xf, K.e, dT, 1.0, vel)   -- pkt +0xB5
        elseif band(self.fxFlags, 2) ~= 0 then X.nodeOneShot(P, n, xf, K.d)
        elseif band(self.fxFlags, 0x10) ~= 0 and self.kickT > 0 then X.nodeSet(P, n, xf, K.e, dT, 1.0, vel)
        else X.nodeStop(n) end
    end
    for _, n in ipairs(self.fxEngine) do for _ in next, NOJIT do end
        local v = p.d4                                     -- emits when v <= threshold (jp)
        if K.b ~= "00000000" and v <= 0 then X.nodeSet(P, n, xf, K.b, dT, 1.0, vel)
        elseif K.a ~= "00000000" and v <= 0.5 then X.nodeSet(P, n, xf, K.a, dT, 1.0, vel)
        elseif p.b6 ~= 0 then X.nodeSet(P, n, xf, K.c, dT, 1.0, vel)
        else X.nodeStop(n) end
    end
    self.fxFlags = band(self.fxFlags, bnot(2))
end

function CarRender:vf1C(ev) for _ in next, NOJIT do end
    if ev == 0 then self.fxFlags = bor(self.fxFlags, 2); return end
    if ev == 3 then self.kick = f32(1); self.kickT = f32(ecarField(self.ET, "e30c3ede"))
    elseif ev == 4 then self.kick = f32(-1); self.kickT = f32(ecarField(self.ET, "e30c3ede")) end
end

-- 0x7AF0F0: [+0x110] = world body; t -= M*(+0x50) (w = 0), z -= 0.03 more
function CarRender:bodyMatrix() for _ in next, NOJIT do end
    local M = copy16(self.wb.M)
    local d = xvec(self.boundOff, M)
    M[13] = f32(M[13] - d[1]); M[14] = f32(M[14] - d[2]); M[15] = f32(M[15] - (d[3] + C.BODY_DZ))
    self.block.M = M
end

-- 0x7C01F0: +0x184/+0x188 follow pkt +0x44/+0x48 at <= dT*ecar(79356463) deg/s, within +-ecar(A9633FDE) deg
function CarRender:visualSteer(dT, p) for _ in next, NOJIT do end
    local maxA = ecarField(self.ET, "a9633fde") * C.DEG2RAD
    local rate = dT * ecarField(self.ET, "79356463") * C.DEG2RAD
    for k = 1, 2 do for _ in next, NOJIT do end
        local tgt, cur = p.steer[k], self.steerVis[k]
        local v
        if tgt - rate > cur then v = rate + cur
        elseif not (rate + tgt < cur) then v = tgt
        else v = cur - rate end
        v = f32(v)
        if not (v < maxA) then v = maxA end
        if not (-maxA < v) and not (-maxA == v) then v = -maxA end
        self.steerVis[k] = f32(v)
    end
end

-- 0x7C1090(dT, speed, pkt)
function CarRender:wheelMatrices(dT, speed, p) for _ in next, NOJIT do end
    local B, ET = self.block, self.ET
    self.flat = fv({ 0, 0, 0 })
    local a1, a2, a3, shaking = 0, 0, 0, false
    local e = ecarField(ET, "44e52948")
    if C.ZERO < p.rmLon and C.ZERO < e then
        a1 = abs(sinRad(self.clock + C.SHK_T1)) * p.rmLon * e * e * C.SHK_A1
        a2 = abs(sinRad(self.clock * C.SHK_F)) * p.rmLon * e * e * C.SHK_A2
        a3 = abs(sinRad((self.clock + C.HALF) * C.SHK_F)) * p.rmLon * e * e * C.SHK_A3
        shaking = true
    end
    self.shake = fv({ 0, 0, 0 })
    for j = 0, 3 do for _ in next, NOJIT do end
        local contact, flat = band(rshift(p.contact, j), 1) ~= 0, band(rshift(p.flat, j), 1) ~= 0
        self.flatByte[j + 1] = flat and 1 or 0             -- CRI byte +0x3259+j = flat bit
        local M1, M2, M3 = ident(), ident(), ident()
        -- spin
        local s = (p.spinV[j + 1] / self.wheelR[j + 1]) * dT
        if not (s < self.spinMax) then s = self.spinMax end
        if s < -self.spinMax then s = -self.spinMax end
        local a = f32(s + self.spin[j + 1])
        if not (a < C.TAU) then a = f32(a - C.TAU)
        elseif not (C.TAU_N < a) then a = f32(a + C.TAU) end
        self.spin[j + 1] = a
        local ry = rotY(ang16(a))
        M1 = mmul(M1, ry); M3 = mmul(M3, ry)
        if j < 2 then
            local rz = rotZ(ang16(self.steerVis[j + 1]))
            M1 = mmul(M1, rz); M2 = mmul(M2, rz); M3 = mmul(M3, rz)
        end
        local h = (self.wheelR[j + 1] - self.tyreH[j + 1]) + p.h[j + 1]
        local wp = self.wheelPos[j + 1]
        if flat then
            h = h - C.FLAT_DROP
            local r = CH.angTurns(C.FLAT_DROP, abs(wp[2])) * C.PI_N
            if wp[2] < C.ZERO then r = r * C.NEG1 end
            local q = CH.angTurns(C.FLAT_DROP, abs(wp[1])) * C.PI_PP
            if wp[1] < C.ZERO then q = q * C.NEG1 end
            self.flat = fv({ r + self.flat[1], q + self.flat[2], self.flat[3] - C.FLAT_DZ })
        end
        if j >= 2 and contact and shaking then
            local x = p.slip[j + 1]
            local f = C.ZERO < x and ramp(x, C.SHK_LO1, C.SHK_HI1) or ramp(-x, C.SHK_LO2, C.SHK_HI2)
            local old = self.shake[3]
            self.shake[2] = f32(a2 * f)
            local v = sin(a2 * f * C.ONE) * self.wheelPos[1][1]
            self.shake[3] = f32(old < v and v or old)
            self.shake[1] = f32(a1 * f)
            h = h + (self.wheelPos[1][1] - wp[1]) * sinRad(f * a3)
        end
        for _, m in ipairs({ M1, M2, M3 }) do for _ in next, NOJIT do end m[13] = wp[1]; m[14] = wp[2]; m[15] = f32(wp[3] + m[15] + h) end
        B.M1[j + 1] = M1; B.M2[j + 1] = M2; B.M3[j + 1] = M3
    end
end

-- 0x7C0480(dT, speed, pkt): +0x134..+0x13C from the contacting wheels' surface shake vectors
function CarRender:slipShake(speed, p) for _ in next, NOJIT do end
    self.slip = fv({ 0, 0, 0 })
    local v = { 0, 0, 0, 0 }
    for j = 0, 3 do for _ in next, NOJIT do end                                        -- largest d0*d4 of the contacting wheels
        if band(rshift(p.contact, j), 1) ~= 0 then
            local w = self.surfShake                       -- every wheel object holds the default surface
            if v[1] * v[2] < w[2] * w[1] then v = { w[1], w[2], w[3], w[4] } end
        end
    end
    self:shakeAdd(speed, p.contact, v)
    self:shakeAdd(speed, band(p.flat, p.contact), self.STATIC_SHAKE)
    local s138, s134 = sin(self.slip[2] * C.ONE), sin(self.slip[1] * C.ONE)
    -- +0x13C = max(0, sin(+0x138)*wheel0.x, sin(+0x138)*wheel3.x, sin(+0x134)*wheel0.y, sin(+0x134)*wheel1.y)
    local m = s138 * self.wheelPos[1][1]
    if m <= C.ZERO then m = C.ZERO end
    local q = s138 * self.wheelPos[4][1]
    if m < q then m = q end
    q = s134 * self.wheelPos[1][2]
    if m < q then m = q end
    q = s134 * self.wheelPos[2][2]
    if m < q then m = q end
    self.slip[3] = f32(m)
end
-- 0x7AEE60(speed, mask, v): only when v1*v0*v3 > 0
function CarRender:shakeAdd(speed, mask, v) for _ in next, NOJIT do end
    if not (v[2] * v[1] * v[4] > 0) then return end
    local t = ramp(speed, v[3], v[4])
    local A = ecarField(self.ET, "13eb7da2") * v[2] * t * C.DEG2RAD
    local tv = f32(t * v[1])
    local r138, r134 = 0, 0
    if band(mask, 0xF) ~= 0 then
        local x = sin(tv * self.clock * C.TAU * C.ONE) * A * C.HALF
        if band(mask, 3) == 0 and x < 0 then x = -x end
        r138 = x
        if band(mask, 0xC) == 0 then r138 = -abs(x) end
        local y = sin((self.clock + C.SLIP_PHASE) * tv * C.TAU * C.ONE) * A
        if band(mask, 9) == 0 and y < 0 then y = -y end
        if band(mask, 6) == 0 then y = -abs(y) end
        r134 = y
    end
    self.slip[2] = f32(r138 + self.slip[2])
    self.slip[1] = f32(r134 + self.slip[1])
end

-- 0x7C0C80(dT, pkt): roll +0x114 / pitch +0x118 from the world-body acceleration in body axes
function CarRender:lean(dT, p) for _ in next, NOJIT do end
    local M, a, F = self.block.M, self.wb.acc, self.E.F
    local lat = (M[7] * a[3] + M[6] * a[2] + M[5] * a[1]) * C.INV_G
    local lon = (M[3] * a[3] + M[2] * a[2] + a[1] * M[1]) * C.INV_G
    local kA = p.speedBreaker ~= 0 and C.HALF or C.ONE     -- race type 0xB check: no race
    local kB = kA
    local P = lon < C.ZERO and 0xC8 or 0xBC                -- ecar vec3 +0xBC (lon >= 0) / +0xC8
    local pitchAmp = p.rmLon * F(P) * kB * C.DEG2RAD
    local pitchRate = kB * F(P + 8) * dT * C.DEG2RAD
    local rollAmp = p.rmLat * F(0xB0) * kA * C.DEG2RAD
    local rollRate = kA * F(0xB8) * dT * C.DEG2RAD
    if abs(lat) < C.LEAN_MIN then lat = 0 end
    if abs(lon) < C.LEAN_MIN then lon = 0 end
    local rollT = (ramp(lat, -F(0xB4), F(0xB4)) - C.HALF) * rollAmp * 2
    local pitchT = (ramp(lon * C.NEG_INV_G, -F(P + 4), F(P + 4)) - C.HALF) * pitchAmp * 2
    local v = self.wb.vel
    if sqrt(v[3] * v[3] + v[2] * v[2] + v[1] * v[1]) < C.ONE then rollT = 0; pitchT = 0 end
    self.roll = self:toward(self.roll, rollT, rollRate)
    self.pitch = self:toward(self.pitch, pitchT, pitchRate)
end
function CarRender:toward(cur, tgt, step) for _ in next, NOJIT do end                  -- the move-toward of 0x7C0F0A / 0x7C0F70
    if tgt > cur then local v = f32(step + cur); if v < tgt then return v end return f32(tgt) end
    if tgt < cur then local v = f32(cur - step); if v > tgt then return v end return f32(tgt) end
    return cur
end

-- 0x7C0730(dT, pkt)
function CarRender:engineShake(dT, p) for _ in next, NOJIT do end
    local ET, g = self.ET, self.eng
    if C.ZERO < self.kickT then self.kickT = f32(self.kickT - dT) end
    if self.kick ~= 0 then
        local v = self.wb.vel
        local spd = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
        local A, Bk = ecarField(ET, "da27cd35") * C.DEG2RAD, ecarField(ET, "24e25513") * C.DEG2RAD
        local gi = p.gear - 2
        if C.ZERO < A and C.ZERO < Bk and gi >= 0 and C.CLOCK_WRAP < spd then
            local M, a = self.block.M, self.wb.acc
            local lonG = (a[1] * M[1] + a[2] * M[2] + a[3] * M[3]) * C.INV_G
            local R = ramp(abs(lonG), C.KICK_LO, C.KICK_HI)
            local s = sin(abs(self.kick) * C.HALF * C.TAU)
            g.kickAmp = f32(s * R * C.KICK_POW ^ gi * Bk)
            if C.ZERO < self.kick then
                local x = self.kick - (A / Bk) * dT
                self.kick = f32(0 < x and x or 0)
            elseif self.kick < C.ZERO then
                g.kickAmp = f32(g.kickAmp * C.QUARTER)
                local x = (A / Bk) * dT + self.kick
                self.kick = f32(x < 0 and x or 0)
            end
        else self.kick = f32(0); g.kickAmp = f32(0) end
    else g.kickAmp = f32(0) end
    local d = p.power - g.thr
    if abs(d) < C.THR_EPS then d = 0 end
    local rate = d / dT
    local n = d + g.thr
    if not (n < C.ONE) then n = C.ONE elseif not (C.ZERO < n or n == C.ZERO) then n = C.ZERO end
    g.thr = f32(n)
    g.d8 = f32(p.d8)
    if p.dc ~= 0 then g.rev = f32(p.dc)
    else
        local G = p.rpm * ecarField(ET, "e2c63383") * p.power * C.DEG2RAD
        local step = ecarField(ET, "faad3e61") * C.DEG2RAD * dT
        local T = ramp(rate * ecarField(ET, "564773be"), 0, C.THR_RAMP_HI) * G
        local v = self:toward(g.rev, T, step)
        if not (v < G) then v = G end
        if not (C.ZERO < v) and v ~= C.ZERO then v = C.ZERO end
        g.rev = f32(v)
    end
    if p.e0 ~= 0 then g.idle = f32(p.e0)
    else
        local k1, k2 = ecarField(ET, "f947fe58") * C.DEG2RAD, ecarField(ET, "e91f59bd") * C.DEG2RAD
        g.idle = f32(sinRad(self.clock * ecarField(ET, "80e657ff") * C.TAU) * (k1 * p.rpm + k2) * p.rpm)
    end
end

-- 0x7C1B10: lean, shake and the engine terms applied to the body; wheels kept in place
function CarRender:applyLean() for _ in next, NOJIT do end
    local B, ET = self.block, self.ET
    local function W(set) for _ in next, NOJIT do end local o = {}; for j = 1, 4 do for _ in next, NOJIT do end o[j] = mmul(set[j], B.M) end; return o end
    local T1, T2, T3 = W(B.M1), W(B.M2), W(B.M3)
    -- ride +0x480 (ride = CarRenderInfo +0x3F0; 0 without one): 0 for a new ride, the record's ride height +0x468
    -- for a ride built from an FE record (0x4AE930, 0x4AEDC3)
    local rideH = self.ride and self.ride.ride480 or 0
    local A = self.eng.idle + self.eng.rev + self.shake[1] + self.flat[1] + self.roll + self.slip[2]
    local Bv = ecarField(ET, "e95257c2") * C.DEG2RAD + self.eng.d8 + self.eng.kickAmp + self.shake[2] + self.flat[2] + self.pitch + self.slip[2]
    local h = (self.E.F(0x11C) - rideH) * C.IN2M + self.slip[3] + self.shake[3] + self.flat[3]
    local R = mmul(rotX(ang16(f32(A))), rotY(ang16(f32(Bv))))
    local M = mmul(R, copy16(B.M))
    M[13] = f32(h * M[9] + M[13]); M[14] = f32(h * M[10] + M[14]); M[15] = f32(h * M[11] + M[15])
    local Mi = invAffine(M)
    B.M = M
    for j = 1, 4 do for _ in next, NOJIT do end B.M1[j] = mmul(T1[j], Mi); B.M2[j] = mmul(T2[j], Mi); B.M3[j] = mmul(T3[j], Mi) end
    local L = ecarField(ET, "24cb15ea") * C.IN2M
    if C.ZERO < L then
        local m = -math.huge
        for j = 1, 4 do for _ in next, NOJIT do end local v = B.M1[j][15] + self.wheelR[j]; if j == 1 or not (m > v) then m = v end end
        if L < m then
            local d = m - L
            M[13] = f32(M[9] * d + M[13]); M[14] = f32(M[10] * d + M[14]); M[15] = f32(M[11] * d + M[15])
            M[16] = f32(d * C.ZERO + M[16])
            for _, set in ipairs({ B.M1, B.M2, B.M3 }) do for _ in next, NOJIT do end for j = 1, 4 do for _ in next, NOJIT do end set[j][15] = f32(set[j][15] - d) end end
        end
    end
end

local M = {}
M.CarRender, M.toWMatrix, M.mmul, M.invAffine, M.rotX, M.rotY, M.rotZ, M.ident = CarRender, toWMatrix, mmul, invAffine, rotX, rotY, rotZ, ident
M.sin16, M.cos16 = function(a) for _ in next, NOJIT do end return sin16(a) end, function(a) for _ in next, NOJIT do end return cos16(a) end
return M
