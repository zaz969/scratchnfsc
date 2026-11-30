--@name NFSC camera
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_camera.js: the player drive camera (CDActionDrive 0x4972C0 / update 0x484C10),
-- its CameraAnchor (0x482990, update 0x479660) and the CubicCameraMover (ctor 0x496100, vtable 0x9C7900, update
-- vf8 0x4921B0), traced from NFSC.exe (SPEC.md 16). The JS is the reference; tools/parity_camera.py compares them.
--
-- Frames: the camera code works in the game's z-up world W. The physics frame (x right, y up, z forward) maps to
-- it as W = (z, -x, y). Matrices are D3D row-major 4x4 arrays of 16, 1-based here (the JS's m[0] is m[1], m[12] the
-- translation x is m[13]); a row vector p maps to p*M (D3DXVec3Transform, 0x70E080). The view matrix built by
-- 0x71B430 has view x = right, y = down, z = forward. The trig helpers are the game's own: 0x46DC30 (sin
-- polynomial), 0x46DFD0 (atan table), 0x46DE10 (asin table). No world (PORT_EXCEPTIONS 5): see the JS's header.

local CH = require("nfsc_chassis.lua")
local f32, trunc = CH.f32, CH.trunc
local sqrt, abs, floor = math.sqrt, math.abs, math.floor
local band, bor, bxor, lshift, arshift, tobit = bit.band, bit.bor, bit.bxor, bit.lshift, bit.arshift, bit.tobit

local K                       -- exe constants (car data camera.exe.consts), set by the ChaseCamera ctor
local function fv(v) for _ in next, NOJIT do end return { f32(v[1]), f32(v[2]), f32(v[3]) } end
local function fm(m) for _ in next, NOJIT do end local o = {}; for i = 1, 16 do for _ in next, NOJIT do end o[i] = f32(m[i]) end; return o end

-- 32-bit integer multiply (JS Math.imul): exact through 16-bit halves
local function imul(a, b) for _ in next, NOJIT do end
    local au, bu = tobit(a) % 4294967296, tobit(b) % 4294967296
    local lo = (au % 65536) * bu
    local hi = floor(au / 65536) * (bu % 65536)
    return tobit((lo + hi * 65536) % 4294967296)
end

-- ------------------------------------------------------------- vectors / matrices (W space)
local function dot(a, b) for _ in next, NOJIT do end return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b) for _ in next, NOJIT do end return { b[3] * a[2] - b[2] * a[3], b[1] * a[3] - b[3] * a[1], b[2] * a[1] - a[2] * b[1] } end   -- 0x46FA90
local function norm(v) for _ in next, NOJIT do end                                     -- 0x46F760: zero -> (1, 0, 0)
    local l = sqrt(v[3] * v[3] + v[2] * v[2] + v[1] * v[1])
    if l == 0 then return { 1, 0, 0 } end
    local k = 1 / l
    return { k * v[1], v[2] * k, v[3] * k }
end
local function madd(a, b, s) for _ in next, NOJIT do end return { s * b[1] + a[1], s * b[2] + a[2], s * b[3] + a[3] } end   -- 0x46F910(out, a, b, s)
local function dist(a, b) for _ in next, NOJIT do end                                  -- 0x46F610
    local x, y, z = a[1] - b[1], a[2] - b[2], a[3] - b[3]
    return sqrt(x * x + y * y + z * z)
end
local function clamp3(v, lo, hi) for _ in next, NOJIT do end                           -- 0x47CA50
    local o = {}
    for i = 1, 3 do for _ in next, NOJIT do end
        local x = lo[i] < v[i] and v[i] or lo[i]
        o[i] = hi[i] < x and hi[i] or x
    end
    return o
end
local function clamp(x, lo, hi) for _ in next, NOJIT do end if x < lo then return lo elseif x > hi then return hi end return x end
local function ramp(x, a, b) for _ in next, NOJIT do end                               -- 0x401FB0
    local d = b - a
    if d <= K.RAMP_EPS then return 0 end
    local t = (x - a) / d
    if t >= 1 then return 1 end
    if t > 0 then return t end
    return 0
end
local function ident() for _ in next, NOJIT do end return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
local function mmul(a, b) for _ in next, NOJIT do end                                  -- D3DXMatrixMultiply(out, a, b) = a*b
    local o = {}
    for r = 0, 3 do for _ in next, NOJIT do end
        local r4 = r * 4
        local a0, a1, a2, a3 = a[r4 + 1], a[r4 + 2], a[r4 + 3], a[r4 + 4]
        for c = 1, 4 do for _ in next, NOJIT do end o[r4 + c] = a0 * b[c] + a1 * b[4 + c] + a2 * b[8 + c] + a3 * b[12 + c] end
    end
    return o
end
local function xpt(p, m) for _ in next, NOJIT do end                                   -- D3DXVec3Transform (w = 1), 0x70E080 / 0x46EFE0
    return { p[1] * m[1] + p[2] * m[5] + p[3] * m[9] + m[13],
             p[1] * m[2] + p[2] * m[6] + p[3] * m[10] + m[14],
             p[1] * m[3] + p[2] * m[7] + p[3] * m[11] + m[15] }
end
local function xvec(p, m) for _ in next, NOJIT do end                                  -- D3DXVec4Transform with w = 0, 0x70E060 / 0x46EFD0
    return { p[1] * m[1] + p[2] * m[5] + p[3] * m[9],
             p[1] * m[2] + p[2] * m[6] + p[3] * m[10],
             p[1] * m[3] + p[2] * m[7] + p[3] * m[11] }
end
local function translate(t) for _ in next, NOJIT do end local m = ident(); m[13] = t[1]; m[14] = t[2]; m[15] = t[3]; return m end
-- 0x70E5A0: "inverse" of a rigid matrix = T(-p) * R^T (the transpose, also for non-orthonormal rows)
local function invRigid(m) for _ in next, NOJIT do end
    local rt = { m[1], m[5], m[9], 0, m[2], m[6], m[10], 0, m[3], m[7], m[11], 0, 0, 0, 0, 1 }
    return mmul(translate({ -m[13], -m[14], -m[15] }), rt)
end
-- 0x71B430: view matrix from eye, target, up
local function lookAt(eye, at, up) for _ in next, NOJIT do end
    local f = norm({ at[1] - eye[1], at[2] - eye[2], at[3] - eye[3] })
    local nu = { -up[1], -up[2], -up[3] }
    local x = cross(nu, f)
    local y = cross(f, x)
    x = norm(x); y = norm(y)
    local r = { x[1], y[1], f[1], 0, x[2], y[2], f[2], 0, x[3], y[3], f[3], 0, 0, 0, 0, 1 }
    return mmul(translate({ -eye[1], -eye[2], -eye[3] }), r)
end

-- ------------------------------------------------------------- 16-bit angles (65536 = 360 degrees)
-- 0x46DC30: sin of a u16 angle (movzx), range-reduced odd polynomial (constants from the exe)
local function sin16(a) for _ in next, NOJIT do end
    local x, sg = band(a, 0xffff) * K.SIN_K, 1
    if not (x < K.SIN_R3) then x = x - K.SIN_2PI
    elseif not (x < K.SIN_R1) then x = x - K.SIN_PI; sg = K.SIN_NEG1 end
    local x2 = x * x
    local x3 = x2 * x
    local x5 = x3 * x2
    local x7 = x5 * x2
    local r = x - x3 * K.SIN_C3
    r = r + x5 * K.SIN_C5
    r = r - x7 * K.SIN_C7
    r = r + x7 * x2 * K.SIN_C9
    return r * sg
end
local function cos16(a) for _ in next, NOJIT do end return sin16(tobit(a + 0x4000)) end   -- 0x46DCF0: +0x4000 then 0x46DC30
-- 0x46DFD0(x, y): atan2(y, x) as a u16 from the table 0xA4DA60 (0-based copy exe.atan0)
local ATAN
local function atan16(x, y) for _ in next, NOJIT do end
    local q = 0
    if x < 0 then q = 1; x = -x end
    if y < 0 then q = bxor(q, 3); y = -y end
    local r
    if x > y then
        local i = trunc(y / x * K.ASIN_IN)
        local j = arshift(i, 8)
        r = ATAN[j] + arshift((ATAN[j + 1] - ATAN[j]) * band(i, 255), 8)
    elseif y > x then
        local i = trunc(x / y * K.ASIN_IN)
        local j = arshift(i, 8)
        r = 0x4000 - arshift((ATAN[j + 1] - ATAN[j]) * band(i, 255), 8) - ATAN[j]
    else r = y == 0 and 0 or 0x2000 end
    if q == 3 then r = -r elseif q == 1 then r = 0x8000 - r elseif q == 2 then r = r + 0x8000 end
    return band(r, 0xffff)
end
-- 0x46DE10: asin of a float as a u16, from the segmented table 0xA4D3D8 (exe.asin_tbl)
local ASIN, ASIN_LEVELS = nil, 0
local function asin16(v) for _ in next, NOJIT do end
    local neg = false
    if v < 0 then neg = true; v = -v end
    if not (v < 1) then return (neg and 0x8000 or 0) + 0x4000 end
    local i = trunc(v * K.ASIN_IN)
    local step, edge, lvl = 0x8000, 0x8000, 0
    while edge <= i and lvl < ASIN_LEVELS do for _ in next, NOJIT do end step = arshift(step, 1); edge = edge + step; lvl = lvl + 1 end
    local base = edge - step
    local k = arshift(i - base, ASIN_LEVELS - lvl)
    local node = arshift(step, 4) * k + base
    local e = ASIN[lvl * 16 + k + 1]
    local d = trunc((v - node * K.ASIN_NODE) * e[2] * K.ASIN_OUT)
    local r = band(e[1] - d, 0xffff)
    if neg then return band(0x10000 - r, 0xffff) end
    return r
end
-- ftol(deg * 65536) then the 0xB60B60B7 multiply: integer division by 360 toward zero (0x486500, 0x4791D5)
local function deg16(deg) for _ in next, NOJIT do end return trunc(trunc(deg * K.ANG_SCALE) / 360) end
local function rotX(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[6] = c; m[7] = s; m[10] = -s; m[11] = c; return m end   -- 0x70E2F0
local function rotY(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[3] = -s; m[9] = s; m[11] = c; return m end    -- 0x70E3A0
local function rotZ(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[2] = s; m[5] = -s; m[6] = c; return m end     -- 0x70E460 -> 0x70E290

-- ------------------------------------------------------------- tables
-- 0x4818D0 / 0x481960 / 0x481580 / 0x481770: {n, min, ?, scale, data}, i = floor((x - min) * scale)
local function tblIndex(hdr, x) for _ in next, NOJIT do end
    local f = (x - hdr.min) * hdr.scale
    local i = trunc(f)
    local fi = i
    if f < fi then fi = fi - 1 end    -- the float index steps down when ftol rounded up (negative side)
    return f, i, fi
end
local function tblEval(hdr, data, x) for _ in next, NOJIT do end                       -- data: a list of numbers or of lists (1-based)
    local f, i, fi = tblIndex(hdr, x)
    local n = hdr.n
    if i < 0 then return data[1] end
    if n - 1 <= i then return data[n] end
    local t = f - fi
    local a, b = data[i + 1], data[i + 2]
    if type(a) == "number" then return t * b + (1 - t) * a end
    local o = {}
    for k = 1, #a do for _ in next, NOJIT do end o[k] = t * b[k] + (1 - t) * a[k] end   -- t*next + (1-t)*cur (0x6A1B70 / 0x47C770)
    return o
end
-- 0x6A1CE0: piecewise-linear (x, y) pairs, flat list p (1-based: p[1] x0, p[2] y0, ...)
local function pairEval(p, n, x) for _ in next, NOJIT do end
    if 1 < n then
        if x <= p[1] then return p[2] end
        if p[n * 2 - 1] <= x then return p[n * 2] end
        for k = 0, n - 2 do for _ in next, NOJIT do end
            local x0, y0, x1, y1 = p[2 * k + 1], p[2 * k + 2], p[2 * k + 3], p[2 * k + 4]
            if x0 <= x and x < x1 then
                local dx = x1 - x0
                if abs(dx) <= K.PAIR_EPS then return (y1 - y0) * K.PAIR_HALF + y0 end
                return ((x - x0) / dx) * (y1 - y0) + y0
            end
        end
    end
    return p[2]
end

-- ------------------------------------------------------------- cubic smoother (0x479B70 / 0x69FE50)
-- fields: x, v, target, target slope, a b c d, t, duration, state +0x28, replan flag +0x2A (1 from every ctor
-- call here: the curve is rebuilt from (x, v) on every update)
local Cubic = {}
Cubic.__index = Cubic
function Cubic.new(dur) for _ in next, NOJIT do end
    return setmetatable({ x = f32(0), v = f32(0), tx = f32(0), tv = f32(0), a = f32(0), b = f32(0), c = f32(0), d = f32(0),
        t = f32(0), dur = f32(dur), state = 0, replan = 1 }, Cubic)
end
function Cubic:target(x) for _ in next, NOJIT do end self.tx = f32(x); if x ~= self.x then self.state = 2 end end   -- 0x698E60 lane
function Cubic:snap() for _ in next, NOJIT do end self.x = f32(self.tx); self.v = f32(self.tv); self.state = 0 end   -- 0x479CA0 lane
function Cubic:update(dt) for _ in next, NOJIT do end                                  -- 0x69FE50(dt, 0, 0)
    if self.state ~= 1 then
        if self.state ~= 2 then return end
        self.t = f32(0)
        if self.replan == 0 then self.state = 1 end
        local d1 = self.tx - self.x
        self.d = f32(self.x); self.c = f32(self.v)
        self.a = f32((self.tv + self.v) - (d1 + d1))
        self.b = f32((d1 * K.CUBIC_3 - self.tv) - (self.v + self.v))
    end
    if self.dur <= K.CUBIC_EPS then self.t = f32(1)
    else self.t = f32(dt / self.dur + self.t) end
    if 1 < self.t then self.t = f32(1); self.x = f32(self.tx); self.v = f32(self.tv); self.state = 0 end
    local t = self.t
    self.x = f32(((t * self.a + self.b) * t + self.c) * t + self.d)
    self.v = f32((self.b + self.b + t * self.a * K.CUBIC_3) * t + self.c)
end
local Cubic3 = {}
Cubic3.__index = Cubic3
function Cubic3.new(dur) for _ in next, NOJIT do end return setmetatable({ l = { Cubic.new(dur), Cubic.new(dur), Cubic.new(dur) } }, Cubic3) end
function Cubic3:x() for _ in next, NOJIT do end return { self.l[1].x, self.l[2].x, self.l[3].x } end
function Cubic3:target(v) for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end self.l[i]:target(v[i]) end end
function Cubic3:setDur(d) for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end self.l[i].dur = f32(d[i]) end end
function Cubic3:snap() for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end self.l[i]:snap() end end
function Cubic3:update(dt) for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end self.l[i]:update(dt) end end

-- ------------------------------------------------------------- value noise (0x478E00 / 0x478EC0)
local function hash(n) for _ in next, NOJIT do end                                     -- shl / imul / add / sub immediates of 0x478E00
    local H = K.HASH
    n = bxor(lshift(n, H.shl), n)
    local m = tobit(imul(imul(n, n), H.mul) + H.add)
    return band(imul(m, n) + H.add2, 0x7fffffff)
end
local function noise1(x) for _ in next, NOJIT do end
    local fi = trunc(x)
    if x < fi then fi = fi - 1 end
    local u = tobit(fi)
    local fr = x - u
    return (1 - hash(u + 1) * K.NOISE_K) * fr + (1 - fr) * (1 - hash(u) * K.NOISE_K)
end
local function fbm(x) for _ in next, NOJIT do end                                      -- OCTAVES, frequency x2, amplitude x OCTAVE_AMP
    local s, f, a = 0, 1, 1
    for _ = 1, K.OCTAVES do for _ in next, NOJIT do end s = noise1(f * x) * a + s; f = f + f; a = a * K.OCTAVE_AMP end
    return s
end

-- ------------------------------------------------------------- conversions physics <-> W
local function toW(v) for _ in next, NOJIT do end return { v[3], -v[1], v[2] } end
local function fromW(w) for _ in next, NOJIT do end return { -w[2], w[3], w[1] } end
local function slice3(t, from) for _ in next, NOJIT do end return { t[from + 1], t[from + 2], t[from + 3] } end   -- the JS's t.slice(from, from + 3)

local ChaseCamera = {}
ChaseCamera.__index = ChaseCamera
function ChaseCamera.new(sim, data, view) for _ in next, NOJIT do end
    local c = setmetatable({}, ChaseCamera)
    c.sim = sim; c.car = sim.car
    c.cam = data.camera; c.X = c.cam.exe; c.C = c.X.consts
    K = c.C
    CH.prepare(data)
    ATAN = data.exe.atan0; ASIN = c.X.asin_tbl; ASIN_LEVELS = c.X.asin_levels
    c.cls = c.cam.cls
    -- default: PlayerSettings +0x24 = game variable 0x13AA, default 2 (0x4BD4E0), read by 0x4972C0
    if view == nil then c.view = c.X.default_view else c.view = view end
    c.player = 1                 -- CameraAI id (0x494E10 creates ids 1, 2) = action +0x58 = eView 1 EVIEW_PLAYER1
    c:reset()
    return c
end
function ChaseCamera:ticks() for _ in next, NOJIT do end return trunc(self.sim.time * self.C.TICKS_PER_S + self.C.TICK_ROUND) end   -- 0x6A2580 -> 0xA99C3C

-- CameraAnchor 0x482990 + the drive action fields used by the mover
function ChaseCamera:anchorInit() for _ in next, NOJIT do end
    self.A = { pos = { 0, 0, 0 }, M = ident(), vel = { 0, 0, 0 }, speed = 0, acc = { 0, 0, 0 }, cls = self.cls,
        top = 0, rpm = 0, nos = 0, nosOn = false, overRev = false, grounded = false, brake = false, handbrake = false, steer = 0,
        gearChanged = false, c0 = 0, c8 = 0, e4 = false, eb = false, e3 = false, wheels = 4 }
    self.prevGear = self.car.engine.gear
end
-- 0x484C10 (the parts that read the vehicle) + 0x479660
function ChaseCamera:anchorUpdate(dt) for _ in next, NOJIT do end
    local A, car = self.A, self.car
    local b = car.body
    local R = b.M
    -- matrix: rows forward / left / up in W, position
    local fwd, left, up = toW(R[3]), toW({ -R[1][1], -R[1][2], -R[1][3] }), toW(R[2])
    -- 0x485502: the anchor translation = rb vf20 (position) + rb vfA0(c, 0) of c = the centre of mass (body +0xE4),
    -- c.x zeroed
    local cm = b.com
    local cw = { 0 * R[1][1] + cm[2] * R[2][1] + cm[3] * R[3][1],
                 0 * R[1][2] + cm[2] * R[2][2] + cm[3] * R[3][2],
                 0 * R[1][3] + cm[2] * R[2][3] + cm[3] * R[3][3] }
    local pos = toW({ b.pos[1] + cw[1], b.pos[2] + cw[2], b.pos[3] + cw[3] })
    local moved = dist(A.pos, pos)                         -- 0x46F610(+0x20, new)
    A.M = fm({ fwd[1], fwd[2], fwd[3], 0, left[1], left[2], left[3], 0, up[1], up[2], up[3], 0, 0, 0, 0, 1 })   -- +0x30, translation zeroed
    A.pos = fv(pos)                                        -- +0x20
    local vel = toW(b.vel)
    local old = A.speed
    A.vel = fv(vel)                                        -- +0x80
    A.speed = f32(sqrt(vel[1] * vel[1] + vel[2] * vel[2] + vel[3] * vel[3]))   -- +0x90
    if dt <= 0 or self.C.TELEPORT_V <= moved * (1 / dt) then A.acc = fv({ 0, 0, 0 })   -- +0x70 (300 m/s: a teleport)
    else A.acc = fv(xpt({ (A.speed - old) * (1 / dt), 0, 0 }, A.M)) end
    -- vehicle interfaces (0x484C10 / 0x4849B0)
    local eng = car.engine
    A.top = f32(eng:topSpeed())                            -- +0x94 = (IID 0x403C80)->vf1C 0x6E3A40
    A.rpm = f32(eng.rpmDisp)                               -- +0x98 = (IID 0x403CB0)->vf4 = EngineRacer +0x164
    A.nosOn = 1 <= eng.nosOn                               -- +0xE0 = vf20 0x6F1050: EngineRacer +0xF8 >= 1
    A.nos = f32(eng.nosAmount)                             -- +0xD4 = vf1C: EngineRacer +0xF0
    A.overRev = car.E.RED_LINE - self.C.REV_MARGIN < A.rpm   -- +0xE6: vf4 > vf8 (RED_LINE) - 500
    A.wheels = #car.wheels                                 -- +0x9C = (IID 0x403CE0)->vf8
    A.grounded = 0 < car.wasGrounded                       -- +0xA0: (IID 0x403CE0)->vf4C > 0 (Racer +0xE0)
    A.brake = 0 < car.inp.brake                            -- +0xE1: input vf8 > 0
    A.handbrake = 0 < car.inp.handbrake                    -- +0xE2: input vf1C > 0
    A.steer = car.inp.steer                                -- +0xC4: input vf10
    A.gearChanged = eng.gear ~= self.prevGear              -- +0xE8: (IID 0x403C80)->vf4 changed
    self.prevGear = eng.gear
    -- +0xC8/+0xCC/+0xD0 = collision timers (0x484840) / 2: no collision events in the port -> 0.
    A.c8 = f32(0)
    -- +0xBC / +0xC0 (0x485751): while grounded, from PVehicle +0x130 slip (turns) and +0x124 speed
    A.bc = f32(0); A.c0 = f32(0)
    if A.grounded then
        local C = self.C
        local deg = abs(car.pvSlip) * C.DEG_PER_TURN
        A.bc = f32(ramp(deg, 0, C.SLIP_BC_HI))
        A.c0 = f32(ramp(car.pvSpeed, C.SPD_C0_LO, C.SPD_C0_HI) * ramp(deg, 0, C.SLIP_C0_HI))
    end
end

function ChaseCamera:reset() for _ in next, NOJIT do end
    local C = self.C
    self:anchorInit()
    self:anchorUpdate(0)
    local now = self:ticks()
    -- 0x496100
    self.b0 = true               -- +0xB0 = (param_6 == 0): use the acceleration average
    self.b1 = false              -- +0xB1 look back
    self.b2 = false; self.b3 = false; self.b4 = false
    self.tGround = now + C.T_GROUND0; self.tProx = now + C.T_PROX0; self.tShift = now + C.T_SHIFT0   -- +0xB8 +0xBC +0xC0
    self.tMove = now; self.tUpd = now                      -- +0xC4 +0xC8
    self.blend = f32(0)          -- +0xCC
    self.pF0 = f32(0); self.pF4 = f32(0); self.pF8 = f32(0); self.pFC = f32(0); self.dive = f32(0)   -- +0xF0 +0xF4 +0xF8 +0xFC +0x100
    self.lagScale = f32(1)       -- +0x80: 1 - max(speedbreaker, look-back blend) * 0.4 = 1 in free roam
    self.fov = Cubic.new(0)      -- +0x94 (1-D)
    self.eye = Cubic3.new(0)     -- +0x98
    self.look = Cubic3.new(0)    -- +0x9C
    self.head = Cubic3.new(0)    -- +0xA0
    self.up = Cubic3.new(0)      -- +0xA4
    local data = {}
    for i = 1, C.AVG_N do for _ in next, NOJIT do end data[i] = { 0, 0, 0 } end
    self.avg = { n = 0, i = 0, data = data, sum = { 0, 0, 0 }, mean = { 0, 0, 0 } }   -- 0x481820(5); i 0-based
    -- acceleration shake source 0xA99BE0 + 32*slot (0x69AD40 init)
    self.shk = { v = { 0, 0, 0 }, on = false, t = 0, dur = 1, freq = 0 }
    local vs = self:viewStruct(self.view)
    local rec = self:speedRec()
    self.base = self:target(vs, rec, true)                 -- 0x491A50(.., param_4 = 1): snaps the heading
    -- after it the ctor zeroes +0xE0..+0xE8 and +0xF0..+0x100 (0x496724..0x49674E)
    self.pF0 = f32(0); self.pF4 = f32(0); self.pF8 = f32(0); self.pFC = f32(0); self.dive = f32(0)
    -- no previous camera (param_5 = 0): every smoother snaps to its target, 0x496790..
    self.up:snap(); self.fov:snap(); self.eye:snap(); self.look:snap()
    self.viewM = ident()
    self.fovU16 = band(trunc(self.fov.x), 0xffff)
end
-- mover vf20 0x47CC80: change view; snap (+0xB2) unless both the old and the new view are chase views
function ChaseCamera:setView(v) for _ in next, NOJIT do end
    if v == self.view then return end
    if not (self:chase(v) and self:chase(self.view)) then self.b2 = true end
    self.view = v                                          -- +0xA8 (copied to +0xAC at the next update)
end

-- 0x486500: the view's camerainfo element 0 (0xAB0A38 == 3 only with two players)
function ChaseCamera:viewStruct(id) for _ in next, NOJIT do end
    local views = self.cam.views
    local v = (id >= 0 and id <= 4) and views[id + 1] or nil
    if not v then error("camera view " .. id .. ": default camerainfo is not exported") end
    local s = self.lagScale <= 0 and 1 or self.lagScale
    return { id = id, angle = deg16(v.ANGLE[1]), lag = v.LAG[1] / s, height = v.HEIGHT[1], latoff = v.LATOFFSET[1],
        fov = band(deg16(s * v.FOV[1]), 0xffff), tilting = v.TILTING[1] }
end
function ChaseCamera:speedRec() for _ in next, NOJIT do end                            -- 0x481770 at clamp(speed * 0.0140845, 0, 1)
    local x = clamp(self.A.speed * self.C.SPD_K, 0, 1)
    local t = self.X.speed_tables[5 * self.A.cls + self.view + 1]
    return tblEval(t, t.recs, x)
end
function ChaseCamera:chase(id) for _ in next, NOJIT do end return id == 2 or id == 3 or id == 4 end

-- 0x491A50: base matrix, smoother targets
function ChaseCamera:target(vs, rec, snapHead) for _ in next, NOJIT do end
    local A, C, X, now = self.A, self.C, self.X, self:ticks()
    local ch = self:chase(vs.id)
    if A.grounded then
        if 0 <= A.M[11] then
            local sec = (now - self.tGround) * C.TICK
            if C.AIR_T < sec then
                local f = clamp(sec * C.AIR_K, 0, C.AIR_MAX)
                if self.pF4 < f then self.pF4 = f32(f); self.pFC = f32(1) end
            end
        end
        self.tGround = now
    end
    -- 0x486880 (traffic in front): no traffic -> tProx unchanged
    -- 0x47CE80: heading
    if not ch then
        self.head:target({ A.M[1], A.M[2], A.M[3] })
        self.head:snap()
    else
        local f = { A.M[1], A.M[2], A.M[3] }
        local v = { A.vel[1], A.vel[2], A.vel[3] }
        local d = dot(v, f)
        if d < 0 then v = madd(v, f, d * C.HEAD_REFLECT) end
        local hw = X.head_w[A.e4 and 2 or 1]
        local w = pairEval(hw, C.HEAD_N, A.speed)
        v = norm(v); v = { v[1] * w, v[2] * w, v[3] * w }
        v = madd(v, f, 1 - w)
        local zf = clamp(1 - (now - self.tGround) * C.TICK * C.HEAD_ZK, 0, 1)
        v[3] = (1 - f[3] * f[3]) * (zf * v[3])
        self.head:target(v)
        if snapHead then self.head:snap() end
    end
    -- 0x47D0A0: base frame
    local base
    if ch then
        local h = norm(self.head:x())
        local z = { 0, 0, 1 }
        local y = cross(z, h)
        local zz = cross(h, y)
        base = { h[1], h[2], h[3], 0, y[1], y[2], y[3], 0, zz[1], zz[2], zz[3], 0, A.pos[1], A.pos[2], A.pos[3], 1 }
    else
        base = {}
        for i = 1, 16 do for _ in next, NOJIT do end base[i] = A.M[i] end
        base[13] = A.pos[1]; base[14] = A.pos[2]; base[15] = A.pos[3]
        if A.M[11] < 0 then for i = 5, 12 do for _ in next, NOJIT do end base[i] = base[i] * -1 end end
    end
    local inv = invRigid(base)
    local acc = { 0, 0, 0 }
    if self.b0 then acc = xvec(self.avg.mean, inv) end
    local eye = { vs.lag, vs.latoff, vs.height }
    if A.top > 0 then                                      -- 0x4919D0
        local s = tblEval({ n = X.lag_hdr.n, min = X.lag_hdr.min, scale = C.LAG_K / A.top }, X.lag_tbl, A.speed)
        eye[1] = s[1] * eye[1]; eye[3] = s[2] * eye[3]
    end
    local tanA = sin16(vs.angle) / cos16(vs.angle)
    local look
    if ch then look = { 0, 0, tanA * eye[1] + eye[3] } else look = { eye[1] + 1, 0, eye[3] - tanA } end
    -- drift event (+0xE4) and overpass (+0xEB) branches 0x47D220 / 0x486AD0: not reachable in free roam
    if ch and self:idleGate() and C.IDLE_T < (now - self.tMove) * C.TICK then
        eye = { X.idle_eye[1], X.idle_eye[2], X.idle_eye[3] }; look = { X.idle_look[1], X.idle_look[2], X.idle_look[3] }
        if self.b3 then eye[2] = -eye[2]; look[2] = -look[2] end
    end
    local eo = { acc[1] * rec[17], acc[2] * rec[18], acc[3] * rec[19] }   -- rec +0x40
    if ch and not self.b1 and A.brake and 0 < A.speed - C.DIVE_V and A.top * C.DIVE_TOP + acc[1] < 0 and
       A.c8 < C.DIVE_C8 and A.c0 < C.DIVE_C0 then
        eo[1] = eo[1] * C.DIVE_X
        self.dive = f32(C.DIVE_TIME)
        look[3] = look[3] - look[3] * C.DIVE_Z
    end
    eo = clamp3(eo, slice3(rec, 20), slice3(rec, 24))      -- +0x50 / +0x60
    self.eye:target({ eo[1] + eye[1], eo[2] + eye[2], eo[3] + eye[3] })
    local lo = { acc[1] * rec[29], acc[2] * rec[30], acc[3] * rec[31] }   -- +0x70
    lo = clamp3(lo, slice3(rec, 32), slice3(rec, 36))      -- +0x80 / +0x90
    self.look:target({ lo[1] + look[1], lo[2] + look[2], lo[3] + look[3] })
    local up = { 0, 0, 1 }
    if vs.tilting and vs.tilting ~= 0 then
        local m = self.avg.mean                            -- world-frame mean (not rotated)
        up = clamp3({ rec[5] * m[1], rec[6] * m[2], rec[7] * m[3] + 1 }, slice3(rec, 8), slice3(rec, 12))   -- +0x10, +0x20, +0x30
    end
    -- speed > 5: + 0x48CE70 (camera repulsors near other objects): none
    up = norm(up)
    self.up:target(up)
    local fov = vs.fov
    if ch and A.nosOn and 0 < A.speed then fov = fov + X.nos_fov end
    fov = band(fov, 0xffff)
    self.fov:target(fov)
    if self.b2 or not ch then self.up:snap(); self.fov:snap(); self.eye:snap(); self.look:snap() end
    return base
end
-- gates in 0x4921B0 / 0x491A50: replay/NIS flag, game variable 0xBC7, race manager: none set in free roam
function ChaseCamera:idleGate() for _ in next, NOJIT do end return not self.b1 end

-- One camera frame in the game's order: CameraAI (0x494E10 -> 0x4910C0) runs the drive action (0x484C10: anchor
-- 0x479660, then the acceleration shake trigger), then 0x494BC0 runs the movers (0x490A00 -> mover vf8 0x4921B0)
-- and advances the shake clock (0x69ACA0).
function ChaseCamera:frame(dt) for _ in next, NOJIT do end
    self:anchorUpdate(dt)
    self:shakeTrigger()
    local V = self:update(dt)
    self:shakeClock(dt)
    return V
end
-- end of 0x484C10 for action +0x58 = 1 or 2: 0x69B030(id - 1, anchor accel * f), f = 0.5 for view 1 (hood)
function ChaseCamera:shakeTrigger() for _ in next, NOJIT do end
    local C, A = self.C, self.A
    if self.player ~= 1 and self.player ~= 2 then return end
    local f = (self.view == 1 and not self.b1) and C.SHK_HOOD[2] or C.SHK_HOOD[1]
    local v = { C.SHK_GX * (f * A.acc[1]), C.SHK_GY * (A.acc[2] * f), C.SHK_GZ * (A.acc[3] * f) }
    local m = sqrt(v[3] * v[3] + v[1] * v[1] + v[2] * v[2])
    if not (C.SHK_MIN <= m) then return end
    if C.SHK_MAX < m then m = C.SHK_MAX end
    local k = (m - C.SHK_MIN) * C.SHK_K
    local amp = k * C.SHK_AMP_K + C.SHK_AMP_0
    local cur = self.shk.on and self:shkCurve(self.shk.t) or 0
    if not (cur < amp) then return end
    -- 0x46F7E0: v scaled to length amp ((amp, 0, 0) when |v| / amp is 0)
    local l = sqrt(v[3] * v[3] + v[2] * v[2] + v[1] * v[1]) / amp
    local d
    if l ~= 0 then d = { v[1] / l, v[2] / l, v[3] / l } else d = { amp, 0, 0 } end
    -- 0x69ABA0(d, k*0.4 + 0.3, 11.74): +0 = -d, curve on, t = 0
    self.shk = { v = { d[1] * -1, d[2] * -1, d[3] * -1 }, on = true, t = 0, dur = k * C.SHK_DUR_K + C.SHK_DUR_0, freq = C.SHK_FREQ }
end
function ChaseCamera:shkCurve(t) for _ in next, NOJIT do end                           -- 0x69A7C0 over the points of 0xA62FE0
    local p = self.X.shk_curve
    local n = #p
    if t < p[1][1] or p[n][1] <= t then return 0 end
    local i = 0                                            -- 0x69A650: last point with x <= t (0-based)
    while i < n and not (t < p[i + 1][1]) do for _ in next, NOJIT do end i = i + 1 end
    if 0 < i then i = i - 1 end
    local a, b = p[i + 1], p[i + 2]
    if 0 <= i and i <= n - 2 then return (t - a[1]) * ((b[2] - a[2]) / (b[1] - a[1])) + a[2] end
    return (t - a[1]) * 0 + a[2]
end
function ChaseCamera:shakeClock(dt) for _ in next, NOJIT do end                        -- 0x69ACA0
    local s = self.shk
    if not s.on then return end
    s.t = f32(dt / s.dur + s.t)
    local p = self.X.shk_curve
    if s.t < p[1][1] or p[#p][1] <= s.t then s.on = false end
end
-- 0x69ADF0: with the Sim time scale >= 1 and camera id 1..3: o = shake * view (w = 0),
-- view = view * T(o) * Rx(ftol(-1200(o.y + o.z))) * Ry(ftol(2000 o.x)) * Rz(0)
function ChaseCamera:shakeApply(V) for _ in next, NOJIT do end
    local C, s = self.C, self.shk
    if not (C.SHK_TS_MIN <= C.SIM_TIMESCALE) then return V end
    if self.player < 1 or self.player > 3 then return V end
    -- 0x69AC40: zero while idle or on odd half-periods of ftol(freq * t)
    local a = 0
    if band(trunc(s.freq * s.t), 1) == 0 and s.on then a = self:shkCurve(s.t) end
    local sv = { a * s.v[1], s.v[2] * a, s.v[3] * a }
    local o = xvec(sv, V)
    local Mm = translate(o)
    Mm = mmul(Mm, rotX(trunc((o[2] + o[3]) * C.SHK_RX)))
    Mm = mmul(Mm, rotY(trunc(C.SHK_RY * o[1])))
    Mm = mmul(Mm, rotZ(trunc((o[2] + o[3]) * C.SHK_RZ)))
    return mmul(V, Mm)
end

function ChaseCamera:update(dt) for _ in next, NOJIT do end
    local C, X = self.C, self.X
    local A, now = self.A, self:ticks()
    self.b6 = false
    if 0 < self.blend then self.blend = f32(self.blend - dt) end
    self.tUpd = now
    local vs = self:viewStruct(self.view)
    local rec = self:speedRec()
    if A.e4 then for i = 17, 19 do for _ in next, NOJIT do end rec[i] = 0 end end
    local acc = { 0, 0, 0 }
    if self.blend <= 0 then                                -- 0x491910
        local KC = X.accel_K[A.cls + 1]
        local hdr = { n = C.ACC_N, min = -KC, scale = C.ACC_K / (KC - -KC) }
        local cv = X.accel_curves[A.cls + 1]
        acc = { tblEval(hdr, cv, A.acc[1]) * KC, tblEval(hdr, cv, A.acc[2]) * KC, tblEval(hdr, cv, A.acc[3]) * KC }
    end
    -- 0x48BFD0: 5-sample running mean
    local g = self.avg
    if g.n < C.AVG_N then g.n = g.n + 1 end
    local old = g.data[g.i + 1]
    g.sum = fv({ g.sum[1] - old[1] + acc[1], g.sum[2] - old[2] + acc[2], g.sum[3] - old[3] + acc[3] })
    g.data[g.i + 1] = fv(acc)
    local k = 1 / g.n
    g.mean = fv({ k * g.sum[1], k * g.sum[2], k * g.sum[3] })
    g.i = g.i + 1
    if C.AVG_N <= g.i then g.i = 0 end
    local KA = X.accel_K[A.cls + 1]
    local thr = KA * C.ACC_THR_K
    local m = abs(acc[2]) < abs(acc[1]) and abs(acc[1]) or abs(acc[2])
    if thr <= m and 0 < A.c8 and self.pF0 < A.c8 then self.pF0 = f32(A.c8); self.pF8 = f32(1) end
    if thr <= -acc[3] then
        local f = clamp((-acc[3] - thr) / (KA - thr), 0, 1)
        if self.pF4 < f then self.pF4 = f32(f); self.pFC = f32(1) end
    end
    self.up:setDur({ rec[4], rec[4], rec[4] })
    self.fov.dur = f32(rec[3])
    self.look:setDur({ rec[2], rec[2], rec[2] })
    self.head:setDur({ rec[41] + A.c0 + A.c8, rec[42] + A.c0 + A.c8, rec[43] + A.c0 + A.c8 })
    self.eye:setDur({ rec[1], rec[1], rec[1] })
    local ch = self:chase(vs.id)
    if ch and self:idleGate() and C.IDLE_T < (now - self.tMove) * C.TICK then
        self.eye:setDur({ C.IDLE_DUR, C.IDLE_DUR, C.IDLE_DUR })
        self.look:setDur({ C.IDLE_DUR, C.IDLE_DUR, C.IDLE_DUR })
        self.b4 = true                                     -- (+ the idle sound 0x561590(0xC))
    end
    if 0 < self.dive then
        self.dive = f32(self.dive - dt)
        if self.dive < C.DIVE_T then
            local f = 1 - self.dive
            self.eye:setDur({ rec[1] * f, rec[1] * f, rec[1] * f })
            self.look:setDur({ f * rec[2], f * rec[2], f * rec[2] })
        end
    end
    self.up:update(dt); self.fov:update(dt); self.eye:update(dt); self.look:update(dt); self.head:update(dt)
    local base = self:target(vs, rec, self.b2)
    self.b2 = false
    -- 0x492800: moving -> reset the idle timer; standing (chase): 0x47AF00 line of sight (empty world: clear)
    if C.IDLE_V < A.speed then self.tMove = now; self.b4 = false end
    local s = self.b1 and -1 or 1
    local up = { self.up.l[1].x, self.up.l[2].x, 1 }
    if not ch then up = { A.M[9], A.M[10], A.M[11] } end
    local eye = { s * self.eye.l[1].x, s * self.eye.l[2].x, self.eye.l[3].x }
    local look = { s * self.look.l[1].x, s * self.look.l[2].x, self.look.l[3].x }
    if ch then
        if 0 < self.pF0 and 0 < self.pF8 then
            local v = tblEval(X.pulse_hdr, X.pulse_tbl, self.pF8)
            local f = v * self.pF0 * C.PULSE_K
            eye[1] = (1 - f) * eye[1]; look[1] = (f + 1) * look[1]
        end
        if 0 < self.pF8 then self.pF8 = f32(self.pF8 - dt) end
        if self.pF8 <= 0 then self.pF0 = f32(0) end
        if 0 < self.pF4 and 0 < self.pFC then
            local v = tblEval(X.land_hdr, X.land_tbl, self.pFC)
            eye[3] = (1 - v * self.pF4 * C.LAND_K) * eye[3]
        end
        if 0 < self.pFC then self.pFC = f32(self.pFC - dt) end
        if self.pFC <= 0 then self.pF4 = f32(0) end
        local ts = (now - self.tShift) * C.TICK
        if ts < C.SHIFT_T then
            local v = tblEval(X.shift_hdr, X.shift_tbl, ts)
            local w = clamp(A.speed * C.SHIFT_W, 0, 1)
            eye[1] = abs(eye[1]) * C.SHIFT_G * (1 - w) * v + eye[1]
        elseif self.dive < C.DIVE_T and C.SHIFT_V < A.speed and A.gearChanged then
            self.tShift = now
        end
    end
    if ch then                                             -- traffic proximity (tProx never refreshed here)
        local f = clamp(C.PROX_A - (now - self.tProx) * C.TICK * C.PROX_B, 0, C.PROX_A)
        if 1 < f then f = C.PROX_C - f end
        eye[3] = eye[3] - C.PROX_D * f
    end
    eye = xpt(eye, base); look = xpt(look, base)
    -- FOV: ftol, half angle, tan, back through the atan table (0x46DFD0), doubled
    local f16 = band(trunc(self.fov.x), 0xffff)
    local half = arshift(f16, 1)
    local tn = sin16(half) / cos16(half)
    self.fovU16 = band(lshift(atan16(1, tn), 1), 0xffff)   -- 0x46DFD0(1.0, tan) << 1
    local V = lookAt(eye, look, up)
    V = self:shakeApply(V)                                 -- 0x69ADF0(camera id, view)
    -- 0x482EB0: cop-car proximity shake: no cops
    V = self:noise(V, vs, A)
    if ch then
        V = self:groundClamp(V)
        -- 0x48D110: push out of nearby objects (0x48CC80 list empty): no change
    end
    self.viewM = fm(V)                                     -- camera +0x0.. (0x4822F0 stores floats)
    self.eyeW = eye; self.lookW = look; self.upW = up
    return V
end

-- 0x490660 -> 0x478F90
function ChaseCamera:noise(V, vs, A) for _ in next, NOJIT do end
    local C, X = self.C, self.X
    local T = tblEval(X.noise_hdr, X.noise_tbl, A.speed)
    local CN = self.car.SURF.CAMERA_NOISE                  -- simsurface CAMERA_NOISE[0/1]; absent: zero block 0x678410
    local cn0, cn1 = CN and CN[1] or 0, CN and CN[2] or 0
    local p3, p4 = X.noise_p3[vs.id + 1], X.noise_p4[vs.id + 1]
    local l70, l6c = T[1] * p3, T[3]
    if A.e3 then l70 = l70 * C.NOISE_E3 end
    if C.NOISE_SPD < A.speed then
        local d = clamp(A.M[1] * A.acc[1] + A.M[2] * A.acc[2] + A.M[3] * A.acc[3], 0, C.NOISE_ACC_MAX)
        l70 = C.NOISE_ACC_A * d * C.NOISE_ACC_K + l70
        l6c = (C.NOISE_ACC_F - T[3]) * d * C.NOISE_ACC_K + T[3]
    end
    if A.overRev then l70 = l70 + C.NOISE_REV_A; l6c = l6c * C.NOISE_REV_F end
    if A.nosOn and C.NOISE_SPD < A.speed then l70 = C.NOISE_NOS[1]; l6c = C.NOISE_NOS[2] end
    if (A.brake or A.handbrake) and C.NOISE_SPD < A.speed then l70 = C.NOISE_BRAKE[1]; l6c = C.NOISE_BRAKE[2] end
    local l68 = T[2] * cn0 * p4
    local f1 = T[4] * cn1
    if not self:chase(vs.id) then l70 = l70 * C.NOISE_NC; l68 = l68 * C.NOISE_NC end
    local k = X.noise_coef
    local t = self:ticks() * C.TICK
    local s = {}
    for i = 1, 4 do for _ in next, NOJIT do end
        local fr1, am1 = k[i] * l6c, k[4 + i] * l70
        local fr2, am2 = k[8 + i] * f1, k[12 + i] * l68
        s[i] = fbm(fr2 * t) * am2 + fbm(fr1 * t) * am1     -- * param_3 = 1
    end
    self.noiseMag = f32(sqrt(s[1] * s[1] + s[2] * s[2] + s[3] * s[3] + s[4] * s[4]))
    local fovU16 = self.fovU16
    local function fovA(a) for _ in next, NOJIT do end                                 -- 0x478F30
        local r = sin16(arshift(fovU16, 1)) * sin16(a) / sin16(arshift(X.ref_fov, 1))
        return asin16(r)
    end
    local N = translate({ s[1], s[2], 0 })
    N = mmul(N, rotX(fovA(deg16(s[3]))))
    N = mmul(N, rotY(fovA(deg16(s[4]))))
    return mmul(V, N)
end

-- 0x483440(view, point) (ECX = the camera): the camera kept GROUND_UP above the ground (the flat plane, or the
-- chip's ground height under the camera: ground), then 0x47AF60 re-aims so `point` keeps its screen position
local function groundClampTo(V, P, groundUp, ground) for _ in next, NOJIT do end
    local iv = invRigid(V)
    local camPos = { iv[13], iv[14], iv[15] }
    local g = ground and ground(camPos) or 0               -- 0x7EEE00 under the camera: the plane
    if camPos[3] < groundUp + g then camPos[3] = groundUp + g end
    local c = xpt(P, V)
    if not (0 < c[3]) then return V end
    local sx, sy = c[1] * (1 / c[3]), (1 / c[3]) * c[2]
    -- 0x47AF60
    local nUp = { -V[2], -V[6], -V[10] }
    local M2 = lookAt(camPos, P, nUp)
    local i2 = invRigid(M2)
    local q = xpt(P, M2)
    q[1] = q[1] - q[3] * sx; q[2] = q[2] - q[3] * sy
    local tgt = xpt(q, i2)
    return lookAt(camPos, tgt, nUp)
end
-- 0x483440 for this camera: the anchor point; self.groundW (W position -> ground height) is the chip's world hook
function ChaseCamera:groundClamp(V) for _ in next, NOJIT do end return groundClampTo(V, self.A.pos, self.C.GROUND_UP, self.groundW) end

-- pose in physics-frame numbers: position, forward, up; and the fov / clip planes
function ChaseCamera:pose() for _ in next, NOJIT do end
    local V = self.viewM
    local iv = invRigid(V)
    local pos = { iv[13], iv[14], iv[15] }
    local fwd = { V[3], V[7], V[11] }                      -- view z axis in W
    local down = { V[2], V[6], V[10] }                     -- view y axis in W
    return { pos = fromW(pos), fwd = fromW(fwd), up = fromW({ -down[1], -down[2], -down[3] }),
        posW = pos, fwdW = fwd, upW = { -down[1], -down[2], -down[3] },
        fovH = self.fovU16 * 360 / 65536, near = self.C.NEAR, far = self.C.FAR }   -- camera +0xD4 / +0xD8 (0x482CB0)
end
-- 0x71B780: x scale 1/tan(fov/2), y scale 1/tan(fov * (H/W) * 1.15 / 2) for player views
function ChaseCamera:projection(aspectWH) for _ in next, NOJIT do end
    local fov = self.fovU16
    local hs = trunc(fov * 0.5)
    local vs = trunc(fov * (1 / aspectWH) * self.C.PROJ_PLAYER * 0.5)
    return { xs = 1 / (sin16(hs) / cos16(hs)), ys = 1 / (sin16(vs) / cos16(vs)) }
end

local M = {}
M.ChaseCamera, M.Cubic, M.fbm, M.deg16, M.toW, M.fromW = ChaseCamera, Cubic, fbm, deg16, toW, fromW
M.sin16, M.cos16, M.asin16, M.atan16, M.imul = sin16, cos16, asin16, atan16, imul
-- shared with the FE camera and the render state: the game's matrix helpers in W (1-based 16-arrays)
M.M = { ident = ident, mmul = mmul, xpt = xpt, xvec = xvec, translate = translate, invRigid = invRigid, lookAt = lookAt,
    norm = norm, rotX = rotX, rotY = rotY, rotZ = rotZ, deg16 = deg16, fm = fm, groundClampTo = groundClampTo,
    sin16 = sin16, cos16 = cos16, consts = function() for _ in next, NOJIT do end return K end }
-- load the exe trig tables without a car (FEng uses the same 0x46DC30 / 0x46DE10 / 0x46DFD0)
function M.setTables(t) for _ in next, NOJIT do end
    K = t.consts; ASIN = t.asin_tbl; ASIN_LEVELS = t.asin_levels
    if t.atan0 then ATAN = t.atan0
    else ATAN = {}; for i, v in ipairs(t.atan) do for _ in next, NOJIT do end ATAN[i - 1] = v end end
end
return M
