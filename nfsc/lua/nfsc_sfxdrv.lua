--@name NFSC sound driver
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of the main-thread half of chassis_port/web/nfsc_sfxplay.js (SPEC.md 26.14, PORT_EXCEPTIONS 20): LEVEL,
-- Motor (HybridMotor / HybridNGEngine stream volumes), CarSfx (per frame: the engine parameters and the voice
-- operations) and FeSfx (the FE sound index -> sample). The mixer SfxCore is not ported: the chip plays the operations
-- on bass channels (nfsc_sound.lua). APPROX values are the JS's (see its comments).
-- Output arrays engine.rpm / gain / pitch are 1-based (synth k at [k + 1]); sample indices stay 0-based.

local U = require("nfsc_util.lua")
local CS = require("nfsc_carsound.lua")
local SS = require("nfsc_sfxstate.lua")
local X = require("nfsc_sfxctl.lua")
local S3 = require("nfsc_sfx3d.lua")
local f32 = U.f32
local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max

local M = {}
local function clamp(x, a, b) for _ in next, NOJIT do end if x < a then return a elseif x > b then return b end return x end
local function sat(x) for _ in next, NOJIT do end return clamp(x, 0, 1) end
local LEVEL = { motor = 0.5, aems = 0.5, master = 0.72, shift = 0.55, swtn = 0.45, whine = 0.22, turbo = 0.35, blowoff = 0.5,
    nos = 0.45, road = 0.32, wind = 0.30, skid = 0.5, fe = 0.5 }
M.LEVEL = LEVEL

-- ------------------------------------------------------------------ SFXCTL_HybridMotor stream volumes (the JS's notes)
local Motor = {}
Motor.__index = Motor
function Motor.new(A, step, ftol) for _ in next, NOJIT do end
    local function u(o) for _ in next, NOJIT do end local i = A:i32(o); if i >= 0 then return i end return i + 4294967296 end
    local self = setmetatable({ A = A, u = u, step = step, ftol = ftol }, Motor)
    local c4, d8 = u(0xC4), u(0xD8)
    local w = c4 - d8
    self.pts = { 0, 0, d8, 0, f32(d8 + w * A:f32(0xD0)), 1, f32(c4 - w * A:f32(0xC8)), 1, c4, 0 }
    self.win = { n = 4, buf = { [0] = 0, 0, 0, 0 }, cnt = 4, idx = 0, sum = 0, avg = 0 }
    self.a8 = 0; self.ac = 0; self.b0 = 0; self.bc = 0; self.c0 = 0; self.c4 = 0; self.c8 = 0
    self.v34 = 0; self.v38 = 0; self.v3C = 0; self.v70 = 0
    return self
end
function Motor:curve(x) for _ in next, NOJIT do end                                    -- 0x6A1CE0 (pts flat, 1-based: x at 2i - 1, y at 2i)
    local Pt = self.pts
    local n = #Pt / 2
    if (x < Pt[1]) ~= (x == Pt[1]) then return Pt[2] end
    if Pt[2 * n - 1] <= x then return Pt[2 * n] end
    for i = 0, n - 2 do for _ in next, NOJIT do end
        local x0, y0, x1, y1 = Pt[2 * i + 1], Pt[2 * i + 2], Pt[2 * i + 3], Pt[2 * i + 4]
        if x0 <= x and x < x1 then
            local dx = x1 - x0
            if abs(dx) <= 1e-6 then return (y1 - y0) * 0.5 + y0 end
            return ((x - x0) / dx) * (y1 - y0) + y0
        end
    end
    return Pt[2]
end
function Motor:push(x) for _ in next, NOJIT do end                                     -- 0x6A2050
    local W = self.win
    if W.cnt < W.n then W.cnt = W.cnt + 1 end
    W.sum = f32(f32(x + W.sum) - W.buf[W.idx])
    W.buf[W.idx] = f32(x); W.idx = W.idx + 1
    W.avg = f32(W.sum / W.cnt)
    if W.idx >= W.n then W.idx = 0 end
end
function Motor:reset(x) for _ in next, NOJIT do end                                    -- 0x6A20F0
    local W = self.win
    for i = 0, W.n - 1 do for _ in next, NOJIT do end W.buf[i] = f32(x) end
    W.cnt = W.n; W.avg = f32(x); W.sum = f32(W.n * x)
end
function Motor:update(S, E, Sh, AT, rpm) for _ in next, NOJIT do end
    local A, u, ftol, W = self.A, self.u, self.ftol, self.win
    self.a8 = f32(S.x60 - self.b0)
    self.ac = f32(E.x118 - E.x11C)
    self.b0 = S.x60
    if S.x58.xB0 ~= 0 then self:push(self.ac)
    elseif AT.x80 ~= 0 then self:reset(AT.x80 == 1 and self.a8 or self.ac)
    elseif Sh.x34 == 0 then self:push(self.a8)
    elseif Sh.x34 == 5 then self:reset(self.ac)
    elseif Sh.x38 == 2 then self:reset(abs(self.a8))
    else self:push((Sh.x34 == 2 or Sh.x34 == 3) and abs(self.ac) or self.ac) end
    local sum = 0
    for i = 0, W.n - 1 do for _ in next, NOJIT do end sum = f32(sum + W.buf[i]) end
    W.sum = sum; W.avg = f32(f32(1 / max(W.cnt, 1)) * sum)
    local t = sat(f32(E:vf4C() / 35))
    local v = f32(abs(f32(W.avg + 10)))
    local fa = sat(f32(1 - (A:f32(0x100) - v) / A:f32(0x100)))
    local fb = sat(f32(1 - (A:f32(0xE0) - v) / A:f32(0xE0)))
    local function lerp(a, b, f) for _ in next, NOJIT do end return f32((b - a) * f + a) end
    local H3, H4 = lerp(A:f32(0xE4), A:f32(0xF8), fa), lerp(A:f32(0x104), A:f32(0x11C), fa)
    local cv = self:curve(rpm)
    local L1 = f32(cv * lerp(A:f32(0x118), A:f32(0xB4), fb) + f32(1 - cv))
    local Ld = f32(cv * lerp(A:f32(0xC0), A:f32(0x10C), fb))
    local La = f32(cv * lerp(A:f32(0x114), A:f32(0xF0), fb))
    local tBC, tC4, tC0 = lerp(L1, H3, t), f32(-Ld * t + Ld), lerp(La, H4, t)
    local smooth
    if S.x34.x1C8 == 0 and Sh.x34 == 0 then smooth = AT.x80 ~= 1 else smooth = Sh.x34 ~= 2 end
    if smooth then
        local st = self.step
        local function stp(cur, to) for _ in next, NOJIT do end
            if to > cur + st then return f32(cur + st) elseif to < cur - st then return f32(cur - st) end
            return f32(to)
        end
        self.bc = stp(self.bc, tBC); self.c0 = stp(self.c0, tC0); self.c4 = stp(self.c4, tC4)
    else self.bc = tBC; self.c0 = tC0; self.c4 = tC4 end
    local s = f32(E.xD0 * f32(1 / 32767))
    local function lim(cur, x) for _ in next, NOJIT do end
        if not smooth then return x end
        if x > cur + 7000 then return cur + 7000 elseif x < cur - 7000 then return cur - 7000 end
        return x
    end
    local n34 = ftol(ftol(lerp(u(0xBC), u(0x110), t)) * self.bc * s)
    local n38, n3C = ftol(u(0xFC) * self.c0 * s), ftol(u(0xD4) * self.c4 * s)
    self.v34 = lim(self.v34, n34); self.v38 = lim(self.v38, n38); self.v3C = lim(self.v3C, n3C)
    self.v70 = ftol(u(0x110) * s)
    self.v70 = ftol(self.v70 * E.xEC)
    self.v34 = ftol(self.v34 * E.x108); self.v38 = ftol(self.v38 * E.x108); self.v3C = ftol(self.v3C * E.x108)
end
M.Motor = Motor

-- ------------------------------------------------------------------ CarSfx
local CarSfx = {}
CarSfx.__index = CarSfx
M.CarSfx = CarSfx
-- deps: {db (SS.AttribDB), audiosystem (samples.json .audiosystem), rand (0..1, the JS's Math.random)}. car: the
-- chassis Car; data: its car data; levels / attrs: installed levels by upgrade type (0-based keys) / attributes
function CarSfx.new(deps, carName, data, car, levels, attrs) for _ in next, NOJIT do end
    levels = levels or {}
    attrs = attrs or data.attrs
    local db = deps.db
    local self = setmetatable({ car = car, attrs = attrs, rand = deps.rand or math.random }, CarSfx)
    self.conn = CS.CarSoundConn.new(car)
    local C = self.conn.C
    self.C = C
    local mx = {}
    for i = 0, 6 do for _ in next, NOJIT do end mx[i] = 0 end
    for _, t in ipairs((data.upgrades and data.upgrades.types) or {}) do for _ in next, NOJIT do end mx[t.type] = t.max end
    local pv = SS.PVehicleSnd.new(db, carName, levels, mx)
    SS.carStructAttrib(db, C, pv, attrs.engine, attrs.transmission)
    local S = SS.CarState.new(db, 2, 0)
    self.S = S
    self.env = { ticks = 0, clock = 0, seed = { s = 0x12345 }, g = { a8dd1c = 0, a8dd20 = 0 } }
    local function mix() for _ in next, NOJIT do end
        local a = {}
        for i = 0, 15 do for _ in next, NOJIT do end a[i] = 0 end
        return { a = a, set = function(_, ch, v) for _ in next, NOJIT do end a[ch] = U.toi32(v) end, get = function(_, ch) for _ in next, NOJIT do end return a[ch] end }
    end
    self.camDist = 5; self.prevDist = nil; self.useL = false
    self.L = S3.Listener.new()
    self.cams = { nil, S3.CameraSnd.new(), nil }
    local c3d = S3.Ctl3DCarPos.new({ eax = { x5C = 0 }, pause = function() for _ in next, NOJIT do end return 0 end })
    self.c3d = c3d
    c3d.ms = mix()
    c3d.vf1C = function() for _ in next, NOJIT do end end
    c3d.vf24 = function(_, dt) for _ in next, NOJIT do end
        if self.useL then c3d:update(dt, self.L) else c3d.ms:set(0, 500); c3d.ms:set(1, 500) end
    end
    c3d.vf30 = function() for _ in next, NOJIT do end end
    local K = X.makePlayerControllers(self.env, S, c3d)
    self.K = K
    K.E.ms = mix(); K.P.ms = mix(); K.Sh.ms = mix()
    S.x20 = K.list
    S.xB4 = 1
    S:attach(C, SS.newGlobals())
    local ex, en = S.xD0, S.xE0
    local function lc(s) for _ in next, NOJIT do end if s then return string.lower(s) end return nil end
    self.gins = { lc(ex:str(0x20)), lc(ex:str(4)), lc(en:str(0x20)), lc(en:str(4)) }
    self.rpmLo = ex:f32(0x120)
    self.rpmHi = min(ex:f32(0xE8), en:f32(0xE8))
    self.minRpm = { 0, 0, 0, 0 }
    self.mot = { Motor.new(ex, 0.2, deps.ftol), Motor.new(en, 0.08, deps.ftol) }
    local A = deps.audiosystem or {}
    local function first(l) for _ in next, NOJIT do end return l and l[1] or nil end
    self.banks = {
        shift = lc(S.xF0:str(4)), turbo = lc(S.x100:str(4)),
        swtn = lc(ex:name(0xEE501C6A, 0)), whine = lc(ex:name(0xEE501C6A, 1)),
        aemsEx = lc(ex:str(0xC)), aemsEn = lc(en:str(0xC)),
        nos = lc(first(A.nitrous)), skid = lc(first(A.skids)), road = lc(first(A.roadnoise)), wind = lc(first(A.wind)),
    }
    self.forced = S.x100.ckey ~= 0xEEC2271A and not S.x100.null
    self.sc = self.banks.turbo ~= nil and string.find(self.banks.turbo, "_sc_", 1, true) ~= nil
    local TS = S.x100
    self.tsfx = { lvl = TS:i32(8), max = TS:f32(0xC), boff = TS:u32(0x14), decay = TS:field(0xFDF3BC20, 0):f32(0) }
    self.turbo = { f4 = 0, s68 = 0, frac = 0 }
    self.bankInfo = {}
    self.out = { engine = { rpm = { 0, 0, 0, 0 }, gain = { 0, 0, 0, 0 }, pitch = { 1, 1, 1, 1 }, cutoff = 24000, pan = 0 }, master = LEVEL.master, doppler = 1, ops = {} }
    self.dopV = 0
    self.st = { nos = 0, nosT = 0, loops = {}, skid = 0, mash = 0 }
    self.events = {}
    return self
end
function CarSfx:setSynthRanges(mins) for _ in next, NOJIT do end self.minRpm = { mins[1], mins[2], mins[3], mins[4] } end
-- name -> list (0-based sample index -> {loop, rate, frames} or false)
function CarSfx:setBankInfo(name, info) for _ in next, NOJIT do end self.bankInfo[name] = info end
function CarSfx:sampleLen(bank, i) for _ in next, NOJIT do end
    local b = self.bankInfo[bank]
    local s = b and b[i]
    if s and s.rate and s.rate > 0 then return s.frames / s.rate end
    return 0
end
function CarSfx:idx(bank, looped) for _ in next, NOJIT do end
    local b = self.bankInfo[bank]
    if not b then return {} end
    local r = {}
    for i = 0, (b.n or 0) - 1 do for _ in next, NOJIT do end local s = b[i]; if s and ((s.loop >= 0) == looped) then r[#r + 1] = i end end
    return r
end
function CarSfx:loopVoice(id, bank, i, gain, pitch, pan) for _ in next, NOJIT do end
    local ops, on = self.out.ops, self.st.loops[id]
    if gain > 0.001 and i ~= nil then
        if not on or on == 0 then ops[#ops + 1] = { op = "play", id = id, bank = bank, i = i, loop = true, gain = gain, pitch = pitch, pan = pan }; self.st.loops[id] = 1
        else ops[#ops + 1] = { op = "set", id = id, gain = gain, pitch = pitch, pan = pan } end
    elseif on and on ~= 0 then ops[#ops + 1] = { op = "stop", id = id }; self.st.loops[id] = 0 end
end
function CarSfx:oneShot(name, bank, i, gain, pitch, pan) for _ in next, NOJIT do end
    if i == nil or not self.bankInfo[bank] then return end
    local ops = self.out.ops
    ops[#ops + 1] = { op = "play", bank = bank, i = i, gain = gain, pitch = pitch, pan = pan, attack = 0 }
    self.events[#self.events + 1] = { t = self.env.clock, name = name, bank = bank, i = i }
end
local BP = { { nil, 0x48, 0x4C }, { 0x50, 0x54, 0x58 }, { 0x5C, 0x60, 0x64 }, { 0x68, 0x6C, 0x70 }, { nil, 0x28, 0x2C }, { 0x30, 0x34, 0x38 }, { 0x3C, 0x40, 0x44 } }
-- the AEMS sampled engine (APPROX, the JS's notes)
function CarSfx:aemsLayer(tag, I, Mo, bank, rpm, t, distG, pan) for _ in next, NOJIT do end
    if not bank or not self.bankInfo[bank] then return end
    local function u(o) for _ in next, NOJIT do end return I:i32(o) end
    local function tri(r, a, p, e) for _ in next, NOJIT do end
        if a == nil then if r <= p then return 1 elseif r >= e then return 0 end return (e - r) / (e - p) end
        if r <= a or r >= e then return 0 elseif r < p then return (r - a) / (p - a) end
        return (e - r) / (e - p)
    end
    local vol, G = clamp(Mo.v34 / 0x7FFF, 0, 1), LEVEL.aems * distG
    for i = 0, 7 do for _ in next, NOJIT do end
        local ref, lv = u(0x74 + 4 * i), clamp(u(0x94 + 4 * i) / 0x7FFF, 0, 1)
        local g, pitch
        if i < 7 then
            local b = BP[i + 1]
            local w = tri(rpm, b[1] ~= nil and u(b[1]) or nil, u(b[2]), u(b[3]))
            g = G * vol * lv * w * (i < 4 and 1 - t or t)
            pitch = ref > 0 and clamp(rpm / ref, 0.25, 4) or 1
        else
            g = G * clamp(Mo.v70 / 0x7FFF, 0, 1) * lv
            pitch = ref > 0 and clamp(rpm / ref, 0.25, 4) or 1
        end
        self:loopVoice(tag .. i, bank, i, g, pitch, pan)
    end
end
-- V8's Math.hypot (max-scaled, Kahan-compensated sum), as the JS's pan / distance use it
local function hypot(a, b, c) for _ in next, NOJIT do end
    local xs = { abs(a), abs(b), abs(c) }
    local m = max(xs[1], xs[2], xs[3])
    if m == math.huge then return math.huge end
    if m == 0 then return 0 end
    local sum, comp = 0, 0
    for i = 1, 3 do for _ in next, NOJIT do end
        local n = xs[i] / m
        local summand = n * n - comp
        local pre = sum + summand
        comp = (pre - sum) - summand
        sum = pre
    end
    return sqrt(sum) * m
end
local function cross(u, f) for _ in next, NOJIT do end return { u[2] * f[3] - u[3] * f[2], u[3] * f[1] - u[1] * f[3], u[1] * f[2] - u[2] * f[1] } end
-- one frame after the world-body update: wb = CarRender.wb; view = {pos, fwd, up (physics, 1-based), V (camera view
-- matrix, 1-based 16), camDt} or nil
function CarSfx:update(dt, wb, view) for _ in next, NOJIT do end
    local C, S, K, env, car = self.C, self.S, self.K, self.env, self.car
    self.conn:update(dt, wb)
    self.useL = view ~= nil and view.V ~= nil
    if self.useL then
        self.cams[2]:update(view.V, (view.camDt and view.camDt > 0) and view.camDt or dt)
        self.L:update(function(i) for _ in next, NOJIT do end if i == 0 then return S end return nil end, self.cams)
    end
    env.ticks = U.toi32(env.ticks + math.floor(dt * 4000 + 0.5))
    env.clock = f32(env.clock + dt)
    S.x3C = f32(S.x3C + dt)
    for _, o in ipairs(K.list) do for _ in next, NOJIT do end
        o:vf24(dt); o:vf30()
        if o == K.E then
            local x = clamp(K.E:vf44(), 1000, 10000)
            self.rpm = f32(self.rpmLo + (x - 1000) * (1 / 9000) * (self.rpmHi - self.rpmLo))
            for _, m in ipairs(self.mot) do for _ in next, NOJIT do end m:update(S, K.E, K.Sh, K.AT, self.rpm) end
        end
    end
    local pan, dist, vr = 0, 5, 0
    local m3 = self.c3d.ms
    if view then
        local b = car.body.pos
        local d = { b[1] - view.pos[1], b[2] - view.pos[2], b[3] - view.pos[3] }
        local d3 = max(0.5, hypot(d[1], d[2], d[3]))
        local r = cross(view.up, view.fwd)
        local rn = hypot(r[1], r[2], r[3])
        if rn == 0 then rn = 1 end
        pan = clamp((d[1] * r[1] + d[2] * r[2] + d[3] * r[3]) / rn / d3, -1, 1)
        dist = d3
    end
    if self.useL then
        local d1 = m3:get(1)
        if d1 >= 0 then dist = max(0.5, d1 / 100) end
    end
    if self.useL ~= self.prevUseL then self.prevDist = nil; self.prevUseL = self.useL end
    if self.prevDist ~= nil and dt > 0 then vr = (dist - self.prevDist) / dt end
    self.prevDist = dist
    if dt > 0 then self.dopV = self.dopV + (clamp(vr, -150, 150) - self.dopV) * min(1, dt / 0.25) end
    self.camDist = dist
    local doppler = clamp(343 / (343 + self.dopV), 0.7, 1.4)
    local distG = clamp(6 / dist, 0.05, 1)
    local E, Sh = K.E, K.Sh
    local out = self.out
    out.ops = {}; out.doppler = doppler
    local x = clamp(E:vf44(), 1000, 10000)
    local rpm = self.rpm
    local eo = out.engine
    eo.rpm[1] = max(rpm, self.minRpm[1]); eo.rpm[2] = eo.rpm[1]
    eo.rpm[3] = max(rpm, self.minRpm[3]); eo.rpm[4] = eo.rpm[3]
    local pa = (rpm < self.minRpm[1] and self.minRpm[1] > 0) and f32(rpm / self.minRpm[1]) or 1
    local pb = (rpm < self.minRpm[3] and self.minRpm[3] > 0) and f32(rpm / self.minRpm[3]) or 1
    eo.pitch[1] = pa; eo.pitch[2] = pa; eo.pitch[3] = pb; eo.pitch[4] = pb
    local M0, M1 = self.mot[1], self.mot[2]
    local G = LEVEL.motor * distG / 0x7FFF
    eo.gain[1] = M0.v38 * G; eo.gain[2] = M0.v3C * G
    eo.gain[3] = M1.v38 * G; eo.gain[4] = M1.v3C * G
    local tl = sat(f32(E:vf4C() / 35))
    self:aemsLayer("aex", S.xD0, M0, self.banks.aemsEx, rpm, tl, distG, pan)
    self:aemsLayer("aen", S.xE0, M1, self.banks.aemsEn, rpm, tl, distG, pan)
    eo.cutoff = E.x134
    eo.pan = pan
    local rn = (x - 1000) / 9000
    local thr = sat(S.x5C / 100)
    -- ---- shift
    local sh, sw, rpm60 = self.banks.shift, self.banks.swtn, S.x60
    local up = Sh.x34 >= 1 and Sh.x34 <= 3
    if Sh.x28 ~= 0 then self:oneShot(up and "upshift" or "downshift", sh, up and 1 or 0, LEVEL.shift * distG, 1, pan) end
    if Sh.x29 ~= 0 and rpm60 >= 7000 then self:oneShot("disengage", sw, 0, LEVEL.swtn * distG, 1, pan) end
    if Sh.x2A ~= 0 and Sh.x64 >= 7000 then self:oneShot("engage", sw, 1, LEVEL.swtn * distG, 1, pan) end
    if Sh.x2B ~= 0 then self:oneShot("blip", sw, 1, LEVEL.swtn * distG, 1, pan) end
    if Sh.x2C ~= 0 then self:oneShot("release", sw, 0, LEVEL.swtn * distG, 1, pan) end
    local maxr = C.x04 > 0 and C.x04 or 10000
    local wr = sat(rpm60 / maxr)
    self:loopVoice("whine", self.banks.whine, Sh.x2D ~= 0 and 0 or nil, LEVEL.whine * wr * distG, 0.6 + 0.8 * wr, pan)
    local ops = out.ops
    if Sh.x2E ~= 0 and self.st.mash == 0 then
        ops[#ops + 1] = { op = "play", id = "mash", bank = sh, i = 2, gain = LEVEL.shift * distG, pitch = 1, pan = pan, attack = 0 }
        self.events[#self.events + 1] = { t = env.clock, name = "brake mash", bank = sh, i = 2 }
    elseif Sh.x2E == 0 and self.st.mash ~= 0 then ops[#ops + 1] = { op = "stop", id = "mash" } end
    self.st.mash = Sh.x2E
    -- ---- turbo / supercharger
    local tb, Tu, tf = self.banks.turbo, self.turbo, self.tsfx
    if self.forced and tb then
        local e124 = E:vf4C()
        local f8 = e124 > 20 and f32(e124 * 0.01) or 0
        if f8 > 0.01 then Tu.s68 = f32(f8 + Tu.s68) else Tu.s68 = f32(Tu.s68 - tf.decay) end
        local sp = Tu.s68 <= 0 and 0 or Tu.s68
        if tf.max < sp then sp = tf.max end
        local r = (math.floor(rpm60 + 0.5) - 1000) * 0.01
        local rr = r > 0 and min(r, 1) or 0
        local cap = f32(f32(rr * 0.6 + 0.4) * tf.max)
        if cap < sp then sp = cap end
        Tu.s68 = f32(sp)
        Tu.frac = tf.max > 0 and Tu.s68 / tf.max or 0
        if Tu.f4 == 0 then if e124 > 20 then Tu.f4 = 1 end
        elseif Tu.f4 == 1 then
            if e124 < 20 then
                Tu.f4 = 2
                local k = Tu.frac > 0.968 and 2 + math.floor(self.rand() * 2) or 1
                self:oneShot("blowoff", tb, k, LEVEL.blowoff * sat(tf.boff * Tu.frac / 0x7FFF) * distG, 1, pan)
                self.st.boffEnd = env.clock + (self:sampleLen(tb, k) or 0)
                Tu.s68 = 0
            end
        elseif Tu.f4 == 2 and env.clock >= self.st.boffEnd then Tu.f4 = 0 end
        local lv, fr = LEVEL.turbo * sat(tf.lvl / 0x7FFF) * distG, Tu.frac
        if self.sc then
            self:loopVoice("turbo0", tb, 0, lv * (0.25 + 0.75 * thr) * sat(rn * 1.5), 0.6 + 0.9 * rn, pan)
            self:loopVoice("turbo1", tb, 4, lv * 0.4 * fr * thr, 0.8 + 0.4 * rn, pan)
        else
            self:loopVoice("turbo0", tb, 0, lv * fr * (0.3 + 0.7 * thr), 0.7 + 0.6 * fr, pan)
            self:loopVoice("turbo1", tb, 4, lv * 0.5 * sat((fr - 0.6) / 0.4) * thr, 0.9 + 0.2 * fr, pan)
        end
    end
    -- ---- nitrous
    local nb = self.banks.nos
    if self.st.nos == 0 and C.x1B0 ~= 0 then self:oneShot("nos on", nb, 2, LEVEL.nos * distG, 1, pan); self.st.nosT = env.clock end
    if self.st.nos ~= 0 and C.x1B0 == 0 then self:oneShot("nos off", nb, 1, LEVEL.nos * distG, 1, pan); self.st.nosT = env.clock end
    local nramp = C.x1B0 ~= 0 and sat((env.clock - self.st.nosT) / 0.4) or 1 - sat((env.clock - self.st.nosT) / 1.0)
    local nosOn = C.x1B0 ~= 0 or (self.st.loops.nos ~= nil and self.st.loops.nos ~= 0)
    self:loopVoice("nos", nb, 0, nosOn and LEVEL.nos * nramp * distG or 0, 1, pan)
    self.st.nos = C.x1B0
    -- ---- road noise / wind
    local v = C.xA4
    local ground = 0
    for _, w in ipairs(C.wheels) do for _ in next, NOJIT do end if w.x10 ~= 0 then ground = ground + 1 end end
    ground = ground / 4
    self:loopVoice("road", self.banks.road, self:idx(self.banks.road, true)[1], LEVEL.road * sat(v / 35) * ground * distG, 0.6 + 0.6 * sat(v / 60), pan)
    local wv = sat(v / 70)
    self:loopVoice("wind", self.banks.wind, self:idx(self.banks.wind, true)[1], LEVEL.wind * (wv * wv) * distG, 0.8 + 0.5 * wv, pan)
    -- ---- skids
    local slip = 0
    for _, w in ipairs(C.wheels) do for _ in next, NOJIT do end if w.x10 ~= 0 then slip = max(slip, abs(w.x04) + 0.5 * abs(w.x00)) end end
    local sg = sat((slip - 2.5) / 7)
    self.st.skid = self.st.skid + (sg - self.st.skid) * min(1, dt * 12)
    local sk = self.banks.skid
    if self.bankInfo[sk] then
        local on = self.st.loops.skid
        local g, pitch = LEVEL.skid * self.st.skid * distG, 0.9 + 0.25 * self.st.skid
        if g > 0.002 then
            if not on or on == 0 then
                ops[#ops + 1] = { op = "play", id = "skid", bank = sk, seq = self:idx(sk, false), gain = g, pitch = pitch, pan = pan }
                self.st.loops.skid = 1
                self.events[#self.events + 1] = { t = env.clock, name = "skid", bank = sk }
            else ops[#ops + 1] = { op = "set", id = "skid", gain = g, pitch = pitch, pan = pan } end
        elseif on and on ~= 0 then ops[#ops + 1] = { op = "stop", id = "skid" }; self.st.loops.skid = 0 end
    end
    return out
end

-- ------------------------------------------------------------------ FE sounds (the JS's notes)
local FeSfx = {}
FeSfx.__index = FeSfx
M.FeSfx = FeSfx
M.FE_BANKS = { "fe_mb.abk", "fe_common_mb.abk", "fe_common_drift_mb.abk" }
-- fe: fe_sounds.json
function FeSfx.new(fe) for _ in next, NOJIT do end
    local self = setmetatable({ fe = fe, loop = 0, map = {} }, FeSfx)
    for i, e in ipairs(fe.map) do for _ in next, NOJIT do end self.map[i] = { tonumber(e[1], 16), e[2] } end
    return self
end
function FeSfx:table(bank, ev) for _ in next, NOJIT do end
    local b = U.key(self.fe.banks, bank)
    local t = b and U.key(b, ev)
    return t and t[1] or {}
end
function FeSfx:play(i) for _ in next, NOJIT do end
    local ops, G = {}, LEVEL.fe
    local function shot(bank, ev) for _ in next, NOJIT do end
        local s = self:table(bank, ev)[i + 1]
        if s ~= nil and s >= 0 then ops[#ops + 1] = { op = "play", bank = bank, i = s, gain = G, pitch = 1, pan = 0, attack = 0 } end
    end
    if i < 199 or (i > 399 and i < 420) then
        if i == 0x14 then
            if self.loop == 0 then
                local s = self:table("fe_common_mb.abk", "PlayCommonSample")[i + 1]
                if s and s >= 0 then ops[#ops + 1] = { op = "play", id = "fe14", bank = "fe_common_mb.abk", i = s, loop = true, gain = G, pitch = 1, pan = 0, attack = 0 }; self.loop = 1 end
            end
        elseif i == 0x2A then if self.loop ~= 0 then ops[#ops + 1] = { op = "stop", id = "fe14" }; self.loop = 0 end
        elseif i >= 400 then shot("fe_common_drift_mb.abk", "PlayDriftSample")
        else shot("fe_common_mb.abk", "PlayCommonSample") end
    elseif i ~= 199 and i < 399 then shot("fe_mb.abk", "PlayFrontEndSample") end
    return ops
end
return M
