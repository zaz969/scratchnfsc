--@name NFSC chassis
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_chassis.js (SuspensionRacer + RBVehicle body + EngineRacer, traced from
-- NFSC.exe). The JS is the reference: keep the two in step line for line. tools/parity.py runs both on the same
-- scripted drive and compares every step. SPEC.md holds the write-up; every rule cites its NFSC.exe address.
-- "PLACEHOLDER" = not the game's rule yet, "DEVIATION" = a deliberate port choice (the same marks as the JS).
--
-- Frames: the sim is Y-up (gravity on V.F.y, 0x6F64A0). Matrix rows: row 1 = right (x), row 2 = up (y),
-- row 3 = forward (z); a body-frame row vector v maps to world as v.x*row1 + v.y*row2 + v.z*row3 (0x401B50).
-- Units: metres, kilograms, seconds, newtons. Vectors are 1-based {x, y, z}: the JS's [0] is [1] here.
--
-- Numbers: every float member the game stores (fstp DWORD) is rounded to binary32 on write (f32, as the JS's
-- Math.fround). Arithmetic between stores runs in Lua doubles, as the JS's does (PORT_EXCEPTIONS 10).
-- Data: the car JSON (tools/export_car.py) decoded as Lua tables: its arrays are 1-based here.

local abs, sqrt, sin, cos, floor, frexp, ldexp, huge = math.abs, math.sqrt, math.sin, math.cos, math.floor, math.frexp, math.ldexp, math.huge
local max = math.max

local M = {}

-- ------------------------------------------------------------------ binary32 rounding (JS Math.fround)
-- Round to the nearest binary32, ties to even; subnormals at 2^-149; past FLT_MAX's rounding range -> inf.
local F32_LIMIT = 3.4028235677973366e38      -- (2 - 2^-24) * 2^127: from here on a double rounds to inf
local function f32slow(x) for _ in next, NOJIT do end
    if x == 0 or x ~= x or x == huge or x == -huge then return x end
    local m, e = frexp(x)                     -- x = m * 2^e, 0.5 <= |m| < 1
    local q
    if e >= -125 then q = ldexp(m, 24) else q = ldexp(x, 149) end   -- the value in units of its last place
    local r = floor(q)
    local d = q - r
    if d > 0.5 or (d == 0.5 and r % 2 == 1) then r = r + 1 end
    local v
    if e >= -125 then v = ldexp(r, e - 24) else v = ldexp(r, -149) end
    if v >= F32_LIMIT then return huge elseif v <= -F32_LIMIT then return -huge end
    return v
end
-- the normal range by Veltkamp's split at 24 bits (x * (2^29 + 1)): the same rounding (nfsc_util.lua U.f32,
-- tools/test_f32.py), one multiply and two subtracts in place of frexp / ldexp
local F32_MIN_NORMAL, F32_MAX, SPLIT = 1.1754943508222875e-38, 3.4028234663852886e38, 536870913
local function f32(x) for _ in next, NOJIT do end
    local a = x < 0 and -x or x
    if a >= F32_MIN_NORMAL and a < F32_MAX then local c = x * SPLIT; return c - (c - x) end
    return f32slow(x)
end
local function trunc(x) for _ in next, NOJIT do end if x >= 0 then return floor(x) end return -floor(-x) end
local function fv(v) for _ in next, NOJIT do end return { f32(v[1]), f32(v[2]), f32(v[3]) } end
local function fq(q) for _ in next, NOJIT do end return { f32(q[1]), f32(q[2]), f32(q[3]), f32(q[4]) } end
local function fm(R) for _ in next, NOJIT do end return { fv(R[1]), fv(R[2]), fv(R[3]) } end
M.f32, M.trunc = f32, trunc

-- ------------------------------------------------------------------ math helpers (SPEC 10)
local function ramp(x, a, b) for _ in next, NOJIT do end                              -- 0x401FB0
    local d = b - a
    if d <= 1e-6 then return 0 end
    local t = (x - a) / d
    if t >= 1 then return 1 end
    if t > 0 then return t end
    return 0
end
local function clamp(x, lo, hi) for _ in next, NOJIT do end                           -- 0x402290
    if x < lo then return lo elseif x > hi then return hi end
    return x
end
local function dot(a, b) for _ in next, NOJIT do end return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b) for _ in next, NOJIT do end return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function scale(a, k) for _ in next, NOJIT do end return { a[1] * k, a[2] * k, a[3] * k } end
local function add(a, b) for _ in next, NOJIT do end return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function sub(a, b) for _ in next, NOJIT do end return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function normalize(v) for _ in next, NOJIT do end                               -- 0x411D40
    local l2 = dot(v, v)
    local k = 0
    if l2 > 1e-6 then local l = sqrt(l2); k = l ~= 0 and 1 / l or 0 end
    return scale(v, k)
end
-- row vector times the 3x3 rows of R (0x401B50); R = {row1, row2, row3}
local function xform(v, R) for _ in next, NOJIT do end
    return { v[1] * R[1][1] + v[2] * R[2][1] + v[3] * R[3][1],
             v[1] * R[1][2] + v[2] * R[2][2] + v[3] * R[3][2],
             v[1] * R[1][3] + v[2] * R[2][3] + v[3] * R[3][3] }
end
-- world -> body (rb vfA4): components along the rows
local function untransform(v, R) for _ in next, NOJIT do end return { dot(v, R[1]), dot(v, R[2]), dot(v, R[3]) } end
local function copy3(v) for _ in next, NOJIT do end return { v[1], v[2], v[3] } end

local ATAN                                                -- u16 table 0xA4DA60, 0-based here (M.prepare)
-- 0x46DFD0(x, y): binary atan2(y, x) as a u16 angle
local function batan2(x, y) for _ in next, NOJIT do end
    local q = 0
    if x < 0 then q = 1; x = -x end
    if y < 0 then q = (q == 0) and 3 or 2; y = -y end      -- q ^= 3 (q is 0 or 1 here)
    local a
    if x > y then
        local i = trunc(y / x * 65536)
        local j = floor(i / 256)                            -- i >= 0
        a = ATAN[j] + floor((ATAN[j + 1] - ATAN[j]) * (i % 256) / 256)
    elseif y > x then
        local i = trunc(x / y * 65536)
        local j = floor(i / 256)
        a = 0x4000 - floor((ATAN[j + 1] - ATAN[j]) * (i % 256) / 256) - ATAN[j]
    else
        a = (y == 0) and 0 or 0x2000
    end
    if q == 3 then a = -a elseif q == 1 then a = 0x8000 - a elseif q == 2 then a = a + 0x8000 end
    return a % 0x10000
end
-- 0x6063E0(p1, p2): atan2(p1, p2) in turns, tiny inputs zeroed, int16 result * (1/65536)
local function angTurns(p1, p2) for _ in next, NOJIT do end
    local y = abs(p1) > 1e-6 and p1 or 0
    local x = abs(p2) > 1e-6 and p2 or 0
    local a = batan2(x, y)
    if a >= 0x8000 then a = a - 0x10000 end
    return a * (1 / 65536)
end
-- 0x6A1900: curve {n, min, max, invStep, data} (data 1-based)
local function curveEval(c, x) for _ in next, NOJIT do end
    local t = (x - c.min) * c.invStep
    local i = trunc(t)
    if i < 0 or t < 0 then return c.data[1] end
    if i >= c.n - 1 then return c.data[c.n] end
    local f = t - i
    return (1 - f) * c.data[i + 1] + f * c.data[i + 2]
end
M.ramp, M.angTurns, M.batan2, M.curveEval, M.clamp = ramp, angTurns, batan2, curveEval, clamp

-- ------------------------------------------------------------------ rigid body (SPEC 9)
-- Quaternion (x, y, z, w) -> matrix rows (0x605720)
local function quatToRows(q) for _ in next, NOJIT do end
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local xx, yy, zz, xy, xz, xw = 2 * x * x, 2 * y * y, 2 * z * z, 2 * y * x, 2 * z * x, 2 * w * x
    local yz, yw, zw = 2 * z * y, 2 * w * y, 2 * w * z
    return { { 1 - (zz + yy), xy + zw, xz - yw },
             { xy - zw, 1 - (zz + xx), yz + xw },
             { yw + xz, yz - xw, 1 - (yy + xx) } }
end
-- 0x4D9C50 quaternion product (a = q, b = (w*dt, 0))
local function quatMul(a, b) for _ in next, NOJIT do end
    return { b[2] * a[3] - b[3] * a[2] + a[1] * b[4] + a[4] * b[1],
             a[1] * b[3] - b[1] * a[3] + a[4] * b[2] + b[4] * a[2],
             b[1] * a[2] - a[1] * b[2] + a[4] * b[3] + b[4] * a[3],
             a[4] * b[4] - a[1] * b[1] - b[2] * a[2] - b[3] * a[3] }
end
local function transpose(R) for _ in next, NOJIT do end return { { R[1][1], R[2][1], R[3][1] }, { R[1][2], R[2][2], R[3][2] }, { R[1][3], R[2][3], R[3][3] } } end
local function mul3(A, B) for _ in next, NOJIT do end
    local out = {}
    for i = 1, 3 do for _ in next, NOJIT do end
        local r = A[i]
        out[i] = { r[1] * B[1][1] + r[2] * B[2][1] + r[3] * B[3][1],
                   r[1] * B[1][2] + r[2] * B[2][2] + r[3] * B[3][2],
                   r[1] * B[1][3] + r[2] * B[2][3] + r[3] * B[3][3] }
    end
    return out
end
M.quatToRows = quatToRows

local Body = {}
Body.__index = Body
function Body.new(mass, inertiaDiag, gravity, com) for _ in next, NOJIT do end
    local b = setmetatable({}, Body)
    b.q = fq({ 0, 0, 0, 1 })
    b.M = fm(quatToRows(b.q))
    b.pos = fv({ 0, 0, 0 })
    b.vel = fv({ 0, 0, 0 })
    b.w = fv({ 0, 0, 0 })
    b.mass = f32(mass)
    b.invMass = f32(1 / mass)                             -- 0x706F88: 1 / V.mass
    b.I = fv(inertiaDiag)
    b.F = fv({ 0, 0, 0 })
    b.T = fv({ 0, 0, 0 })
    b.com = fv(com)                                       -- rigidbodyspecs +0x90 (body frame)
    b.gravity = gravity                                   -- rigidbodyspecs GRAVITY (+0xE4)
    -- V+0x5D at rest / disabled: never set for a driven car (the JS's note at Body)
    b.asleep = false
    b.Iinv = fm(b:worldInvInertia())
    return b
end
function Body:worldInvInertia() for _ in next, NOJIT do end                           -- 0x4DA150: Mt * diag(1/I) * M
    local d = {}
    for i = 1, 3 do for _ in next, NOJIT do end local v = self.I[i]; d[i] = v <= 1e-6 and v or 1 / v end
    local D = { { d[1], 0, 0 }, { 0, d[2], 0 }, { 0, 0, d[3] } }
    return mul3(transpose(self.M), mul3(D, self.M))
end
-- rigid-body interface (vtable 0x9E6570)
function Body:addForceAndTorque(F, T) for _ in next, NOJIT do end self.F = fv(add(self.F, F)); self.T = fv(add(self.T, T)) end   -- +0x84 0x6E8870
function Body:addForce(F) for _ in next, NOJIT do end self.F = fv(add(self.F, F)) end                                          -- +0x8C 0x6E8910
function Body:addTorque(T) for _ in next, NOJIT do end self.T = fv(add(self.T, T)) end                                         -- +0x94 0x6E88D0
function Body:addForceAtPoint(F, p) for _ in next, NOJIT do end                                                               -- +0x88 0x6E8A40
    local c = add(self.pos, xform(self.com, self.M))
    self.F = fv(add(self.F, F))
    self.T = fv(add(self.T, cross(sub(p, c), F)))
end
function Body:modifyY(d) for _ in next, NOJIT do end self.pos[2] = f32(self.pos[2] + d) end                                    -- +0x7C 0x6C7150
function Body:setAngularVelocity(w) for _ in next, NOJIT do end self.w = fv(w) end                                            -- +0x64 0x6E8250
function Body:setLinearVelocity(v) for _ in next, NOJIT do end self.vel = fv(v) end                                           -- +0x60 0x6E8230
-- collision iface (Racer +0x50, vtable 0x9E6678) vf14 0x6EB5B0: scale v, w, F, T by (1 - k)
function Body:damp(k) for _ in next, NOJIT do end
    local f = 1 - k
    self.vel = fv(scale(self.vel, f)); self.w = fv(scale(self.w, f))
    self.F = fv(scale(self.F, f)); self.T = fv(scale(self.T, f))
end
-- 0x6F64A0 -> 0x6E8B40
function Body:integrate(dt) for _ in next, NOJIT do end
    if not self.asleep then
        local c0 = xform(self.com, self.M)
        local k = dt * self.invMass
        self.vel = fv(add(self.vel, scale(self.F, k)))
        local T = scale(self.T, dt)
        self.pos = fv(add(self.pos, scale(self.vel, dt)))
        T = xform(T, self.Iinv)
        self.w = fv(add(self.w, T))
        local v = self.vel
        self.vel = { clamp(v[1], -300, 300), clamp(v[2], -300, 300), clamp(v[3], -300, 300) }   -- 0x9E5770 / 0x9E4EAC
        local w = self.w
        self.w = fv({ clamp(w[1], -30, 30), clamp(w[2], -30, 30), clamp(w[3], -30, 30) })    -- 0x9C5BD4 / 0x9E51F0
        if dot(self.w, self.w) ~= 0 then
            w = self.w
            local dq = quatMul(self.q, { w[1] * dt, w[2] * dt, w[3] * dt, 0 })
            local q0 = self.q
            local q = { dq[1] * 0.5 + q0[1], dq[2] * 0.5 + q0[2], dq[3] * 0.5 + q0[3], dq[4] * 0.5 + q0[4] }
            local n = 1 / sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
            self.q = fq({ q[1] * n, q[2] * n, q[3] * n, q[4] * n })
            self.M = fm(quatToRows(self.q))
        end
        self.Iinv = fm(self:worldInvInertia())
        local c1 = xform(self.com, self.M)
        self.pos = fv(add(self.pos, sub(c0, c1)))
    else
        self.vel = fv({ 0, 0, 0 }); self.w = fv({ 0, 0, 0 })
    end
    self.F = fv({ 0, 0, 0 }); self.T = fv({ 0, 0, 0 })
    -- gravity preloaded for the next step (0x6F64A0, after the clear)
    if not self.asleep then self.F[2] = f32(self.F[2] + (self.gravity * self.mass)) end
end
M.Body = Body

-- ------------------------------------------------------------------ ground
-- DEVIATION (PORT_EXCEPTIONS 5): the game queries world collision (0x817090) for the plane under a point; this
-- port's default is one flat plane y = groundY with normal +Y. 0x817090(p, &plane, ...) returns {n, d} with
-- d = n . (P0 - p): the signed height of the ground above p. The chip passes its own ground (opts.ground) with the
-- same query(p) -> {n, d} shape for Source's world.
local FlatGround = {}
FlatGround.__index = FlatGround
function FlatGround.new(y) for _ in next, NOJIT do end return setmetatable({ y = f32(y or 0) }, FlatGround) end
function FlatGround:query(p) for _ in next, NOJIT do end return { n = { 0, 1, 0 }, d = self.y - p[2] } end
M.FlatGround = FlatGround

-- ------------------------------------------------------------------ tables shared by the routines
local AIR_TBL                     -- 0xAAAD38 = {0xA638F8, 3} (static init 0x9B7950)
local CURVE_E4, CURVE_D0          -- 0xA638E4 / 0xA638D0 (exported by export_car.py)
local LAUNCH_TBL                  -- 0xA63A88 = {0xA637BC, 6} (launch routine 0x6EF990)
local YAW_TBL                     -- 0xAAACB8 = {0xAAADE0, 7} (static inits 0x9B7B60 / 0x9B79F0)
local CURVE_A90                   -- 0xA63A90 rear grip curve of the yaw assist
local SC                          -- steering controller curves 0xA639A0 .. 0xA63A54, keyed by address

-- 0x6A1CE0: piecewise-linear lookup over (x, y) pairs, clamped; equal x -> midpoint
local function curvePairs(t, x, eps) for _ in next, NOJIT do end
    local n = #t
    if n < 2 then return n > 0 and t[1][2] or 0 end
    if x <= t[1][1] then return t[1][2] end
    if t[n][1] <= x then return t[n][2] end
    for i = 1, n - 1 do for _ in next, NOJIT do end
        local a, b = t[i], t[i + 1]
        if a[1] <= x and x < b[1] then
            local dx = b[1] - a[1]
            if abs(dx) <= eps then return (b[2] - a[2]) * 0.5 + a[2] end     -- eps = 0x9CB5D0
            return ((x - a[1]) / dx) * (b[2] - a[2]) + a[2]
        end
    end
    return t[1][2]
end
-- 0x481AE0: piecewise linear over (x, y) pairs, clamped at both ends
local function pairTable(t, x) for _ in next, NOJIT do end
    local n = #t
    if n < 2 then return n > 0 and t[1][2] or 0 end
    if x < t[1][1] then return t[1][2] end
    if t[n][1] <= x then return t[n][2] end
    for i = 1, n - 1 do for _ in next, NOJIT do end
        local a, b = t[i], t[i + 1]
        if a[1] <= x and x < b[1] then
            local f = (x - a[1]) / (b[1] - a[1])
            return f * b[2] + (1 - f) * a[2]
        end
    end
    return 0
end
M.pairTable, M.curvePairs = pairTable, curvePairs

-- AverageWindow (ctor 0x6AB690(time, rate): n = ftol(time*rate + 0.5) slots; reset 0x6A21E0; record 0x6A2250).
-- +6 filled count, +7 write index, +8 sum, +0xC average, +0x28 time span, +0x2C oldest index; samples older than
-- the span (by the sim clock) are dropped. Indices are 0-based as the game's (slot i in data[i + 1]).
local AverageWindow = {}
AverageWindow.__index = AverageWindow
function AverageWindow.new(time, rate) for _ in next, NOJIT do end
    local w = setmetatable({}, AverageWindow)
    w.span = f32(time); w.n = trunc(time * rate + 0.5)
    w:reset(0)
    return w
end
function AverageWindow:reset(v) for _ in next, NOJIT do end
    self.data, self.times = {}, {}
    for i = 1, self.n do for _ in next, NOJIT do end self.data[i] = v; self.times[i] = 0 end
    self.avg = 0; self.filled = 0; self.oldest = 0; self.idx = 0; self.sum = f32(self.n * v)
end
function AverageWindow:record(v, t) for _ in next, NOJIT do end
    local i = self.idx
    local D, Tm = self.data, self.times
    if D[i + 1] == 0 and Tm[i + 1] == 0 then self.filled = self.filled + 1
    else self.sum = f32(self.sum - D[i + 1]) end
    self.sum = f32(v + self.sum)
    D[i + 1] = f32(v); Tm[i + 1] = f32(t)
    while self.span < t - Tm[self.oldest + 1] do for _ in next, NOJIT do end
        local o = self.oldest
        if 0 < Tm[o + 1] then
            self.sum = f32(self.sum - D[o + 1]); D[o + 1] = f32(0); Tm[o + 1] = f32(0); self.filled = self.filled - 1
        end
        self.oldest = o + 1 >= self.n and 0 or o + 1
    end
    if self.filled == 0 then self.avg = self.sum else self.avg = self.sum / self.filled end
    self.idx = i + 1 >= self.n and 0 or i + 1
end

-- ------------------------------------------------------------------ wheel + tyre (one object, 0x140 bytes)
local Wheel = {}
Wheel.__index = Wheel
function Wheel.new(i, axle, r) for _ in next, NOJIT do end
    local w = setmetatable({}, Wheel)
    w.i = i; w.axle = axle; w.r = f32(r)                    -- +0xF4, +0x108, +0xC0 (i and axle 0-based as the game's)
    w.loc = fv({ 0, 0, 0 }); w.hub = fv({ 0, 0, 0 }); w.vel = fv({ 0, 0, 0 })
    w.n = { 0, 1, 0 }; w.dist = f32(0); w.comp = f32(0); w.airTime = f32(0); w.force = fv({ 0, 0, 0 })
    w.brakeIn = f32(0); w.ebrakeIn = f32(0)                -- +0xC4 / +0xC8
    w.w = f32(0); w.load = f32(0); w.Flat = f32(0); w.Flong = f32(0)   -- +0xCC +0xD0 +0xD4 +0xD8
    w.Tdrive = f32(0); w.Tbrake = f32(0)                   -- +0xDC / +0xE0
    w.latScale = f32(1); w.grip = f32(1)                   -- +0xE4 / +0xE8
    w.slip = f32(0); w.acc = f32(0); w.prevFwd = f32(0)    -- +0xEC +0xF0 +0xF8
    w.alpha = f32(0); w.traction = f32(1); w.slipAng = f32(0)   -- +0x104 +0x10C +0x114
    w.A = f32(0.5); w.Bk = f32(1); w.C120 = f32(1); w.D124 = f32(0); w.E128 = f32(1); w.F12C = f32(1)
    w.vLat = f32(0); w.locked = false; w.roll = 1; w.D13C = f32(0)   -- +0x130 +0x134 +0x138 +0x13C
    w.timer = f32(0); w.bottomT = f32(0)
    return w
end
function Wheel:reset(A, b, c, d) for _ in next, NOJIT do end                          -- 0x6DF3F0
    self.A = f32(A); self.grip = f32(c); self.Tdrive = f32(0); self.Tbrake = f32(0); self.Flat = f32(0); self.Flong = f32(0)
    self.Bk = f32(b); self.D124 = f32(0); self.C120 = f32(1); self.E128 = f32(1); self.F12C = f32(1); self.D13C = f32(d)
    self.force = fv({ 0, 0, 0 })
end
function Wheel:gripVsSpeed(speed, K) for _ in next, NOJIT do end                      -- 0x6DF570
    if not self.locked and self.w >= 0 and self.i > 1 then
        local f = (speed - K.GRIP_V0) * K.GRIP_VK
        if f < 1 then return (f < 0 and 0 or f) * K.GRIP_A + K.GRIP_B end
        return 1 * K.GRIP_A + K.GRIP_B
    end
    return 1
end
function Wheel:lockTest(car, v) for _ in next, NOJIT do end                           -- 0x6DF610
    local K, B, a = car.K, car.B, self.axle + 1
    local Tl = (B.EBRAKE * K.FTLB2NM * K.EBRAKE_K * self.ebrakeIn +
                B.BRAKES[a] * K.FTLB2NM * B.BRAKE_LOCK[a] * K.BRAKE_K * self.brakeIn) * K.LOCK_K
    if self.r * v + K.LOCK_W * abs(self.w) < Tl then
        self.locked = 1 < Tl
        self.w = f32(0)
    else
        self.locked = false
    end
end
function Wheel:latForce(car, load, slipTurns) for _ in next, NOJIT do end             -- 0x6DF480
    local K = car.K
    local d = slipTurns * 360 * 0.5
    local i = trunc(d)
    local L = load * 0.001 * 0.8
    -- fimul [*0xA6358C + 8]: the int at 0xA63584 (-2). DEVIATION (PORT_EXCEPTIONS 1, user 2026-11-14): |-2|.
    local k = car.T.GRIP_SCALE[self.axle + 1] * abs(K.LAT_INT) * self.Bk * K.LAT_K
    if i >= 6 then return curveEval(car.LAT[7], L) * k end
    local f0, f1 = curveEval(car.LAT[i + 1], L), curveEval(car.LAT[i + 2], L)
    return ((f1 - f0) * (d - i) + f0) * k
end
function Wheel:rollState() for _ in next, NOJIT do end                                -- 0x6DF6D0
    if self.roll == 0 then if self.w < 0 then self.w = f32(0) end
    elseif self.roll == 2 and self.w > 0 then self.w = f32(0) end
    if self.w > 1e-6 then self.roll = 0
    elseif self.w >= -1e-6 then self.roll = 1
    else self.roll = 2 end
end
function Wheel:updateFree(car, dt) for _ in next, NOJIT do end                        -- 0x6DF760
    local K, B = car.K, car.B
    self.load = f32(0); self.slip = f32(0); self.traction = f32(0); self.slipAng = f32(0)
    self:lockTest(car, 0)
    if not self.locked then
        local tb = B.BRAKES[self.axle + 1] * K.FTLB2NM * K.BRAKE_K * self.brakeIn
        local te = B.EBRAKE * K.FTLB2NM * K.EBRAKE_K * self.ebrakeIn
        if self.w > 0 then tb = -tb end
        self.Tbrake = f32(self.Tbrake + tb)
        if self.w > 0 then te = -te end
        self.Tbrake = f32(self.Tbrake + te)
        self.alpha = f32((self.Tbrake + self.Tdrive) / K.TIRE_INERTIA)
        self.w = f32(self.w + (self.alpha * dt))
    else
        self.alpha = f32(0); self.w = f32(0)
    end
    self:rollState()
    self.Flat = f32(0); self.Flong = f32(0)
end
-- 0x6EE920 Tire::UpdateLoaded(vLat, vFwd, speed, load, dT, state) -> lateral force
function Wheel:updateLoaded(car, vLat, vFwd, speed, load, dT, s) for _ in next, NOJIT do end
    local K, B, T, a = car.K, car.B, car.T, self.axle + 1
    local tb = B.BRAKES[a] * K.FTLB2NM * K.BRAKE_K
    local te = B.EBRAKE * K.FTLB2NM * K.EBRAKE_K
    local dyn, stat = T.DYNAMIC_GRIP[a], T.STATIC_GRIP[a]
    if self.load <= 0 and not self.locked then self.w = f32(vFwd / self.r) end
    local prev = self.prevFwd
    self.prevFwd = f32(vFwd)
    local fwdAcc = (vFwd - prev) / dT
    self.load = f32(load > 0 and load or 0)
    self.vLat = f32(vLat)
    tb = tb * self.brakeIn; te = te * self.ebrakeIn
    local absF = abs(vFwd)
    if 1 <= absF then
        if self.w > 0 then tb = -tb end
        if not self.locked then self.Tbrake = f32(self.Tbrake + tb) end
        if self.w > 0 then te = -te end
        if not self.locked then self.Tbrake = f32(self.Tbrake + te) end
    else
        local k = 1 / self.r
        if not self.locked then
            self.Tdrive = f32(-(self.ebrakeIn * self.Tdrive) + self.Tdrive)
            self.Tbrake = f32(-(k * self.brakeIn * vFwd * load) + self.Tbrake)
            self.Tbrake = f32(-(k * self.ebrakeIn * vFwd * load) + self.Tbrake)
        end
    end
    self.slipAng = f32(angTurns(vLat, absF))
    local g1c, g24 = 0, 1
    local slip = self.w * self.r - vFwd
    self.slip = f32(slip)
    local sl = sqrt(slip * slip + vLat * vLat)
    local gs = self:gripVsSpeed(speed, K)
    local vv = sqrt(vFwd * vFwd + vLat * vLat)
    if 1e-6 < sl and 1e-6 < vv then
        g24 = dyn * self.grip * gs
        g1c = (g24 / sl) * self.load
        self:lockTest(car, (self.load / vv) * g24 * absF)
    end
    local skipLong = false
    if self.traction < 1 or self.locked then
        self.Flong = f32(slip * g1c)
        self.Flat = f32(-(g1c * vLat))
        if speed < K.MPH1 and 0.1 < g24 then
            local inv = 1 / g24
            self.Flat = f32(-(g1c * vLat) * inv)
            self.Flong = f32(inv * slip * g1c)
        end
        local tq = (self.Tbrake + self.Tdrive) / self.r
        local fl = self.Flong
        if 0 < tq * fl then
            if fl <= 0 then if fl <= tq then fl = tq end
            elseif tq <= fl then self.Flong = f32(tq); skipLong = true end
        end
        if not skipLong then self.Flong = f32(fl) end
    else
        self.locked = false
        self.Flong = f32((self.Tbrake + self.Tdrive) / self.r)
        local f = self:latForce(car, self.load, abs(self.slipAng))
        self.Flat = f32(0 < vLat and -f or f)
    end
    local flat = self.latScale * self.Flat
    self.Flat = f32(flat)
    if 1 <= self.traction and not self.locked then
        self.Flong = f32(((self.alpha * self.r - fwdAcc) / self.r) * K.TIRE_INERTIA + self.Flong)
    end
    -- D124 == 0 always here (0x6DF3F0 clears it each step)
    local lim = self.C120 * self.grip * stat * self.load * gs
    local burn = false
    if not ((2 <= speed) or (s.throttle <= 0.99999899) or (1e-6 <= s.brake) or (1e-6 <= s.handbrake) or (s.mode < 2)) then
        burn = true
        lim = lim * 0.2                                     -- 0x9E4ED0
        self.slip = f32(self.slip * 10)                     -- 0x9E4F38
    end
    local mag = sqrt(self.Flong * self.Flong + flat * flat)
    local f2 = self.A
    self.traction = f32(1)
    if lim < mag and 0.001 < mag then
        lim = lim / mag
        self.traction = f32(burn and lim * 0.2 or lim)
        self.Flat = f32(lim * self.Flat)
        self.Flong = f32(lim * self.Flong)
        if burn then self.Flong = f32(self.Flong * 6) end   -- 0x9E4F28
        f2 = lim * lim * f2
    end
    local as = abs(slip)
    if f2 < as then self.traction = f32((self.traction / as) * f2) end
    -- surface W+0xA0 = simsurface layout: +0xF0 LATERAL_GRIP, +0xEC DRIVE_GRIP, +0xE4 ROLLING_RESISTANCE.
    -- The port has no world (PORT_EXCEPTIONS 5): every wheel keeps the default surface 0x90A4D09A.
    local SF = car.SURF
    local surfLat, surfLong, surfE4 = SF.LATERAL_GRIP, SF.DRIVE_GRIP, SF.ROLLING_RESISTANCE
    self.Flat = f32(surfLat * self.Flat)
    self.Flong = f32(surfLong * self.Flong)
    if vFwd <= 1 then
        local v = abs(vLat)
        if 1 <= v then v = 1 end
        self.Flat = f32(v * self.Flat)
    else
        self.Flong = f32(self.Flong - (self.D13C / T.GRIP_SCALE[a]) * sin(self.slipAng * K.TWO_PI) * self.Flat)
    end
    if not self.locked then
        if self.traction < 1 then
            local acc = ((self.Tbrake + self.Tdrive) - self.Flong * self.r + self.acc) * 0.5
            self.acc = f32(acc)
            self.alpha = f32((acc - K.TIRE_K2 * surfE4 * self.w) / K.TIRE_INERTIA - (self.slip * self.traction) / (dT * self.r))
        end
        self.alpha = f32((fwdAcc / self.r - self.alpha) * self.traction + self.alpha)
    else
        self.alpha = f32(0)
    end
    self.w = f32(dT * self.alpha + self.w)
    self:rollState()
    return self.Flat
end
M.Wheel = Wheel

-- ------------------------------------------------------------------ engine: EngineRacer (SPEC 13)
-- Behaviour "EngineRacer" (ctor 0x705520, update 0x6FFE60); the constant interfaces of the player's car are
-- listed in the JS (vehicle vfE0 = 0, vf24 false, +0x110 factors 1, +0x17C 0, +0x180 wobble never runs).
local EngineRacer = {}
EngineRacer.__index = EngineRacer
function EngineRacer.new(car) for _ in next, NOJIT do end
    local e = setmetatable({}, EngineRacer)
    e.car = car
    local E, K = car.E, car.K
    -- 0x6F1350 reset
    e.driveTorque = f32(0)                 -- +0x78 (read by the Racer through vf20 0x6F11D0)
    e.gear = 2                             -- +0x7C: 0 R, 1 N, 2.. forward
    e.shiftTime = f32(0)                   -- +0x80
    e.throttle = f32(0)                    -- +0x84
    e.spool = f32(0); e.indOut = f32(0); e.boost = f32(0)   -- +0x88 +0x8C +0x90
    e.rpmW = f32(E.IDLE * K.RPM2RAD)       -- +0xE4 engine speed (rad/s)
    e.accel = f32(0)                       -- +0xE8
    e.ecW = f32(0)                         -- +0xEC wheel-side engine speed (rad/s)
    e.nosMult = f32(1)                     -- +0xF4
    e.nosOn = f32(0)                       -- +0xF8
    e.slipPrev = f32(0)                    -- +0xFC
    e.negTorque = false                    -- +0x100
    e.shiftDelay = f32(0)                  -- +0x104 (set to 1.25 by 0x6FFD30)
    e.rpmDisp = f32(E.IDLE)                -- +0x164 smoothed rpm (tach)
    e.shifted = 0; e.shiftReq = 0          -- +0x168 / +0x16C
    e.clutch = { state = 0, timer = 0, dur = 0 }   -- +0x184 / +0x188 / +0x18C
    -- ctor 0x705520: +0xF0 nitrous amount = NOS_CAPACITY > 0 ? 1 : 0
    e.nosAmount = car.NOS.NOS_CAPACITY > 0 and 1 or 0
    -- 0x6E3370: shift tables (0x6C8890) and peak torque (0x6C2EF0 -> 0x6C2DA0)
    e:buildShiftTables()
    local pkRpm, pkTq = e:peakTorque()
    e.peakRpm = f32(pkRpm)                 -- +0x174
    e.peakTq = f32(pkTq * K.FTLB2NM)       -- +0x170
    e.peakPow = f32(e:peakPower(car.RC.HP_K))   -- +0x178 = 0x6C2BC0 (0x6E33F8)
    return e
end
function EngineRacer:ratio(g) for _ in next, NOJIT do end                             -- 0x6E2F70
    local r = self.car.X.GEAR_RATIO
    if g >= 0 and g < #r then return r[g + 1] end
    return 0
end
function EngineRacer:efficiency(g) for _ in next, NOJIT do end                        -- 0x6E2FA0
    local e = self.car.X.GEAR_EFFICIENCY
    if g >= 0 and g < #e then return e[g + 1] end
    return 0
end
function EngineRacer:ratioOver(a, b) for _ in next, NOJIT do end                      -- 0x6E2FE0
    local ra, rb = self:ratio(a), self:ratio(b)
    if ra > 0 and rb > self.car.K.EPS6 then return ra / rb end
    return 0
end
-- a table over IDLE..MAX_RPM at x (already clamped), the game's interpolation (0x6C8480 / 0x6F14F0)
local function rpmTable(E, tq, x) for _ in next, NOJIT do end
    local n = #tq
    local u = (x - E.IDLE) / (E.MAX_RPM - E.IDLE) * (n - 1)
    local i = trunc(u)
    local f = u - i
    local j = i + 1 < n - 1 and i + 1 or n - 1
    return (tq[j + 1] - tq[i + 1]) * f + tq[i + 1]
end
-- 0x6C8480: TORQUE[] (ft-lb) over IDLE..MAX_RPM, input clamped to [IDLE, RED_LINE]
function EngineRacer:torqueCurve(rpm) for _ in next, NOJIT do end
    local E = self.car.E
    local tq = E.TORQUE
    local n = #tq
    local x = rpm >= E.RED_LINE and E.RED_LINE or rpm
    if E.IDLE > x then x = E.IDLE end
    if n <= 1 then return n == 1 and tq[1] or 0 end
    return rpmTable(E, tq, x)
end
-- 0x6F14F0: engine braking torque -(clamp01(ENGINE_BRAKING(rpm)) * T)
function EngineRacer:engineBrake(T, rpm) for _ in next, NOJIT do end
    local E = self.car.E
    local eb = E.ENGINE_BRAKING
    local n = #eb
    if n < 2 then return -(T * (n > 0 and eb[1] or 0)) end
    local x = rpm >= E.RED_LINE and E.RED_LINE or rpm
    if E.IDLE > x then x = E.IDLE end
    local v = rpmTable(E, eb, x)
    if v >= 1 then return -(1 * T) end
    if v < 0 then v = 0 end
    return -(v * T)
end
-- 0x6C2880 (tuning record 0): rpm where the turbo spools
function EngineRacer:spoolRpm() for _ in next, NOJIT do end local E = self.car.E; return (E.RED_LINE - E.IDLE) * self.car.IND.SPOOL + E.IDLE end
-- 0x6C28E0(engine, induction, rpm, spool, record 0, &out): boost fraction b and the +0x8C target out
function EngineRacer:boostAt(rpm, spool) for _ in next, NOJIT do end
    local E, IND = self.car.E, self.car.IND
    local out, b = 0, 0
    local s = 1
    if spool < 1 then s = spool; if spool < 0 then s = 0 end end
    local sr, high, low, vac = self:spoolRpm(), IND.HIGH_BOOST, IND.LOW_BOOST, IND.VACUUM
    if high > 0 or low > 0 then
        local m = high <= low and low or high
        if rpm < sr then
            if vac < 0 then
                local r = ramp(rpm, E.IDLE, sr)
                b = r * vac
                out = -(ramp(-b, 0, m) * IND.field_ba0a7d04 * r)
            end
        else
            local t = ramp(rpm, sr, E.RED_LINE)
            b = (1 - t) * low + t * high
            out = ramp(b, 0, m) * IND.field_ba0a7d04 * s
        end
    end
    return s * b, out
end
-- vf50 0x6E31E0: engine torque (N.m) at rpm, with induction boost (+0x90) and nitrous (+0xF4)
function EngineRacer:torqueAt(rpm) for _ in next, NOJIT do end
    return (self.boost + 1) * self:torqueCurve(rpm) * self.car.K.FTLB2NM * self.nosMult   -- vf6C != 6
end
-- 0x6C2DA0: peak of (1 + boost(rpm, spool 1)) * TORQUE[i] over the table rpms, and its rpm
function EngineRacer:peakTorque() for _ in next, NOJIT do end
    local E = self.car.E
    local n = #E.TORQUE
    local rpmPk, best = E.IDLE, 0
    if n > 1 then
        local rpm = E.IDLE
        local step = (E.MAX_RPM - E.IDLE) / (n - 1)
        for i = 1, n do for _ in next, NOJIT do end
            local b = self:boostAt(rpm, 1)
            local v = (b + 1) * E.TORQUE[i]
            if best < v then best = v; rpmPk = rpm end
            rpm = step + rpm
        end
        local r = E.RED_LINE
        if rpmPk < r then r = rpmPk end
        if r < E.IDLE then r = E.IDLE end
        rpmPk = r
    end
    return rpmPk, best
end
-- 0x6C2BC0: peak power, max over the table rpms of (1 + boost(rpm, spool 1)) * TORQUE[i] * rpm * 1.904e-4
-- (0x9E39DC); 0 when the table has fewer than 2 points. Read by the draw (IID 0x403CB0 vf34, SPEC 21).
function EngineRacer:peakPower(HP_K) for _ in next, NOJIT do end
    local E = self.car.E
    local n = #E.TORQUE
    local best = 0
    if n > 1 then
        local rpm = E.IDLE
        local step = (E.MAX_RPM - E.IDLE) / (n - 1)
        for i = 1, n do for _ in next, NOJIT do end
            local b = self:boostAt(rpm, 1)
            local v = (b + 1) * E.TORQUE[i] * rpm * HP_K
            if best < v then best = f32(v) end
            rpm = step + rpm
        end
    end
    return best
end
-- 0x6C8890(trans, engine, induction, up = +0x94, down = +0xBC, 10); up / down indexed by gear + 1
function EngineRacer:buildShiftTables() for _ in next, NOJIT do end
    local E, K, R = self.car.E, self.car.K, self.car.X.GEAR_RATIO
    local n = #R
    self.up, self.down = {}, {}
    for i = 1, 10 do for _ in next, NOJIT do end self.up[i] = 0; self.down[i] = 0 end
    if n > 10 then return end
    local red, top = E.RED_LINE, n - 1
    -- the game passes (rpm = 1.0, spool = rpm) to 0x6C28E0 here (push order at 0x6C89B4); kept as is
    local function tqb(rpm) for _ in next, NOJIT do end local b = self:boostAt(1.0, rpm); return (b + 1) * self:torqueCurve(rpm) end
    for g = 2, top - 1 do for _ in next, NOJIT do end
        local rg, rn = R[g + 1], R[g + 2]
        local found = false
        local rpm = (red + E.IDLE) * K.HALF
        while rpm < red do for _ in next, NOJIT do end
            local t0 = tqb(rpm)
            local t1 = 0
            if abs(rg) > K.SH_EPS then
                local inv = 1 / rg
                local r2 = inv * rn * rpm
                t1 = tqb(r2) * inv * rn
            end
            if t0 < t1 then self.up[g + 1] = f32(rpm); found = true; break end
            rpm = rpm + K.SH_STEP
        end
        if not found then self.up[g + 1] = f32(red - K.SH_RED) end
        self.down[g + 2] = f32(abs(rg) <= K.SH_EPS and 0 or (rn / rg) * self.up[g + 1])
    end
    self.up[top + 1] = f32(red)
end
-- vf4C 0x6E3430(gear, rpm): 2 = upshift, 1 = downshift, 0 = stay
function EngineRacer:autoShift(g, rpm) for _ in next, NOJIT do end
    local c = self.car
    local E, K = c.E, c.K
    if g < 2 then return 0 end
    local up = self.up[g + 1]
    local down = self.down[g + 1]
    local rp = self:ratio(g - 1)
    if g ~= 2 and rp > 0 then
        local d = (self.up[g] / rp) * self:ratio(g) - K.SH_DROP
        local x = (down - E.IDLE) * K.SH_DOWN + E.IDLE
        x = (down - x) * self.throttle + x
        if x < d then d = x end
        down = d
    end
    local wantUp
    if not c.automatic then wantUp = not (E.RED_LINE - K.SH_MAN > rpm)   -- iface +0x4C vf8 = RED_LINE
    else wantUp = not (rpm < up) end
    if wantUp and g < #c.X.GEAR_RATIO - 1 then return 2 end
    if rpm < down and g > 2 then return 1 end
    return 0
end
-- 0x6F1680(g) -> vf30 0x6E3590
function EngineRacer:shift(g) for _ in next, NOJIT do end
    local X = self.car.X
    local n = #X.GEAR_RATIO
    if g > n - 1 or g < 0 then return false end
    if g == self.gear then return false end
    local t = X.SHIFT_SPEED * self:ratio(g)               -- 0x6E3080
    if g < self.gear then t = t * self.car.K.QUARTER end
    self.shiftTime = f32(t)
    self.gear = g
    if self.clutch.state == 0 then self.clutch.state = 2 end
    self.shifted = 1; self.shiftReq = 0
    return true
end
-- 0x6FFD30 (IID 0x403CA0 vf4): a shift request while the box is automatic
function EngineRacer:requestShift(g) for _ in next, NOJIT do end
    if g == self.gear or g < 2 or self.shiftTime > 0 then return false end
    if (g <= self.gear or self.shiftReq ~= 1) and (self.gear <= g or self.shiftReq ~= 2) and self:shift(g) then
        self.shiftDelay = f32(1.25)                         -- immediate 0x3FA00000
        return true
    end
    return false
end
-- 0x6FFBD0: carry out the auto-shift recommendation (+0x16C)
function EngineRacer:autoShiftExec() for _ in next, NOJIT do end
    local c = self.car
    local K = c.K
    if self.gear == 0 or self.shiftTime > 0 or self.shiftDelay > 0 then return end   -- vehicle vf24 false
    if self.gear == 1 then self.gear = 2; return end
    local req = self.shiftReq
    if req == 1 then
        local g = self.gear - 1
        if g > 2 then
            local r = self.ecW * K.RAD2RPM
            local x = self:ratioOver(g, self.gear) * r
            repeat for _ in next, NOJIT do end
                if self:autoShift(g, x) ~= 1 then break end
                g = g - 1
                x = self:ratioOver(g, self.gear) * r
            until not (g > 2)
        end
        self:shift(g)
    elseif req == 2 or req == 4 or req == 5 then
        local all = true
        for i = 0, 3 do for _ in next, NOJIT do end all = all and c:wGround(i) and c:wSlip(i) < K.SH_SLIP end
        if all then self:shift(self.gear + 1) end
    end
end
-- 0x6E2E60 on the clutch record +0x184 (x = input clutch, vf20 of the input)
function EngineRacer:clutchFactor(x, dt) for _ in next, NOJIT do end
    local c, K = self.clutch, self.car.K
    if c.timer > 0 then c.timer = f32(c.timer - dt) end
    if x >= K.EPS6 then
        c.state = x < K.CL_LO and 0 or (x > K.CL_HI and 2 or 1)
        return 1 - x
    end
    if c.timer <= 0 and c.state == 1 then c.state = 0 end
    if c.state == 1 then return 1 - ramp(c.timer, 0, c.dur) * K.CL_HI end
    if c.state == 2 then return K.QUARTER end
    return 1
end
function EngineRacer:engage(t) for _ in next, NOJIT do end                            -- 0x6E2E10
    local c = self.clutch
    if c.state == 2 then c.state = t > 0 and 1 or 0; c.timer = f32(t); c.dur = f32(t) end
end
function EngineRacer:driven(i) for _ in next, NOJIT do end local s = self.car.X.TORQUE_SPLIT; if i < 2 then return s > 0 end return s < 1 end
-- 0x6E3600(lock): driven-wheel speed; lock = clamp to the gear's direction
function EngineRacer:drivenSpeed(lock) for _ in next, NOJIT do end
    local c = self.car
    local split, rev = c.X.TORQUE_SPLIT, self.gear == 0
    local out = 0
    if split > 0 then
        local a = (c:wSpeed(0) + c:wSpeed(1)) * 0.5
        if not lock then if abs(a) > 0 then out = a end
        elseif rev then out = a < 0 and a or 0
        else out = a > 0 and a or 0 end
    end
    if split < 1 then
        local b = (c:wSpeed(3) + c:wSpeed(2)) * 0.5
        if lock then
            if rev then return b < out and b or out end
            return b > out and b or out
        end
        return abs(out) < abs(b) and b or out
    end
    return out
end
-- 0x6E3780: mean slip (+0xEC) of the driven wheels
function EngineRacer:drivenSlip() for _ in next, NOJIT do end
    local c = self.car
    local split = c.X.TORQUE_SPLIT
    local n, sum = 0, 0
    if split < 1 then n = 2; sum = c:wSlip(2) + c:wSlip(3) end
    if split > 0 then n = n + 2; return (c:wSlip(1) + c:wSlip(0) + sum) / n end
    return sum / n
end
-- 0x6E3840(target): move the driven wheels to the target speed (averaged below 40 mph or airborne)
function EngineRacer:syncWheels(target) for _ in next, NOJIT do end
    local c = self.car
    local K, split = c.K, c.X.TORQUE_SPLIT
    local d = target - self:drivenSpeed(false)
    local slow = c:speedAbs() * K.M2MPH < K.SYNC_MPH
    local function pair(a, b) for _ in next, NOJIT do end
        local avg = slow
        if not c:wGround(a) and not c:wGround(b) then avg = true end
        local wa, wb = c:wSpeed(a), c:wSpeed(b)
        if avg then wb = (wb + wa) * 0.5; wa = wb end
        c:wSet(a, wa + d)
        c:wSet(b, wb + d)
    end
    if split < 1 then pair(2, 3) end
    if split > 0 then pair(0, 1) end
end
-- 0x6E3B50(L): airborne driven wheels may not spin past L (same sign) or against it
function EngineRacer:clampAirWheels(L) for _ in next, NOJIT do end
    local c = self.car
    for i = 0, 3 do for _ in next, NOJIT do end
        if not (c:wGround(i) or not self:driven(i)) then
            local w = c:wSpeed(i)
            if w * L < 0 then w = 0
            elseif w > 0 then if w >= L then w = L end
            elseif w < 0 then if w <= L then w = L end end
            c:wSet(i, w)
        end
    end
end
-- 0x481AE0 on the table at 0xA63AB8: piecewise linear, clamped at both ends
function EngineRacer:clutchTable(x) for _ in next, NOJIT do end return pairTable(self.car.CLUTCH_TBL, x) end
-- 0x6E3C60: smoothed rpm for the tach (+0x164)
function EngineRacer:displayRpm(fast, g, dt, old, rpm, I) for _ in next, NOJIT do end
    local K = self.car.K
    local b = ((fast and g >= 3) or g == 1)
    local v = rpm
    local lim = (-(b and K.DISP_K1 or K.DISP_K0) / I) * K.TBL_K
    if dt > 0 and (rpm - old) / dt < lim then lim = lim * dt + old; if rpm <= lim then v = lim end end
    return old * K.DISP_OLD + v * K.DISP_NEW
end
-- vf44 0x6E3DF0(record 0, dt, button): nitrous; returns the torque multiplier (+0xF4). The player interface
-- notes of the JS hold here (SpeedBreaker off, LocalPlayer +0x84 = 1.0, no unlimited-nitrous reward).
function EngineRacer:nitrous(dt, button) for _ in next, NOJIT do end
    local c = self.car
    local N, K = c.NOS, c.K
    if not (N.NOS_CAPACITY > 0 and N.TORQUE_BOOST > 0) then return 1 end   -- iface +0x4C vf2C 0x6F1070
    local mph = c:speedAbs() * K.M2MPH
    local rate, btn = 0, button and 1 or 0
    local gated = false
    if not (mph < N.RECHARGE_MIN_SPEED) then
        if self.gear > 1 then rate = (N.RECHARGE_MAX - N.RECHARGE_MIN) * ramp(mph, N.RECHARGE_MIN_SPEED, N.RECHARGE_MAX_SPEED) + N.RECHARGE_MIN
        else btn = 0; gated = true end
    end
    if not gated and (self.gear < 2 or self.throttle <= 0) then btn = 0 end   -- +0x17C (disabled) is 0
    local engaged = self.nosOn >= 1                       -- iface +0x4C vf20 0x6F1050
    if K.NOS_MPH <= mph then if mph < K.NOS_MPH_LO and engaged then btn = 0 end
    elseif not engaged or mph < K.NOS_MPH_LO then btn = 0 end
    local cap = N.NOS_CAPACITY                            -- 0x6C2860
    if cap <= 0 then self.nosAmount = f32(0); self.nosOn = f32(0); return 1 end
    local dis = N.NOS_DISENGAGE
    if btn == 0 or self.nosAmount <= 0 then
        if self.nosOn > 0 and dis > 0 then
            local v = self.nosOn - dt / dis
            self.nosOn = f32(v <= 0 and 0 or v)
            return 1
        end
        if self.nosAmount < 1 and rate > 0 then
            local inc = dt / rate                         -- (+0x110 vf4 = 0 -> x1)
            local v = 1 * inc + self.nosAmount
            self.nosAmount = f32(v < 1 and v or 1)        -- 0x4022C0(v, 1)
        end
        self.nosOn = f32(0)
        return 1
    end
    local use = dt / cap                                  -- vf6C != 6/7; +0x110 x1
    self.nosAmount = f32(self.nosAmount - 1 * use)
    local ret = N.TORQUE_BOOST + 1                        -- 0x6C2830 (record 0)
    self.nosOn = f32(1)
    if self.nosAmount <= 0 then self.nosAmount = f32(0) end
    return ret
end
-- vf38 0x6E3D00: speed limiter on the wheel-side speed (SPEED_LIMITER[0..1] mph)
function EngineRacer:limiter() for _ in next, NOJIT do end
    local c = self.car
    local E, K = c.E, c.K
    local SL = E.SPEED_LIMITER
    if not (self.gear > 1) or #SL == 0 then return end
    local l0 = SL[1] * K.MPH2MS
    if not (l0 > 0) then return end
    local l1 = (#SL >= 2 and SL[2] or 0) * K.MPH2MS
    if not (l1 > 0) then return end
    local v = self:speedAt(self.ecW * K.RAD2RPM, self.gear)
    if l0 < v then self.throttle = f32((1 - clamp((v - l0) / l1, 0, 1)) * self.throttle) end
end
-- 0x6C3220(trans, engine, tires, rpm, gear): road speed at rpm, capped by SPEED_LIMITER[0]
function EngineRacer:speedAt(rpm, g) for _ in next, NOJIT do end
    local c = self.car
    local E, T, K = c.E, c.T, c.K
    local v = 0
    local rf = c.X.FINAL_GEAR * self:ratio(g)
    if rf < 0 then rf = -rf end
    local span = E.RED_LINE - E.IDLE
    if rf > 0 and span > 0 then
        local function d(a) for _ in next, NOJIT do end return T.RIM_SIZE[a] * K.IN2M + T.ASPECT_RATIO[a] * 0.01 * T.SECTION_WIDTH[a] * 0.002 end   -- 0x9C2938, 0x9CBCB8
        v = (((rpm - E.IDLE) / rf) / span) * E.RED_LINE * (d(1) * K.HALF + d(2) * K.HALF) * K.HALF * K.RPM2RAD
    end
    local SL = E.SPEED_LIMITER
    local cap = (#SL > 0 and SL[1] or 0) * K.MPH2MS
    if cap <= 0 then return v end
    return v < cap and v or cap
end
-- iface +0x44 vf1C 0x6E3A40: top speed (RED_LINE in the top gear, capped by SPEED_LIMITER[0])
function EngineRacer:topSpeed() for _ in next, NOJIT do end
    local n = #self.car.X.GEAR_RATIO
    if n == 0 then return 0 end
    return self:speedAt(self.car.E.RED_LINE, n - 1)
end
-- vf40 0x6E41D0(record 0, dt): induction spool +0x88, boost +0x90, +0x8C
function EngineRacer:induction(dt) for _ in next, NOJIT do end
    local c = self.car
    local IND, K = c.IND, c.K
    if IND.HIGH_BOOST <= 0 and IND.LOW_BOOST <= 0 then self.spool = f32(0); self.boost = f32(0); self.indOut = f32(0); return end   -- 0x6C2750
    local turbo = IND.SPOOL > 0
    local target = ramp(self.throttle, 0, 0.5)            -- immediate 0x3F000000
    local rpm = self.rpmW * K.RAD2RPM
    if self.shiftTime > 0 then target = 0 end             -- iface +0x44 vf10
    if turbo and rpm < self:spoolRpm() then target = 0 end
    if self.spool <= target then
        if target > self.spool then
            local up = IND.SPOOL_TIME_UP
            if up <= K.EPS6 then self.spool = f32(target)
            else local v = dt / up + self.spool; self.spool = f32(target <= v and target or v) end
        end
    else
        local dn = IND.SPOOL_TIME_DOWN
        if dn <= K.EPS6 then self.spool = f32(target)
        else local v = self.spool - dt / dn; self.spool = f32(v <= target and target or v) end
    end
    self.spool = f32(clamp(self.spool, 0, 1))
    local rb, rout = self:boostAt(rpm, self.spool)
    self.boost = f32(rb)
    local k = dt * K.IND_SLEW
    if self.indOut <= rout then
        if rout > self.indOut then local v = k + self.indOut; self.indOut = f32(rout <= v and rout or v) end
    else local v = self.indOut - k; self.indOut = f32(v <= rout and rout or v) end
end
-- vf48 0x6FFDA0
function EngineRacer:preUpdate(dt) for _ in next, NOJIT do end
    local c = self.car
    if c.automatic then self:autoShiftExec() end
    if self.shiftTime > 0 then self.shiftTime = f32(self.shiftTime - dt); if self.shiftTime <= 0 then self.shiftTime = f32(0) end end
    if self.shiftDelay > 0 and self.shiftReq ~= 0 then
        local v = self.shiftDelay - (c.K.TWO - c.inp.throttle) * dt
        self.shiftDelay = f32(v <= 0 and 0 or v)
    end
end
-- update 0x6FFE60(dt)
function EngineRacer:update(dt) for _ in next, NOJIT do end
    local c = self.car
    local E, X, K, inp = c.E, c.X, c.K, c.inp
    self.throttle = f32(inp.throttle)                     -- vf3C 0x6E4430
    self.nosMult = f32(self:nitrous(dt, inp.nos ~= 0))    -- vf44
    self:limiter()                                        -- vf38
    self:induction(dt)                                    -- vf40
    self:preUpdate(dt)                                    -- vf48
    local g = self.gear
    local topW = (c.automatic and E.RED_LINE or E.MAX_RPM) * K.RPM2RAD   -- vf34 0x6F1230 = input vf4C
    local idleW = E.IDLE * K.RPM2RAD
    local I = (E.FLYWHEEL_MASS * K.FLY_K + K.QUARTER) * (g ~= 1 and 1 or K.FLY_N)   -- 0x6C2720
    local W0, W1 = self:drivenSpeed(false), self:drivenSpeed(true)
    local gf = c.wasGrounded * K.QUARTER                  -- wheel iface vf4C * 0.25, at least 0.25
    if not (K.QUARTER <= gf) then gf = K.QUARTER end
    local clutch = self:clutchFactor(inp.clutch, dt)
    local sign = g ~= 0 and 1 or -1
    local ratio = self:ratio(g) * X.FINAL_GEAR * sign
    local rpm = self.rpmW * K.RAD2RPM
    local tc = X.TORQUE_CONVERTER
    if tc > 0 then
        local x = (1 - ramp(rpm, E.IDLE, self.peakRpm)) * tc * self.throttle
        if self.shiftTime > 0 then x = x * clutch end
        ratio = (x + 1) * ratio
    end
    if ratio == 0 and g ~= 1 then return end
    if g == 0 or g == 2 then
        local lim = (g == 0 and K.ENG_RPM_REV or K.ENG_RPM_1ST) * K.RPM2RAD + idleW
        if lim < self.rpmW or lim < self.ecW or self.throttle >= K.CL_LO then self:engage(0.05)   -- immediate 0x3D4CCCCD
        elseif self.clutch.state == 0 then self.clutch.state = 2 end
    elseif g == 1 then
        if self.clutch.state == 0 then self.clutch.state = 2 end
    else self:engage(0.25) end                            -- immediate 0x3E800000
    local T = self:torqueAt(rpm)
    if g == 0 then T = T * K.REV_TQ end
    local EB = self:engineBrake(T, rpm)
    local prevEC = self.ecW
    local EC = (topW - idleW) / topW * ratio * W1 + idleW
    self.ecW = f32(EC)
    local dEC = (EC - prevEC) / dt
    if g ~= 1 and self.clutch.state == 0 and EB * sign * W0 > 0 then EB = -EB end
    local Tn = T * self.throttle
    if self.throttle < K.EPS6 then Tn = Tn + EB end
    local Tc, Xd = 0, 0
    self.negTorque = Tn < 0
    if g ~= 1 then
        local st = self.clutch.state
        if st == 0 then self.slipPrev = f32(0); Xd = Tn; Tc = -(Xd * gf)
        elseif st == 1 then
            local d = self.rpmW - EC
            if d > K.SLIP_CLAMP then d = K.SLIP_CLAMP elseif d < -K.SLIP_CLAMP then d = -K.SLIP_CLAMP end
            local k = K.SLIP_K
            local e = (EC - self.rpmW) * K.RAD2RPM
            if self.slipPrev ~= 0 and e * self.slipPrev < 0 and abs(e) > K.SLIP_BIG and abs(self.slipPrev) > K.SLIP_BIG then k = k * K.HALF end
            self.slipPrev = f32(e)
            Xd = k * d * clutch
            Tc = -(Xd * gf)
        elseif st == 2 then self.slipPrev = f32(0) end
        if st == 0 then
            local invI = 1 / I
            local A = (Tc + Tn) * invI - dEC
            local c40 = 1 - X.TORQUE_SPLIT
            local den = invI
            if X.TORQUE_SPLIT > 0 then den = (1 - c40) * abs(ratio) * abs(ratio) * K.INERTIA_K + den end   -- 0x6E30E0
            if X.TORQUE_SPLIT < 1 then den = abs(ratio) * abs(ratio) * c40 * K.INERTIA_K + den end         -- 0x6E30C0
            local y = A / den
            Xd = (y < 0 and y or 0) + Xd                  -- 0x4022C0(y, 0)
            Tc = Tc - y * gf
        end
        if st == 0 and c.wasGrounded > 0 then
            local s = self:drivenSlip()
            local diff = self.ecW - self.rpmW
            if self.throttle > K.SNAP_THR and sign * s > K.CL_LO and g <= 2 and diff < 0 then
                self.ecW = f32(self.rpmW)
                self:syncWheels(self.rpmW / ratio)
            else
                local lim = abs(Tn)
                Tc = clamp(diff * K.SLIP_K, -lim, lim) + Tc   -- 0x4010E0
            end
        end
        if g == 2 or g == 0 then
            local S = Tc + Tn
            if Tc < Tn and S < 0 then Tc = self:clutchTable(S * K.TBL_K) * X.CLUTCH_SLIP * S + Tc end
        end
    end
    if g ~= 1 and self.throttle > 0 and g <= 2 and self.clutch.state == 0 and Tc * Tn < 0 then
        local r = ramp(rpm, E.IDLE, self.peakRpm)
        local f = 1 - X.CLUTCH_SLIP * self.throttle * (1 - r * self.throttle)
        Tc = f * f * Tc
    end
    local a = (Tc + Tn) / I
    self.accel = f32(a)
    self.rpmW = f32(clamp(a * dt + self.rpmW, idleW, topW))   -- 0x402290
    if ratio ~= 0 then self:clampAirWheels(topW / ratio) end
    if self.ecW > topW and ratio ~= 0 then
        if Xd * ratio > 0 then Xd = 0 end
        self.ecW = f32(topW)
        self:syncWheels(topW / ratio)
    end
    self.driveTorque = f32(self:efficiency(g) * Xd * ratio)   -- +0x78
    local fast = self.shiftTime > 0 or self.clutch.state == 2
    self.rpmDisp = f32(self:displayRpm(fast, g, dt, self.rpmDisp, self.rpmW * K.RAD2RPM, I))
    self.shiftReq = self.clutch.state == 0 and self:autoShift(g, self.ecW * K.RAD2RPM) or 0   -- vehicle vf24 false
end
function EngineRacer:rpm() for _ in next, NOJIT do end return self.rpmW * self.car.K.RAD2RPM end
M.EngineRacer = EngineRacer

-- ------------------------------------------------------------------ the car
local Car = {}
Car.__index = Car
function Car.new(data, opts) for _ in next, NOJIT do end
    opts = opts or {}
    local c = setmetatable({}, Car)
    M.prepare(data)
    ATAN = data.exe.atan0
    c.K = data.exe.consts
    if not data.render then error("car data has no render constants: re-export with tools/export_car.py") end
    c.RC = data.render.consts                             -- render-state constants (SPEC 21)
    c.LAT = data.exe.lat_curves
    c.C = data.attrs.chassis
    c.T = data.attrs.tires
    c.B = data.attrs.brakes
    c.X = data.attrs.transmission
    c.E = data.attrs.engine
    c.ground = opts.ground or FlatGround.new(0)
    local C, T = c.C, c.T
    local mass = data.pvehicle.MASS                       -- pvehicle MASS (+0x40)
    -- RBComplexParams as PVehicle 0x6D9BB0 fills them: half extents = the model's first collision bound
    -- (GLOBALB.LZC chunk 0x8003B900, shorts x 0.001), inertia = 0x75D0D0: I = (1/12) m (full extents^2 of the
    -- other two axes) x pvehicle TENSOR_SCALE.
    local half = opts.halfExtents or data.body.half_extents
    local ts = data.body.tensor_scale
    local e = { 2 * half[1], 2 * half[2], 2 * half[3] }
    local I = { (e[3] * e[3] + e[2] * e[2]) * (1 / 12) * mass * ts[1],
                (e[3] * e[3] + e[1] * e[1]) * (1 / 12) * mass * ts[2],
                (e[2] * e[2] + e[1] * e[1]) * (1 / 12) * mass * ts[3] }
    local rbs = data.attrs.rigidbodyspecs
    local cm = rbs.field_91eb5d15 or { 0, 0, 0 }          -- rigidbodyspecs +0x90 (0x707048)
    c.body = Body.new(mass, I, rbs.GRAVITY, { cm[1], cm[2], cm[3] })
    c.halfExtents = half
    -- wheels (0x6EF330 / 0x6EE810)
    c.wheels = {}
    for i = 0, 3 do for _ in next, NOJIT do end
        local a = floor(i / 2)
        local front = i < 2 and 1 or 2                    -- the JS's [0] / [1]
        -- 0x6C2B00: diameter = RIM*0.0254 + ASPECT*0.01*WIDTH*0.002; radius = max(0.1, d*0.5)
        local diam = T.ASPECT_RATIO[front] * 0.01 * T.SECTION_WIDTH[front] * 0.002 + T.RIM_SIZE[front] * c.K.IN2M
        local r = max(0.1, diam * 0.5)
        c.wheels[i + 1] = Wheel.new(i, a, r)
    end
    -- hub positions (0x6EF330): x = (TRACK - SECTION_WIDTH*0.001) * (-0.5 left | +0.5 right),
    -- z = FRONT_AXLE (front) or FRONT_AXLE - WHEEL_BASE (rear); y = -(body dims y) (rb vf4C, floored at 0.001).
    c.dims = { max(0.001, half[1]), max(0.001, half[2]), max(0.001, half[3]) }
    local xf = C.TRACK_WIDTH[1] - T.SECTION_WIDTH[1] * 0.001
    local xr = C.TRACK_WIDTH[2] - T.SECTION_WIDTH[2] * 0.001
    local hubY = -c.dims[2]
    c.wheels[1].loc = fv({ xf * -0.5, hubY, C.FRONT_AXLE })
    c.wheels[2].loc = fv({ xf * 0.5, hubY, C.FRONT_AXLE })
    c.wheels[3].loc = fv({ xr * -0.5, hubY, C.FRONT_AXLE - C.WHEEL_BASE })
    c.wheels[4].loc = fv({ xr * 0.5, hubY, C.FRONT_AXLE - C.WHEEL_BASE })
    c.wasGrounded = 0                                     -- Racer +0xE0
    c.pvSlip = f32(0); c.pvSpeed = f32(0)                 -- PVehicle +0x130 / +0x124 (ctor 0x6DA69A / 0x6DA6AC: 0)
    c.pvSpeedFwd = f32(0)                                 -- PVehicle +0x120 (0x6C0A60)
    c.airTime = f32(0); c.airMax = f32(0)                 -- Racer +0x78 / +0x7C (0x6F7C70)
    c.hbRamp = f32(1); c.driftAmt = f32(0)                -- Racer +0x198 (1.0 from 0x6DF370) / +0xF0
    -- yaw/drift assist 0x6F8FA0 state: +0xEC state, +0x1A4 speed at full drift, +0x1A8 latch, +0x1B4 blend
    c.driftState = 0; c.driftSpeed = f32(0); c.driftLatch = f32(0); c.driftBlend = f32(0)
    -- launch state Racer +0xF4 count (int), +0xF8 timer, +0xFC factor, +0x100 calm time (ctor 0x7036C0)
    c.launchSt = { count = 0, timer = 0, factor = 1, calm = 0 }
    -- steering controller state, Racer +0x104 object (ctor 0x6EE7A0 / 0x6DF370): +0x104 angle (deg), +0x114 rate
    -- limit (45), +0x118 last mapped input, AverageWindows +0x11C (0.55 s) and +0x154 (0.15 s) at 60/s
    c.sc = { ang = 0, lim = 45, inp = 0, w1 = AverageWindow.new(0.55, 60), w2 = AverageWindow.new(0.15, 60) }
    -- Racer +0xD8: only AIVehicleHuman has it -> player cars use 0x6EF540 (the JS's note)
    if opts.player ~= nil then c.player = not not opts.player else c.player = true end
    c.settings = data.player_settings                     -- PlayerSettings record (defaults, 0x4AFA40)
    c.bodyPlane = c.ground:query(c.body.pos)              -- body +0xC4
    c.steerAngle = f32(0)                                 -- Racer +0x19C
    c.SURF = data.attrs.simsurface                        -- default wheel surface (instance 0xB4D920)
    c.IND = data.attrs.induction
    c.NOS = data.attrs.nos
    c.CLUTCH_TBL = data.exe.clutch_tbl
    -- InputPlayer vf4C 0x40B410: automatic unless the player picked manual
    if opts.automatic ~= nil then c.automatic = not not opts.automatic else c.automatic = true end
    -- raw controls; inputUpdate() turns them into the InputPlayer fields (c.inp)
    c.input = { throttle = 0, brake = 0, handbrake = 0, steer = 0, nos = 0, clutch = 0, shift = 0 }
    c.inp = { throttle = 0, brake = 0, handbrake = 0, steer = 0, nos = 0, clutch = 0 }
    c.time = 0
    c.engine = EngineRacer.new(c)
    c.out = {}
    return c
end

-- Port helper (not game code): body height at which the tyres just touch the flat ground (the JS's spawnHeight)
function Car:spawnHeight(groundY) for _ in next, NOJIT do end
    local rideH = max(self.C.RIDE_HEIGHT[1], self.C.RIDE_HEIGHT[2]) * self.K.IN2M
    return (groundY or 0) + self.dims[2] + rideH
end

-- Racer wheel interface (Racer +0x44, vtable 0x9E5E68), used by EngineRacer; i is 0-based as the game's
function Car:wGround(i) for _ in next, NOJIT do end return self.wheels[i + 1].comp > 0 end                   -- vf24 0x6F89F0
function Car:wSlip(i) for _ in next, NOJIT do end return self.wheels[i + 1].slip end                         -- vf30 0x6F8890
function Car:wSpeed(i) for _ in next, NOJIT do end                                                           -- vf50 0x6DF960
    local W = self.wheels[i + 1]
    if W.locked then return 0 end
    if W.comp > 0 and 1 <= W.traction then return W.prevFwd / W.r end
    return W.w
end
function Car:wSet(i, w) for _ in next, NOJIT do end self.wheels[i + 1].w = f32(w) end                       -- vf54 0x6F8910
-- PVehicle speeds (0x6C0A60): +0x120 = |v| signed by the forward axis (vfA4), +0x124 = |v| (vfAC)
function Car:speedAbs() for _ in next, NOJIT do end local v = self.body.vel; return sqrt(dot(v, v)) end
function Car:speedFwd() for _ in next, NOJIT do end
    local s = self:speedAbs()
    if dot(self.body.vel, self.body.M[3]) < 0 then return -s end
    return s
end

-- InputPlayer (update 0x4286F0), the parts that feed the car: pedals into +0xC0 throttle / +0xC4 brake, the shift
-- buttons (0x419310), automatic reverse (0x4193C0) and the release brake (0x4191D0).
function Car:inputUpdate() for _ in next, NOJIT do end
    local raw, inp, eng, K = self.input, self.inp, self.engine, self.K
    local T, B = clamp(raw.throttle or 0, 0, 1), clamp(raw.brake or 0, 0, 1)
    inp.throttle = T; inp.brake = B
    inp.handbrake = raw.handbrake or 0; inp.steer = raw.steer or 0
    inp.nos = (raw.nos and raw.nos ~= 0 and raw.nos ~= false) and 1 or 0; inp.clutch = raw.clutch or 0
    if raw.shift and raw.shift ~= 0 then self:gearDelta(raw.shift); raw.shift = 0 end
    -- 0x4193C0 runs when the box is automatic (the other two conditions at 0x429165 are game state)
    if self.automatic then
        local v = self:speedFwd()
        if eng.gear == 0 then if K.REV_EXIT < v and (B == 0 or T > 0) then eng:shift(2) end
        elseif v < K.REV_ENTER and B > 0 and T == 0 then eng:shift(0) end
        if eng.gear == 0 then inp.throttle = B; inp.brake = T end   -- vf2C sets +0xC0, vf30 sets +0xC4
    end
    -- 0x4191D0: with no pedal pressed, brake = 1 - 0.75 * ramp(speed, 0, 8 | 10 in reverse)
    if T <= 0 and B <= 0 then
        local v, k = self:speedFwd(), nil
        if eng.gear < 1 then k = 10; v = -v               -- immediate 0x41200000
        else if K.AUTOBRAKE_V <= v then return end; k = K.AUTOBRAKE_V end
        inp.brake = 1 - ramp(v, 0, k) * K.CL_HI
    end
end
-- 0x419310(delta) -> 0x419290: manual shift buttons
function Car:gearDelta(delta) for _ in next, NOJIT do end
    local eng = self.engine
    local top, cur = #self.X.GEAR_RATIO - 1, eng.gear
    local t = cur + delta
    if t < 0 then t = 0 elseif t > top then t = top end
    if cur == 0 and self.automatic then return end
    if t == cur then return end                           -- vehicle vf24 false
    if not self.automatic then eng:shift(t)               -- engine vfC 0x6FFB10
    else eng:requestShift(t) end                          -- IID 0x403CA0 vf4 0x6FFD30
end

-- ComputeState 0x6EE2E0 (the fields the ported routines read)
function Car:computeState(dt) for _ in next, NOJIT do end
    local b = self.body
    local R = b.M
    local s = {}
    s.M = R; s.pos = copy3(b.pos)
    s.velW = copy3(b.vel)                                 -- +0x50
    s.vel = fv(untransform(b.vel, R))                     -- +0x40 (vfA4 in place)
    s.angW = copy3(b.w)                                   -- +0x60
    s.ang = fv(untransform(b.w, R))                       -- +0x90
    s.I = copy3(b.I)                                      -- +0xA0 = body inertia diagonal
    s.mass = f32(b.mass)                                  -- +0xAC
    s.speed = f32(sqrt(dot(s.velW, s.velW)))              -- +0xBC
    s.dt = f32(dt)                                        -- +0xC0
    s.slip = f32(s.vel[3] >= 1 and angTurns(s.vel[1], s.vel[3]) or 0)   -- +0x9C
    s.cg = fv(xform(b.com, R))                            -- +0xB0 = 0x401B50(+0x70, M)
    s.throttle = f32(clamp(self.inp.throttle, 0, 1))      -- +0x4C input vfC (+0xC0)
    s.brake = f32(clamp(self.inp.brake, 0, 1))            -- +0x5C input vf8 (+0xC4)
    s.handbrake = f32(clamp(self.inp.handbrake, 0, 1))    -- +0x7C input vf1C (+0xC8)
    s.steer = f32(clamp(self.inp.steer, -1, 1))           -- +0x8C input vf10 (+0xBC)
    s.steer2 = f32(0)                                     -- +0xDC input vf14: only writer 0x4067F0 is never called
    s.mode = self.engine.gear                             -- short +0xCC: EngineRacer +0x7C gear
    -- short +0xC8 = PVehicle +0x14C, the driver style: 0 in free roam (drift style 2 is the drift event's)
    s.gameMode = 0
    s.d0 = f32(self.engine.nosMult)                       -- +0xD0: EngineRacer +0xF4 nitrous multiplier
    s.d4 = f32(1)                                         -- +0xD4 = 1.0 (0x6EE2E0)
    s.grounded = self.wasGrounded                         -- used by 0x6DEAD0 via (+0x44)->vf4C = Racer +0xE0
    s.groundFrac = f32(trunc(self.wasGrounded) * 0.25)    -- +0x6C = (int)(+0x44)->vf4C() * 0.25
    return s
end

-- Steering 0x6EF820: player cars go through the controller 0x6EF540, others take tires STEERING * 45 * steer.
-- Racer +0x19C = angle in turns. Returns the two steered forward vectors and the Ackermann angles.
function Car:steering(s) for _ in next, NOJIT do end
    if self.player then self.steerAngle = f32(self:steerController(s))
    else
        local maxDeg = self.T.STEERING * self.K.STEER_DEG   -- +0x110
        self.steerAngle = f32(maxDeg * s.steer * self.K.INV360)   -- turns
    end
    local th = self.steerAngle * self.K.TWO_PI
    if th > self.K.PI then th = th - self.K.TWO_PI end
    local neg = th < 0
    if neg then th = -th end
    local WB, TW = self.C.WHEEL_BASE, self.C.TRACK_WIDTH[1]
    local thA = (WB * th) / (th * TW + WB)
    local R, L = th, thA
    if neg then R = -thA; L = -th end
    return { L = xform({ sin(L), 0, cos(L) }, s.M), R = xform({ sin(R), 0, cos(R) }, s.M), aL = L, aR = R }
end

-- 0x6EF540: the player's steering controller (keyboard / pad: device type 0; PORT_EXCEPTIONS 8)
function Car:steerController(s) for _ in next, NOJIT do end
    local K, sc, ST = self.K, self.sc, self.T.STEERING      -- tires +0x78
    local ang = sc.ang                                    -- Racer +0x104
    if not (ang < K.SC_180) then ang = ang - K.YA_360 end
    local res = self:steerLimit(s) * ST * s.steer
    if res <= K.SC_NEG45 then res = K.SC_NEG45
    elseif not (K.STEER_DEG >= res) then res = K.STEER_DEG end
    local x = s.steer2 * s.steer                          -- s+0xDC (0 for InputPlayer)
    if x > 0 then
        res = abs(s.steer) * s.steer2 * K.STEER_DEG + res
        if res <= K.SC_NEG70 then res = K.SC_NEG70
        elseif not (K.SC_70 >= res) then res = K.SC_70 end
    elseif x < 0 then
        res = res - res * abs(s.steer2)
    end
    local inp = curveEval(SC.A639A0, s.steer)
    local w = self:steerSlew(s) * ST * s.dt
    local lo, hi, r = ang - w, ang + w, res
    if lo < r then lo = r end                             -- 0x4010E0(res, lo, hi)
    r = hi < lo and hi or lo
    if not (abs(r) >= 0) then r = 0 end                   -- only NaN fails the test
    sc.ang = f32(r)                                       -- +0x104
    sc.inp = f32(inp)                                     -- +0x118
    -- Racer +0xDC (boost timer) > 0 would blend towards steer*60; it is 0 here (see update)
    sc.w1:record(sc.inp, self.time)                       -- +0x11C, clock 0x75CF60
    return r * K.INV360
end
-- 0x6DFDE0(s, 0): steering rate limit in degrees, Racer +0x114
function Car:steerLimit(s) for _ in next, NOJIT do end
    local K, sc, vz = self.K, self.sc, s.vel[3]           -- s+0x48
    local base = curveEval(SC.A639F0, vz)
    local f3 = 1 - ((s.throttle + 1) - (s.handbrake + s.brake) * K.HALF) * K.HALF
    base = (curveEval(SC.A63A2C, vz) * K.SC_K145 * f3 + 1) * base
    local p = curveEval(SC.A63A18, abs(sc.w1.avg)) * base
    -- vehicle vfE0 tuning record: none -> no (tune*0.2 + 1) factor. Racer +0x18C countdown: never set.
    local rl, rr = self.wheels[3].slipAng * K.YA_360, self.wheels[4].slipAng * K.YA_360   -- tire +0x114
    local m = nil
    if s.steer > 0 and rr > 0 then m = rr
    elseif s.steer < 0 and rl < 0 then m = -rl end
    if m ~= nil then
        if not (p > m) then p = m end
        if not (p < K.STEER_DEG) then p = K.STEER_DEG end
    elseif not (abs(sc.w1.avg) < K.HALF) then
        local t = sc.lim - s.dt * 0
        if not (p > t) then p = t end
    end
    if not (p < K.STEER_DEG) then p = K.STEER_DEG end
    sc.lim = f32(p)
    return p
end
-- 0x6E0090(s): steering slew from how fast the input moves (window +0x154) and speed
function Car:steerSlew(s) for _ in next, NOJIT do end
    local sc = self.sc
    local d = (s.steer - sc.inp) / s.dt
    sc.w2:record(curveEval(SC.A63A40, abs(d)), self.time)
    local a = curveEval(SC.A63A2C, s.vel[3]) * self.K.SC_180 * sc.w2.avg
    return curveEval(SC.A63A54, abs(sc.w1.avg)) * a
end

-- 0x6EFAC0(speed): tires YAW_CONTROL[] over min(|speed| / top speed, 1); top = engine vf1C 0x6E3A40
function Car:yawControl(speed) for _ in next, NOJIT do end
    local YC = self.T.YAW_CONTROL
    local n = #YC
    local top = self.engine:topSpeed()
    if not (top > 0) then return 0 end
    if n <= 1 then return n > 0 and YC[1] or 0 end
    local x = abs(speed) / top
    if not (x < 1) then x = 1 end
    local u = (n - 1) * x
    local i = trunc(u)
    local f = u - i
    local j = i + 1 < n - 1 and i + 1 or n - 1
    return (YC[j + 1] - YC[i + 1]) * f + YC[i + 1]
end
-- 0x6E0320(slip rad, e-brake input, speed, yaw control, row3.y): rear grip factor (0xAAA274 / 0xAAA278: 0)
function Car:driftCurve(slip, eb, speed, yc, pitch) for _ in next, NOJIT do end
    local K = self.K
    if K.DC_EB < eb and abs(slip) < K.DC_DEG * K.DEG2RAD then return abs(pitch) + 1 end
    local f = ((K.DC_ONE - 0) * ((speed - 0) / (K.DC_V - 0)) + 0) * abs(slip) * yc
    if K.DC_MAX < f then f = K.DC_MAX end
    return f + abs(pitch) + 1
end
-- Per-wheel grip setup 0x6F9E20 -> wheel +0xC4 brake, +0xC8 e-brake, +0xE4, +0xE8
function Car:gripSetup(s) for _ in next, NOJIT do end
    local K = self.K
    local mph = s.vel[3] * K.M2MPH                        -- s+0x48 * 2.23699
    local slip = s.slip * K.TWO_PI                        -- s+0x9C turns -> radians
    if s.handbrake < 0.5 then local v = K.HB_UP * s.dt + self.hbRamp; self.hbRamp = f32(1 < v and 1 or v)   -- Racer +0x198
    else local v = self.hbRamp - K.HB_DN * s.dt; self.hbRamp = f32(v < K.HB_MIN and K.HB_MIN or v) end
    -- Racer +0xF0 = drift amount from the previous step's yaw assist (0x6F8FA0 runs at the end)
    local drift = (1 - self.driftAmt) * self.hbRamp
    -- 0x6F9F23: + YC_BONUS (0x9E4FD4) when the player's settings byte +0x2A == 0 (game variable 0x13AD)
    local yc = self:yawControl(s.speed)
    if self.player and self.settings.b2a == 0 then yc = yc + K.YC_BONUS end
    local maxSlip, maxIdx = 0, 0                          -- [esp+0x14] / ebx
    for i = 0, 3 do for _ in next, NOJIT do end
        local W = self.wheels[i + 1]
        local driven
        if i < 2 then driven = self.X.TORQUE_SPLIT > 0 else driven = self.X.TORQUE_SPLIT < 1 end
        if s.throttle <= K.AERO_AIR or s.brake <= 0.5 or K.NOS_MPH <= abs(mph) or not driven then W.brakeIn = f32(s.brake)   -- record 0
        else W.brakeIn = f32(abs(mph) * K.INERTIA_K) end  -- brake stand: driven wheels spin
        if i < 2 then W.ebrakeIn = f32(0)
        else
            local hb = s.handbrake
            if K.SNAP_THR < hb and K.HB_SLIP < slip and mph < K.HB_MPH then hb = hb + 0.5 end
            W.ebrakeIn = f32(hb)
        end
        local g = 1
        if i > 1 then g = (self:driftCurve(slip, W.ebrakeIn, s.speed, yc, s.M[3][2]) - 1) * drift + 1 end
        -- Racer +0xDC (boost timer) is 0: no front steer factor
        W.grip = f32(g * W.grip)
        W.latScale = f32(1)                               -- +0xE4
        W.grip = f32(s.d4 * s.d0 * W.grip)                -- +0xE8 *= +0xD4 * +0xD0
        -- s+0xCE surface-type bits are never set without a world
        if W.slip > maxSlip then maxSlip = W.slip; maxIdx = i end   -- tire +0xEC
    end
    local L = self.launchSt
    if s.mode == 2 and not (s.throttle < 1) then self:launch(s.dt, mph, maxSlip, maxIdx, s.slip)   -- 1st gear, full throttle
    else L.count = 0; L.timer = f32(0); L.factor = f32(1); L.calm = f32(0) end
    -- s+0xC4 bit 0 (vehicle vf24) is false for a driven car: the grip x0.25 at 0x6FA208 does not run.
    self:yawAssist(s)                                     -- 0x6F8FA0
end

-- 0x6EF990(dT, mph, max tire slip, its wheel index, body slip turns): launch wheelspin control (the JS's notes)
function Car:launch(dt, mph, maxSlip, idx, slip) for _ in next, NOJIT do end
    local K, L = self.K, self.launchSt
    local function off() for _ in next, NOJIT do end L.count = 0; L.timer = f32(0); L.calm = f32(0); L.factor = f32(1) end
    if L.count ~= 0 then
        if mph > K.LA_MPH and abs(slip * K.TWO_PI) > K.LA_SLIP then off(); return end
        if not (maxSlip < K.LA_WS) then
            L.calm = f32(0)
            L.timer = f32(L.timer - dt)
            if not (L.timer >= 0) then L.count = L.count - 1; L.timer = f32(K.LA_T) end
            return
        end
        L.calm = f32(dt + L.calm)
        if L.calm > K.LA_ACC then off() end
        return
    end
    if not (mph < K.LA_MPH0) then return end
    if not (maxSlip > K.HALF) then return end
    local f = pairTable(LAUNCH_TBL, maxSlip)              -- 0x481AE0 on 0xA63A88
    L.factor = f32(f * K.LA_K)
    L.count = trunc((K.LA_C - f) * K.LA_N + (idx % 2))
    L.timer = f32(K.LA_T); L.calm = f32(0)
end

-- 0x6F8FA0: yaw/drift assist. State machine on Racer +0xEC with the drift amount +0xF0, a yaw damping torque, the
-- DRIFT_YAW_CONTROL steering torque and the rear-tire grip scale (tire +0x120). Drift mode needs s+0xC8 == 2.
function Car:yawAssist(s) for _ in next, NOJIT do end
    local K, T, R = self.K, self.T, s.M
    local driftMode = s.gameMode == 2
    local dbg = false                                     -- byte 0xA9E65B (masked by not driftMode)
    local thr, k38, k14, k30, k28, k2C
    if driftMode then
        thr = K.YA_V0; k38 = 10; k14 = 1; k30 = 7; k28 = -1   -- immediates 0x41200000 .. 0xBF800000
        k2C = abs(s.speed) >= K.YA_SPD and K.YA_ONE * 2 or K.YA_SPD * 2
    else
        thr = K.YA_V1; k38 = 30; k14 = 12; k30 = 8; k28 = -2; k2C = 4   -- 0x41F00000 0x41400000 0x41000000 0xC0000000 0x40800000
    end
    local st = self.driftState
    local rate = (st == 1 or st == 2) and k30 or ((st == 0 or st == 3) and k28 or 0)   -- jump table 0x6F9E10
    local f0 = rate * s.dt + self.driftAmt
    self.driftAmt = f32(f0)
    if not (f0 > 0) then st = 0; self.driftAmt = f32(0); self.driftLatch = f32(0); self.driftSpeed = f32(0)
    elseif not (f0 < 1) then
        st = 2; self.driftAmt = f32(1)
        if self.driftLatch ~= 1 then self.driftLatch = f32(1); self.driftSpeed = f32(s.speed) end
    end
    local hb = s.handbrake > K.YA_HB                      -- [esp+0x13] and [esp+0x1b]
    local vT, t14 = k38 * K.MPH2MS, k14 * K.INV360
    if st > 1 then
        if s.ang[2] * s.slip < 0 and not (abs(s.slip) > thr) and s.speed > vT and not (self.sc.w1.avg * s.slip > 0) and
           not (t14 >= abs(s.slip)) then st = 2
        elseif s.slip * s.steer * s.throttle > t14 and s.speed > vT then st = 2
        elseif abs(s.slip) * s.throttle > t14 then st = 1
        elseif not driftMode or not (abs(s.steer) >= K.YA_HB) then st = 3 end
    elseif s.speed > vT then
        local big = abs(s.slip) > t14
        if dbg then if hb then st = 1 end
        else
            if hb or big then st = 1 end
            if driftMode and hb and big then st = 1 end
        end
    end
    self.driftState = st
    if not (self.driftAmt > 0) and not driftMode then self.driftBlend = f32(0); return end
    local slipR, angY, spd, steer = s.slip * K.YA_TWOPI, s.ang[2], abs(s.speed), s.steer
    local tq = { 0, 0, 0 }
    local cs                                              -- counter-steering: steer and slip agree
    if steer * slipR > 0 then
        cs = true
        if not (self.driftBlend < 1) then self.driftBlend = f32(1)
        else self.driftBlend = f32(T.field_7db55397 * s.dt + self.driftBlend) end   -- tires +0x7C
    else cs = false; self.driftBlend = f32(0) end
    local e14 = driftMode and 1 or self.driftAmt
    if angY * slipR < 0 and self.wasGrounded >= 2 then    -- yaw rate against the slip: damp it
        local c = pairTable(YAW_TBL, abs(slipR))          -- 0x481AE0 on 0xAAACB8
        tq = scale(R[2], -(c * s.I[2] * e14 * angY * k2C))
    end
    if driftMode then error("0x6F8FA0 drift-mode branches are not ported (s+0xC8 == 2)") end   -- PORT_EXCEPTIONS 9
    local DYC = T.DRIFT_YAW_CONTROL or {}
    local n = #DYC
    local idx = trunc(n * abs(s.slip))
    local val = idx < n and DYC[idx + 1] or 0             -- past the end: 0x678410 zero block
    local e24 = 1                                         -- tires +0x84 only with drift mode / 0xA9E65B
    local g = (val * s.I[2] * e14 * steer) / ((1 - self.driftBlend) * e24 + self.driftBlend)
    if s.mode ~= 0 and (spd > k38 or not (s.throttle <= K.YA_EPS)) then tq = add(tq, scale(R[2], g)) end
    self.body:addTorque(tq)                               -- (+0xCC) vf94 0x6E88D0
    local s0 = cs and abs(steer) or 0
    local x = (abs(angY) * e14 + abs(slipR)) * K.HALF + s0 * K.YA_STEER4
    for i = 1, 4 do for _ in next, NOJIT do end self.wheels[i].D124 = f32(0) end
    local grip = curveEval(CURVE_A90, x)                  -- 0x6A1900 on 0xA63A90
    self.wheels[3].C120 = f32(grip); self.wheels[4].C120 = f32(grip)
end

-- 0x6E03B0: differential. Open split (bias, 1 - bias) unless both sides grounded, not locked and diff > 0.
function Car:diffSplit(wL, wR, gL, gR, bias, diff, locked) for _ in next, NOJIT do end
    if gL and gR and not locked and diff > 0 then
        local f2 = 1 - bias
        local m = wR * bias + f2 * wL
        if m < 0 then m = -m end
        local oL, oR
        if m <= self.K.EPS6 then oL = bias; oR = f2
        else
            local inv, k = 1 / m, 1 - diff
            oL = k * bias + abs(wR * bias) * inv * diff
            oR = k * f2 + abs(f2 * wL) * inv * diff
        end
        return clamp(oL, 0, 1), clamp(oR, 0, 1)           -- 0x402290
    end
    return bias, 1 - bias
end

-- Drive 0x6E04E0: engine torque through the centre and axle differentials into tire +0xDC, with the launch modes
-- (Racer +0xF4 bits) and the lateral-slip assist scaling torque and grip +0xE8.
function Car:drive(s) for _ in next, NOJIT do end
    local K, X, W = self.K, self.X, self.wheels
    local Tq = self.engine.driveTorque                    -- (+0xD4) vf20 = engine 0x6F11D0
    if Tq == 0 then return end
    local D = X.DIFFERENTIAL or {}
    local cd = #D > 2 and D[3] or 0                       -- transmission +0x3C (count > 2)
    local split0, split1
    if cd > 0 then
        -- centre diff: front/rear wheel speed sums, an axle counts as grounded if either wheel is
        split0, split1 = self:diffSplit(W[1].w + W[2].w, W[3].w + W[4].w, W[1].comp > 0 or W[2].comp > 0,
            W[3].comp > 0 or W[4].comp > 0, X.TORQUE_SPLIT, cd, false)
    else split0, split1 = X.TORQUE_SPLIT, 1 - X.TORQUE_SPLIT end
    local L = self.launchSt
    for a = 0, 1 do for _ in next, NOJIT do end
        local sp = a == 0 and split0 or split1
        local t = Tq * sp
        if abs(t) > K.EPS6 then
            local wl, wr = W[2 * a + 1], W[2 * a + 2]
            local bias, tqL, tqR, gripL, gripR, locked = K.HALF, 1, 1, 1, 1, false
            local diff = a < #D and D[a + 1] or 0          -- transmission +0x34 + 4a
            local slipAvg = wl.slip * sp * K.HALF + wr.slip * sp * K.HALF   -- tire +0xEC
            local latAvg = wl.vLat * sp * K.HALF + wr.vLat * sp * K.HALF    -- tire +0x130
            if L.count % 2 == 1 then
                locked = true; gripL = 2; bias = L.factor * K.HALF; gripR = L.factor + L.factor
            elseif floor(L.count / 2) % 2 == 1 then
                locked = true; gripR = 2; bias = 1 - L.factor * K.HALF; gripL = L.factor + L.factor
            else
                local v = latAvg - s.vel[1]               -- s+0x40
                if v * s.steer > 0 and slipAvg * t > 0 then
                    local x = slipAvg - s.vel[3]          -- s+0x48
                    local r1 = ramp(x, 1, 20)             -- 0x401FB0
                    if r1 > 0 then
                        local deg = angTurns(v, abs(x)) * K.YA_360   -- 0x6BF460
                        local r2 = ramp(abs(deg * s.steer), 1, 16) * r1
                        if r2 > 0 then
                            if v > 0 then tqR = 1 - r2; tqL = 1 - K.HALF * r2; gripL = r2 + 1
                            else tqL = 1 - r2; tqR = 1 - K.HALF * r2; gripR = r2 + 1 end
                        end
                    end
                end
            end
            local oL, oR = self:diffSplit(wl.w, wr.w, wl.comp > 0, wr.comp > 0, bias, diff, locked)
            if wl.comp > 0 then
                if not wl.locked then wl.Tdrive = f32(oL * tqL * t + wl.Tdrive) end
                wl.grip = f32(gripL * wl.grip)
            end
            if wr.comp > 0 then
                if not wr.locked then wr.Tdrive = f32(oR * tqR * t + wr.Tdrive) end
                wr.grip = f32(gripR * wr.grip)
            end
        end
    end
end

-- Wheel forces 0x6FA390
function Car:wheelForces(s, steer) for _ in next, NOJIT do end
    local K, C, b, R, dT, m = self.K, self.C, self.body, s.M, s.dt, s.mass
    local x = 0   -- tuning record (+0x40)->vfE0()+0xC: no tuning -> 0
    local rideH = { C.RIDE_HEIGHT[1] * K.IN2M + x * K.IN2M, C.RIDE_HEIGHT[2] * K.IN2M + x * K.IN2M }
    local travel = { C.TRAVEL[1] * K.IN2M, C.TRAVEL[2] * K.IN2M }
    local springK = { C.SPRING_STIFFNESS[1] * K.LBIN2NM, C.SPRING_STIFFNESS[2] * K.LBIN2NM }
    local prog = C.SPRING_PROGRESSION
    local extK = { C.SHOCK_EXT_STIFFNESS[1] * K.LBIN2NM, C.SHOCK_EXT_STIFFNESS[2] * K.LBIN2NM }
    local cmpK = { C.SHOCK_STIFFNESS[1] * K.LBIN2NM, C.SHOCK_STIFFNESS[2] * K.LBIN2NM }
    local valving = { C.SHOCK_VALVING[1] * K.IN2M, C.SHOCK_VALVING[2] * K.IN2M }
    local digr = { 1 - C.SHOCK_DIGRESSION[1], 1 - C.SHOCK_DIGRESSION[2] }
    local W = self.wheels
    local sway0 = (W[1].comp - W[2].comp) * C.SWAYBAR_STIFFNESS[1] * K.LBIN2NM
    local sway2 = (W[3].comp - W[4].comp) * C.SWAYBAR_STIFFNESS[2] * K.LBIN2NM
    local sway = { sway0, -sway0, sway2, -sway2 }
    local fdir = { steer.L, steer.R, R[3], R[3] }
    local maxDelta, count, any = 0, 0, false
    for i = 1, 4 do for _ in next, NOJIT do end
        local w = W[i]
        local a = w.axle + 1
        -- 0x6C73A0: hub world position and velocity, ground query
        local r = xform(w.loc, R)
        w.hub = fv(add(s.pos, r))
        w.vel = fv(add(cross(s.angW, sub(r, s.cg)), s.velW))
        local g = self.ground:query(w.hub)                -- 0x6C73A0 queries at the hub W+0x4C
        w.n = g.n; w.dist = f32(g.d)
        local n, f = w.n, fdir[i]
        local lat = normalize(cross(n, f))
        local up = dot(n, R[2])
        up = up < 1 and (up < 0 and 0 or up) or 1
        local comp = up * rideH[a] + w.dist
        if w.comp == 0 then maxDelta = max(maxDelta, comp - travel[a]) end
        if comp <= 0 then comp = 0 end
        if travel[a] < comp then
            maxDelta = max(maxDelta, comp - travel[a])
            comp = travel[a]
            w.bottomT = f32(self.time)                    -- +0x110 = clock (0x75CF60)
        end
        if comp <= 0 or up <= K.UPNESS_MIN then
            w.force = fv({ 0, 0, 0 })
            w:updateFree(self, dT)                        -- 0x6DF760
        else
            count = count + 1
            local v = (comp - w.comp) * (1 / dT)
            local spring = (comp * prog[a] + 1) * springK[a] * comp
            if 1e-6 < valving[a] and digr[a] < 1 then
                local av = abs(v)
                -- 0x6FAA2D: _CIpow(|v|/valving, 1 - SHOCK_DIGRESSION) * valving
                if valving[a] < av then
                    local p = (av / valving[a]) ^ digr[a] * valving[a]
                    v = v <= 0 and -p or p
                end
            end
            local damp = (v <= 0 and extK[a] or cmpK[a]) * v
            if m * C.SHOCK_BLOWOUT * K.G < damp then damp = 0 end
            local F = damp + sway[i] + spring
            if F <= 0 then F = 0 end
            local Fvec = scale(R[2], F)
            local u = cross(f, n)                         -- afStack_94: -(n x f)
            local bvec = cross(u, f)
            local camber = dot(bvec, n) * 4 - 3           -- 0x9C2A3C, 0x9E4F24
            if camber <= 0.3 then camber = 0.3 end        -- 0x9C77B0
            local vLat, vFwd = dot(lat, w.vel), dot(f, w.vel)
            local Ft = w:updateLoaded(self, vLat, vFwd, s.speed, F * camber, dT, s)
            local lim = m * 0.25 * (1 / dT) * vLat        -- 0x9C2D68
            if lim < 0 then lim = -lim end
            if lim < Ft then Ft = lim end
            if Ft < -lim then Ft = -lim end
            local longDir = normalize(cross(lat, n))
            w.force = fv(add(add(scale(longDir, w.Flong), scale(lat, Ft)), Fvec))
            any = true
        end
        w.airTime = f32(comp == 0 and w.airTime + dT or 0)   -- +0x68
        w.comp = f32(comp > 0 and comp or 0)              -- +0x78
    end
    if any then
        local Fs, Ts = { 0, 0, 0 }, { 0, 0, 0 }
        for i = 1, 4 do for _ in next, NOJIT do end
            local w = W[i]
            local a = w.axle + 1
            local lp = { w.loc[1], w.loc[2] + w.comp - rideH[a], w.loc[3] }
            w.hub = fv(add(xform(lp, R), s.pos))          -- +0x4C
            local arm = sub(sub(w.hub, s.cg), s.pos)
            Ts = add(Ts, cross(arm, w.force))
            Fs = add(Fs, w.force)
        end
        local tx = dot(Ts, R[1])
        local ty, tz = dot(Ts, R[2]), dot(Ts, R[3])
        local kx = tx <= 0 and C.field_ce3466a8 or C.field_88d8bb98   -- chassis +0x7C / +0x6C
        local dx = tx * kx - tx
        local dy = ty * self.T.YAW_SPEED - ty             -- tires +0x88
        local dz = tz * C.field_3ce2e0d5 - tz             -- chassis +0x54
        Ts = add(Ts, add(add(scale(R[1], dx), scale(R[2], dy)), scale(R[3], dz)))
        b:addForceAndTorque(Fs, Ts)                       -- vf84
    end
    if maxDelta > 0 then
        for i = 1, 4 do for _ in next, NOJIT do end local w = W[i]; w.hub[2] = f32(w.hub[2] + maxDelta) end
        b:modifyY(maxDelta)                               -- vf7C
    end
    if count ~= 0 and self.wasGrounded == 0 then
        local la = { s.ang[1], s.ang[2] * 0.5, s.ang[3] * 0.5 }   -- 0x9C2888
        b:setAngularVelocity(xform(la, R))                -- vf64
    end
    self.wasGrounded = count
end

-- 0x6DEAD0(dBias, dRide): set the body's centre of mass (body +0xE4 via (+0x50)->vf38)
function Car:setCOM(dBias, dRide) for _ in next, NOJIT do end
    local C, K = self.C, self.K
    local fa, rear = C.FRONT_AXLE, C.FRONT_AXLE - C.WHEEL_BASE
    local dimsY = self.dims[2]                            -- rb vf48 -> body +0x94 .y
    local t = self.wasGrounded == 0 and 0.5 or (dBias + C.FRONT_WEIGHT_BIAS) * 0.01
    local z = (fa - rear) * t + rear
    local rc, x2 = C.ROLL_CENTER * K.IN2M, dRide * K.IN2M
    local a, b = C.RIDE_HEIGHT[2] * K.IN2M + x2, C.RIDE_HEIGHT[1] * K.IN2M + x2
    local m = b > a and b or a
    self.body.com = fv({ 0, rc - (m + dimsY), z })
end

-- Racer update 0x703A70 (traced order; untraced steps are listed in the JS and skipped)
function Car:update(dt) for _ in next, NOJIT do end
    -- PVehicle task 0x6D0A80 -> vfC 0x6D4540 -> 0x6C0A60: body-frame velocity, +0x130 slip, +0x124 speed
    do for _ in next, NOJIT do end
        local vb = untransform(self.body.vel, self.body.M)
        self.pvSlip = f32(angTurns(vb[1], abs(vb[3])))
        self.pvSpeed = f32(self:speedAbs())
        self.pvSpeedFwd = f32(self:speedFwd())             -- +0x120, vehicle vfA4
    end
    -- step 2: 0x6DEAD0(0, tuning ride height x) - no tuning record -> x = 0
    self:setCOM(0, 0)
    local s = self:computeState(dt)
    -- step 6/7: per-wheel reset 0x6DF3F0(A, b, c, d)
    local A = s.gameMode == 0 and 1.5 or ramp(s.speed, 10, 71) + 0.5
    local bb = (curveEval(CURVE_E4, ramp(s.speed, 0, 37.9975)) * 1.2 + 0) ~= 0 and 1 or 0   -- 0x6DE890
    local c = curveEval(CURVE_D0, ramp(s.speed, 0, 37.9975)) * 1.1                          -- 0x6DE920
    if s.mode == 0 then c = 2 end
    local d = 0.85 * 0 + 0.15
    for i = 1, 4 do for _ in next, NOJIT do end self.wheels[i]:reset(A, bb, c, d) end
    -- step 8: aero 0x6DEBB0 (boost timer +0xDC is 0 here)
    self:aero(s, 1 - 0.75 * 0, 1.0)
    -- EngineRacer behaviour (reads the previous step's wheel state; its drive torque feeds 0x6E04E0 below)
    self.engine:update(dt)
    local steer = self:steering(s)
    -- Racer +0x108 / +0x10C: the Ackermann angles (radians) stored by 0x6EF820 (0x6EF970), read by the draw
    self.ackL = f32(steer.aL); self.ackR = f32(steer.aR)
    self:gripSetup(s)
    self:drive(s)
    self:wheelForces(s, steer)
    for i = 1, 4 do for _ in next, NOJIT do end
        local w = self.wheels[i]
        w.timer = f32((w.timer > 0 and dt < w.timer) and w.timer - dt or 0)   -- 0x6C1A90
    end
    self:airAssist(s)                                     -- 0x6F7C70
    self:restRule(s)                                      -- 0x6EDFF0
    self.out.state = s
    -- InputPlayer runs after the Racer (behaviour order of 0x6D9BB0), so the Racer and engine read last step's input
    self:inputUpdate()
end

-- 0x6F7C70: extra gravity in long jumps, spin damping, and the in-air upright torque (plane = body +0xC4)
function Car:airAssist(s) for _ in next, NOJIT do end
    local K, R, b, P = self.K, s.M, self.body, self.bodyPlane
    local n = self.wasGrounded                            -- wheel iface vf4C
    local pn, hgt = P.n, -P.d                             -- fVar1 = -plane.w: height above ground
    local up = dot(pn, R[2])
    local F, T = { 0, 0, 0 }, { 0, 0, 0 }
    local any, late = false, false
    if n == 0 then
        self.airTime = f32(self.airTime + s.dt)           -- Racer +0x78
        self.airMax = f32(self.airMax <= hgt and hgt or self.airMax)   -- Racer +0x7C
        local k = K.AIR_G                                 -- 0x9E4F24 = 3
        if 1 < self.airTime and K.AIR_UP < up and K.AIR_H0 < self.airMax and s.velW[2] < 0 and hgt < K.AIR_H1 then
            k = ramp(s.speed, 0, 20) * (1 - ramp(hgt, 0, 6)) * K.AIR_K + K.AIR_G
        end
        any = true
        F[2] = F[2] + -(k * s.mass)
        late = true
    else
        self.airTime = f32(0); self.airMax = f32(0)
        late = n < 2
    end
    -- LAB_006F7E12: spin damping when upright and not in contact (V+0x5C = 0 in the port)
    if late and K.AERO_AIR < R[2][2] then
        local a = ramp(s.speed, 0, 5)
        local tq = curvePairs(AIR_TBL, sqrt(dot(s.ang, s.ang)), K.PAIR_EPS)   -- 0x6A1CE0 on 0xAAAD38
        local I = b.I
        local k = -(tq * a)
        local v = { s.ang[1] * I[1] * k, 0, s.ang[3] * I[3] * k }
        local wv = xform(v, R)
        T[1] = T[1] + wv[1]; T[2] = T[2] + wv[2]; T[3] = T[3] + wv[3]
        any = true
    end
    if n == 0 and K.AIR_NY < pn[2] and K.CL_LO < R[2][2] and K.AERO_AIR < up and K.EPS6 < hgt then
        local A, B = ramp(hgt, 0, 15), ramp(s.speed, 0, 5)
        local c1 = normalize(cross(R[1], pn))
        local d = dot(c1, R[3])
        if d < K.AIR_DOT then
            local ax = normalize(cross(c1, R[3]))
            local k = (1 - d * d) * b.I[1] * B * (1 - A) * K.AIR_K
            T[1] = T[1] + ax[1] * k; T[2] = T[2] + ax[2] * k; T[3] = T[3] + ax[3] * k
            any = true
        end
        local c2 = normalize(cross(pn, R[3]))
        d = dot(c2, R[1])
        if d < K.AIR_DOT then
            local ax = normalize(cross(c2, R[1]))
            local k = (d - 1) * s.mass * B * (1 - A) * K.IND_SLEW   -- 0x9E5134 = 20
            T[1] = T[1] + ax[1] * k; T[2] = T[2] + ax[2] * k; T[3] = T[3] + ax[3] * k
            b:addForceAndTorque(F, T)
            return
        end
    end
    if any then b:addForceAndTorque(F, T) end             -- rb vf84
end

-- 0x6EDFF0: hold the car still at rest. Returns 0/1/2 like the game.
function Car:restRule(s) for _ in next, NOJIT do end
    local b = self.body
    local angLen = sqrt(dot(s.angW, s.angW))
    if s.speed < 0.5 then                                 -- 0x9C2888
        -- V flags & 0xC (collision iface vf40 0x6C6E10) are never set in the port
        if self.wasGrounded == 4 and 0 < s.handbrake + s.brake and s.throttle == 0 and angLen < 0.25 then
            b:damp(1e-6 <= s.speed and 1 - s.speed or 1)
            for i = 1, 4 do for _ in next, NOJIT do end self.wheels[i].w = f32(0) end -- wheel iface vf54(i, 0)
            return 1
        end
    end
    if s.speed < 1 and angLen < 0.25 and not (s.throttle > 0) then
        local v, w = copy3(s.vel), copy3(s.ang)
        local F, T = untransform(b.F, s.M), untransform(b.T, s.M)   -- rb vfA4(.., 0)
        v[1] = v[1] * s.speed; w[2] = w[2] * s.speed
        local k = 1 - s.speed
        local dF, dTq = { -(F[1] * k), F[2], F[3] }, { T[1], -(T[2] * k), T[3] }
        -- the game adds the whole modified F and T back (vf84), doubling the y/z force and x/z torque
        b:addForceAndTorque(xform(dF, s.M), xform(dTq, s.M))
        b:setLinearVelocity(xform(v, s.M))                -- vf60
        b:setAngularVelocity(xform(w, s.M))               -- vf64
        return 2
    end
    return 0
end

-- 0x6DEBB0(s, drag = 1 - 0.75*boost, down = 1, FL+0x74, RL+0x74, record 0)
function Car:aero(s, dragK, downK) for _ in next, NOJIT do end
    local C, K, b, R = self.C, self.K, self.body, s.M
    local function xf4(p) for _ in next, NOJIT do end return add(xform(p, R), s.pos) end   -- 0x4D9BA0 (rotate + translate)
    local com = b.com                                     -- s+0x70: (+0x50)->vf3C, body COM
    if dragK > 0 then
        local nt = 1 - s.throttle
        local f = -(((K.AERO_K - 1) * nt + 1) * C.DRAG_COEFFICIENT * s.speed * dragK)
        local p = copy3(com)
        if 0.5 <= s.groundFrac then p[2] = nt * K.AERO_DY + p[2] end
        b:addForceAtPoint(scale(s.velW, f), xf4(p))        -- vf88
    end
    if downK > 0 then
        local up = R[2][2] <= 0 and 0 or R[2][2]          -- s+0x14
        if 0.5 <= s.groundFrac then up = 1 end
        local d = R[3]
        if s.speed > K.AERO_VMIN then d = scale(s.velW, 1 / s.speed) end
        local c = dot(d, R[3])
        if c <= 0 then c = 0 end
        local pw = c ^ K.AERO_POW                         -- _CIpow(c, 0.5) at 0x6DED8F
        local k = K.AERO_MIN <= pw and pw or K.AERO_MIN
        local F = s.speed * C.AERO_COEFFICIENT * K.AERO_DF * k * up * downK   -- 0x6C2700
        if s.groundFrac == 0 then F = F * K.AERO_AIR end
        if F > 0 then
            local p = copy3(com)
            if s.groundFrac ~= 0 then
                local zf, zr = self.wheels[1].loc[3], self.wheels[3].loc[3]
                p[3] = (zf - zr) * C.AERO_CG * 0.01 + zr  -- 0x9C2938
            end
            b:addForceAtPoint(xform({ 0, -F, 0 }, R), xf4(p))
        end
    end
end
M.Car = Car

-- ------------------------------------------------------------------ the sim (fixed 1/60, SPEC 9)
local Sim = {}
Sim.__index = Sim
function Sim.new(data, opts) for _ in next, NOJIT do end
    local sim = setmetatable({}, Sim)
    local X = data.exe
    CURVE_E4 = X.curve_e4; CURVE_D0 = X.curve_d0; AIR_TBL = X.air_tbl
    YAW_TBL = X.yaw_tbl; LAUNCH_TBL = X.launch_tbl; CURVE_A90 = X.curve_a90; SC = X.steer_curves
    sim.car = Car.new(data, opts)
    sim.acc = f32(0)
    sim.time = f32(0)
    sim.dt = X.consts.DT
    sim.stepAdd = X.consts.STEP_ADD
    sim.sumScaled = f32(0); sim.sumReal = f32(0)
    return sim
end
-- 0x761150: accumulate the frame time [0xA99A5C] (FrameTimer), whole 1/60 steps, at most 8 (then drop the backlog)
function Sim:advance(realDt) for _ in next, NOJIT do end
    self.acc = f32(self.acc + realDt)
    -- this frame's sums (0x67E280 runs the world body / conns / camera only when > 0): cleared before the early return
    self.sumScaled = f32(0); self.sumReal = f32(0)
    if self.acc < self.dt then return 0 end
    local n = max(1, trunc(self.acc / self.dt))
    self.acc = f32(max(0, self.acc - n * self.dt))
    if n > 8 then n = 8; self.acc = f32(0) end
    -- the frame task's sums (0x672EB0 per sub-step): +0x10 += time scale (1.0) x [0x9EBB6C], +0x14 += [0x9DB360]
    self.sumScaled = f32(0); self.sumReal = f32(0)
    for _ = 1, n do for _ in next, NOJIT do end
        self:step()
        if self.onStep then self.onStep(self.dt) end      -- onStep: port hook (render light task)
        self.sumScaled = f32(self.dt + self.sumScaled)
        self.sumReal = f32(self.sumReal + self.stepAdd)
    end
    return n
end
function Sim:step() for _ in next, NOJIT do end
    local c = self.car
    c.time = f32(self.time)
    c:update(self.dt)                                     -- behaviours (order: behaviours -> integrate, SPEC 9 [P])
    if self.beforeIntegrate then self.beforeIntegrate(c, self.dt) end -- chip hook (body vs Source's world); nil in the port's tests
    c.body:integrate(self.dt)                             -- world step 0x70AD30 -> vf2C
    if self.afterIntegrate then self.afterIntegrate(c, self.dt) end   -- chip hook (body vs Source's world); nil in the port's tests
    c.bodyPlane = c.ground:query(c.body.pos)              -- body vf30 0x70BD10 -> 0x817090(V.pos) into body +0xC4
    self.time = f32(self.time + self.dt)
end
M.Sim = Sim

-- ------------------------------------------------------------------ frame timer 0x6B4CB0 (SPEC 9)
-- The main loop passes the platform clock's elapsed seconds; the result [0xA99A5C] feeds the sim scheduler
-- 0x761150 and the render's blink clock 0x7AD1A0 (the JS's notes: no fixed 1/15 s, no replay ticks, cap 4.0).
local FrameTimer = {}
FrameTimer.__index = FrameTimer
function FrameTimer.new(consts) for _ in next, NOJIT do end return setmetatable({ c = consts, carry = f32(0), ticks = 0, dt = f32(0) }, FrameTimer) end
function FrameTimer:tick(real) for _ in next, NOJIT do end
    local c = self.c
    local e = f32(self.carry + f32(real))
    local cap = f32(c.TM_CAPN * (c.TM_FLAG and c.TM_FLAG ~= 0 and c.TM_K60 or c.TM_K50))
    if not (e < cap) then e = cap end
    local ticks = trunc(f32(f32(e * c.TM_3600) + c.TM_HALF))
    local t4000 = trunc(f32(f32(ticks * c.TM_K4000) + c.TM_HALF))
    self.carry = f32(e - f32(t4000 * c.TM_CARRY))          -- [0xA996EC]
    self.ticks = ticks                                    -- [0xA996E4]
    self.dt = f32(ticks * c.TM_TICK)                      -- [0xA99A5C]
    return self.dt
end
M.FrameTimer = FrameTimer

-- ------------------------------------------------------------------ performance parts and tuning (SPEC 17)
-- The physics never sees a tuning record (vehicle vfE0 = 0x6C0C10 returns 0). Parts and sliders change the car's
-- component collections once, when the vehicle is created: factory 0x6DAA80 -> 0x7B2FD0 -> 0x6CD770(pvehicle,
-- record+0xF8), 7 pairs {level, tune} by part type (table 0xA63270). Field values: scalars, vec2 = {x, y}, arrays.
local function deepCopy(v) for _ in next, NOJIT do end
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do for _ in next, NOJIT do end o[k] = deepCopy(x) end
    return o
end
local function elemAt(meta, v, i) for _ in next, NOJIT do end                         -- 0x464110 -> 0x462B60 (i >= count -> nil); i 0-based
    if v == nil then return nil end
    if meta.array then if i < #v then return v[i + 1] end return nil end
    if i == 0 then return v end
    return nil
end
local function countOf(meta, v) for _ in next, NOJIT do end
    if v == nil then return 0 end
    if meta.array then return #v end
    return 1                                              -- 0x4640F0 -> 0x462C20 (non-array: 1)
end
local function lerpVal(meta, a, b, t) for _ in next, NOJIT do end
    -- 0x6CAED0 f32 / 0x6C7F80 vec2: fstp((1 - t)*A + B*t); a missing element reads 0
    local function one(x, y) for _ in next, NOJIT do end return f32((1 - t) * (x == nil and 0 or x) + (y == nil and 0 or y) * t) end
    if meta.type == "vec2" then return { one(a and a[1], b and b[1]), one(a and a[2], b and b[2]) } end
    return one(a, b)
end
-- 0x6CCD60(A, B, t): t >= 1 -> B; t <= 0 -> A; else a copy of A with every key of B blended (the JS's notes)
local function blend(typ, A, B, t) for _ in next, NOJIT do end
    if not (t < 1) then return deepCopy(B.attrs) end
    if not (t > 0) then return deepCopy(A.attrs) end
    local out = deepCopy(A.attrs)
    local keys = {}
    for _, k in ipairs(B.own) do for _ in next, NOJIT do end keys[#keys + 1] = k end
    for k, meta in pairs(typ.fields) do for _ in next, NOJIT do end if meta.layout then keys[#keys + 1] = k end end
    for _, k in ipairs(keys) do for _ in next, NOJIT do end
        local meta, a, b = typ.fields[k], A.attrs[k], B.attrs[k]
        if a ~= nil and b ~= nil then                     -- a missing attribute has type 0 (0x465B40)
            local n = max(countOf(meta, a), countOf(meta, b))
            if n ~= 0 then
                if not meta.array then out[k] = lerpVal(meta, a, b, t)
                else
                    local mm = meta.layout and #a or n
                    local r = {}
                    for i = 0, mm - 1 do for _ in next, NOJIT do end r[i + 1] = lerpVal(meta, elemAt(meta, a, i), elemAt(meta, b, i), t) end
                    out[k] = r
                end
            end
        end
    end
    return out
end
-- 0x6C2320: t = sum_k trit[(code >> 2k) & 3] * W[k], W = 0x9E3920 (0.55, 0.30, 0.15); trits 0, -1, +1, 0
local function tuneValue(up, code) for _ in next, NOJIT do end
    local s = 0
    for k = 0, 2 do for _ in next, NOJIT do end s = s + up.tune_trits[floor(code / 4 ^ k) % 4 + 1] * up.tune_weights[k + 1] end
    return s
end
-- 0x6CCB00: sign picks collection 0xB4DA7427 (t > 0) / 0xD18DB0F4 (t < 0) / default (t == 0, no specs);
-- each spec {field, k1, k2}: f32 v*(1 + |t|*k1) (0x6CADD0), vec2 y uses k2 (0x6C8070). |t| is stored f32.
local function applyTune(typ, attrs, up, code) for _ in next, NOJIT do end
    if code == 0 then return end
    local t = tuneValue(up, code)
    local specs = t < 0 and typ.tune.neg or (t > 0 and typ.tune.pos or {})
    local at = f32(abs(t))
    for _, sp in ipairs(specs) do for _ in next, NOJIT do end
        local k, k1, k2 = sp[1], sp[2], sp[3]
        local meta, v = typ.fields[k], attrs[k]
        if v ~= nil then
            local function one(x, kk) for _ in next, NOJIT do end return f32((1 + at * kk) * x) end
            local function mod(x) for _ in next, NOJIT do end if meta.type == "vec2" then return { one(x[1], k1), one(x[2], k2) } end return one(x, k1) end
            if meta.array then
                local r = {}
                for i, x in ipairs(v) do for _ in next, NOJIT do end r[i] = mod(x) end
                attrs[k] = r
            else attrs[k] = mod(v) end
        end
    end
end
-- 0x6CD770 + 0x6CD3E0. pairs[part type] = {level, tune code} (part types 0..6 as keys). Returns a copy of data whose
-- attrs hold the installed components; errors where the game refuses (the factory then does not create the vehicle).
local function applyPerformance(data, prs) for _ in next, NOJIT do end
    local up = data.upgrades
    local out = {}
    for k, v in pairs(data) do for _ in next, NOJIT do end out[k] = v end
    out.attrs = {}
    for k, v in pairs(data.attrs) do for _ in next, NOJIT do end out.attrs[k] = v end
    for _, typ in ipairs(up.types) do for _ in next, NOJIT do end
        local p = prs[typ.type] or { 0, 0 }
        local level, code = p[1], p[2]
        -- 0x6CD250 pre-check: installed pair {0,0} with max != 0 needs a RefSpec count > 1
        if typ.max ~= 0 and #typ.elements <= 1 then error(typ.name .. ": 0x6CD250 fails (one RefSpec)") end
        if not (level == 0 and code == 0) then            -- 0x6CD811: zero pairs are skipped
            if level > typ.max then error(typ.name .. ": level > max (0x6CD836)") end
            if typ.max <= 0 then error(typ.name .. ": no upgrades (0x6CD462)") end
            local t = f32(level / typ.max)                -- 0x6CD83C fild / fidiv / fstp
            if t > 1 then error(typ.name .. ": t > 1") end
            local R = typ.elements
            if #R < 2 then error(typ.name .. ": RefSpec count < 2 (0x6CD507)") end
            local lo, hi = 1, 2
            if #R == 3 and t > 0 then lo = 2; hi = 3 end  -- 0x6CD516
            local A, B = R[lo], R[hi]
            -- 0x467370 has no 'default' fallback: a missing collection gives a null instance
            if (t >= 1 and B.missing) or (t <= 0 and A.missing) then error(typ.name .. ": stage collection missing (0x6CD5A9)") end
            if t > 0 and t < 1 and (A.missing or B.missing) then error(typ.name .. ": stage collection missing (game crashes in 0x6CCD60)") end
            local attrs = blend(typ, A, B, t)
            applyTune(typ, attrs, up, code)
            out.attrs[typ.name] = attrs                   -- 0x6CB030: the RefSpec becomes [R']
        end
    end
    return out
end
M.applyPerformance, M.tuneValue = applyPerformance, tuneValue

-- ------------------------------------------------------------------ data preparation
-- The car JSON as decoded (arrays 1-based): the atan table gets a 0-based copy for batan2's integer indexing.
-- Run once per decoded car file; the camera module keeps its own reference to the same table.
function M.prepare(data) for _ in next, NOJIT do end
    local X = data.exe
    if not X.atan0 then
        local t = {}
        for i, v in ipairs(X.atan) do for _ in next, NOJIT do end t[i - 1] = v end
        X.atan0 = t
    end
    return data
end

return M
