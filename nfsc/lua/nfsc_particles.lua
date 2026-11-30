--@name NFSC particles
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Car particle effects (SPEC 29): port of web/nfsc_particles.js (the emitter system, manager 0xB4BE70, from the
-- disassembly; see that file for the record layouts) plus the chip's draw of it (index.html drawParticles):
-- materials only (PORT_EXCEPTIONS 21). Matrices are 16-entry row-major arrays, 1-based (JS M[12] = M[13] here).
-- Draw: sprites as camera billboards turned by the particle angle, texture x min(2 x vertex colour, 1) (vertex colour
-- capped at 2x as the flares do), SRCALPHA / INVSRCALPHA (texture-page flag 0) then SRCALPHA / ONE (flag 1); contrail
-- strips with their texture's blend word, texture x colour. One dynamic mesh per buffer (mesh.generate, quads).
-- DEVIATION: game metres -> Source units by the caller's worldOf; no 0.65 screen-size cap (as the page).
local U = require("nfsc_util.lua")
local CAM = require("nfsc_camera.lua")
local f32, trunc = U.f32, U.trunc
local band, bor, bxor, bnot, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.bnot, bit.lshift, bit.rshift
local sqrt, min, floor = math.sqrt, math.min, math.floor
local sin16, cos16 = CAM.sin16, CAM.cos16

local X = {}
local K_SEED = 0x1D872B41
local function u32(x) for _ in next, NOJIT do end return x % 4294967296 end
local function ftol(x) for _ in next, NOJIT do end                                     -- _ftol 0x87EAC0
    if x > -2147483649 and x < 2147483648 then return trunc(x) end
    return -2147483648
end
local function u16(x) for _ in next, NOJIT do end return band(x, 0xffff) end
local function hex8(u) for _ in next, NOJIT do end return string.format("%08x", u32(u)) end

-- bRandom (see the JS): seed' = t ^ (t << 27) ^ c, c = seed ^ K, t = c ^ (c >> 5); returns the old seed
local function step(seed) for _ in next, NOJIT do end
    local s = seed.s
    local c = bxor(s, K_SEED)
    local t = bxor(c, rshift(c, 5))
    seed.s = u32(bxor(bxor(t, lshift(t, 27)), c))
    return s
end
local function rand(range, seed) for _ in next, NOJIT do end return (step(seed) % 0x7FFFFFFF) * range * 4.656612873077393e-10 end
local function randInt(n, seed) for _ in next, NOJIT do end if n == 0 then return 0 end return step(seed) % n end   -- 0x46DAA0
X.rand, X.randInt = rand, randInt

local function ident() for _ in next, NOJIT do end return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
local function mmul(A, B) for _ in next, NOJIT do end                                  -- 0x70E040 a x b (rows)
    local o = {}
    for i = 0, 3 do for _ in next, NOJIT do end
        local a0, a1, a2, a3 = A[4 * i + 1], A[4 * i + 2], A[4 * i + 3], A[4 * i + 4]
        for j = 1, 4 do for _ in next, NOJIT do end o[4 * i + j] = f32(a0 * B[j] + a1 * B[4 + j] + a2 * B[8 + j] + a3 * B[12 + j]) end
    end
    return o
end
local function vmul(M, v) for _ in next, NOJIT do end                                  -- 0x70E060 row vector x M
    local o = {}
    for j = 1, 4 do for _ in next, NOJIT do end o[j] = f32(v[1] * M[j] + v[2] * M[4 + j] + v[3] * M[8 + j] + v[4] * M[12 + j]) end
    return o
end
local function rotX(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[6] = c; m[7] = s; m[10] = -s; m[11] = c; return m end
local function rotY(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[3] = -s; m[9] = s; m[11] = c; return m end
local function rotZ(a) for _ in next, NOJIT do end local m, c, s = ident(), cos16(a), sin16(a); m[1] = c; m[2] = s; m[5] = -s; m[6] = c; return m end
local function deg16(deg) for _ in next, NOJIT do end return trunc(ftol(deg * 65536.0) / 360) end
local function norm3(x, y, z) for _ in next, NOJIT do end                              -- 0x46F760
    local l = sqrt(x * x + y * y + z * z)
    if l ~= 0 then return f32(x / l), f32(y / l), f32(z / l) end
    return 0, 0, 0
end
X.mmul, X.ident = mmul, ident

-- emitter data layout (class 0xB30B18AF)
local L = {
    VEL_START = 0x00, ACC_DELTA = 0x10, VEL_DELTA = 0x20, SIZE = 0x30, VOL_EXTENT = 0x50, ACC_BASE = 0x60, VOL_CENTER = 0x70,
    TEXANIM_N = 0x84, TEXTURE = 0x8C, ANGLE_RANGE = 0x94, COLOR1 = 0x98, COLOR2 = 0x9C, COLOR3 = 0xA0, DRAG = 0xA8, ON = 0xAC,
    LIFE = 0xB0, ROT_SPEED = 0xB4, NUM_VAR = 0xB8, ROT_VAR = 0xC0, SIZE_VAR = 0xC4, NUM = 0xC8, ORIENT = 0xCC,
    ONE_SHOT = 0xD0, ON_VAR = 0xD4, OFF_VAR = 0xD8, OFF = 0xE0, RND_DELAY = 0xE4, GRAVITY = 0xE8, NO_INHERIT = 0xEC,
    COLOR4 = 0xF0, LIFE_VAR = 0xF4, INHERIT = 0xF8, SPEED = 0xFC, DELAY = 0x100, SPREAD = 0x104, RND_ROT_DIR = 0x108,
    INHERIT_VAR = 0x10C, DISC = 0x110, LINEAR = 0x114, SPEED_VAR = 0xBC,
}
X.L = L
local BEZ = { -1, 3, -3, 1, 3, -6, 3, 0, -3, 3, 0, 0, 1, 0, 0, 0 }   -- 0x46EF00

-- emitter data runtime 0x740100 / 0x73FC80
local ED = {}
ED.__index = ED
local function newED(key, d) for _ in next, NOJIT do end
    local e = setmetatable({ key = key, table = d, b = U.hexBytes(d.layout_hex) }, ED)
    local rows = {}
    for _, o in ipairs({ L.COLOR1, L.COLOR2, L.COLOR3, L.COLOR4 }) do for _ in next, NOJIT do end   -- 0x73FBE0
        local c = e:U(o)
        for k = 3, 0, -1 do for _ in next, NOJIT do end rows[#rows + 1] = f32(band(rshift(c, 8 * k), 0xff) * 0.003921568859368563) end
    end
    e.col = mmul(BEZ, rows)
    local S2 = {}
    for i = 1, 16 do for _ in next, NOJIT do end S2[i] = 0 end
    for i = 0, 3 do for _ in next, NOJIT do end S2[4 * i + 1] = f32(e:F(L.SIZE + 4 * i) * 0.5) end
    local M = mmul(BEZ, S2)
    e.size = { M[1], M[5], M[9], M[13] }
    e.contrail = d.contrail ~= 0
    e.tex = hex8(e:U(L.TEXTURE))
    if d.bounce ~= 0 then error("emitter " .. key .. ": Bounce not ported") end
    if d.pool3 and ((d.pool3[1] or 0) ~= 0 or (d.pool3[2] or 0) ~= 0) then error("emitter " .. key .. ": 0x2190C29D pool not ported") end
    if e:U(L.ORIENT) ~= 0 then error("emitter " .. key .. ": oriented sprites not ported") end
    if e:U(L.TEXANIM_N) ~= 0 then error("emitter " .. key .. ": texture animation not ported") end
    if d.children and #d.children > 0 then error("emitter " .. key .. ": child groups not ported") end
    -- the per-emitter constants spawn reads (cached: the layout never changes)
    local function v3(o) for _ in next, NOJIT do end return { e:F(o), e:F(o + 4), e:F(o + 8) } end
    e.VS, e.VD, e.AB, e.AD, e.VE, e.VC = v3(L.VEL_START), v3(L.VEL_DELTA), v3(L.ACC_BASE), v3(L.ACC_DELTA), v3(L.VOL_EXTENT), v3(L.VOL_CENTER)
    return e
end
function ED:F(o) for _ in next, NOJIT do end return U.rf32(self.b, o) end
function ED:U(o) for _ in next, NOJIT do end return U.u32le(self.b, o) end
function ED:B(o) for _ in next, NOJIT do end return U.u8(self.b, o) end

local function newRec() for _ in next, NOJIT do end return { vx = 0, vy = 0, vz = 0, ax = 0, ay = 0, az = 0, px = 0, py = 0, pz = 0, uv0 = 0, uv1 = 0, life = 0, ang = 0, frame = 0, flags = 0 } end
local function copyRec(d, s) for _ in next, NOJIT do end
    d.vx, d.vy, d.vz, d.ax, d.ay, d.az, d.px, d.py, d.pz = s.vx, s.vy, s.vz, s.ax, s.ay, s.az, s.px, s.py, s.pz
    d.uv0, d.uv1, d.life, d.ang, d.frame, d.flags = s.uv0, s.uv1, s.life, s.ang, s.frame, s.flags
    return d
end
local function writeRec(b, r) for _ in next, NOJIT do end                              -- 0x74E430
    if b.n == 50 then return end
    copyRec(b.recs[b.n + 1], r)
    b.n = b.n + 1
end

-- manager 0xB4BE70
local PS = {}
PS.__index = PS
X.PS = PS
function X.ParticleSystem(data) for _ in next, NOJIT do end
    return setmetatable({ data = data, global = { s = 0x12345678 }, cycleSeed = { s = 0xFEED0123 }, emitterSeed = { s = 0x23985727 },
        unlimited = 0, sprites = {}, contrails = {}, groups = {}, ed = {}, views = { { eye = { 0, 0, 0 }, dir = { 0, 0, 1 } } } }, PS)
end
function PS:emitterData(key) for _ in next, NOJIT do end
    local e = self.ed[key]
    if not e then
        local d = self.data.emitters[key]
        if not d then error("emitterdata " .. key .. " not exported") end
        e = newED(key, d); self.ed[key] = e
    end
    return e
end
function PS:count() for _ in next, NOJIT do end                                        -- 0x7506E0
    local n = 0
    for _, b in ipairs(self.sprites) do for _ in next, NOJIT do end n = n + b.n end
    for _, b in ipairs(self.contrails) do for _ in next, NOJIT do end n = n + b.n end
    return n
end
function PS:allocBatch(ed) for _ in next, NOJIT do end                                 -- 0x74EEE0
    local b = { recs = {}, n = 0, refs = 1, ed = ed }
    for i = 1, 50 do for _ in next, NOJIT do end b.recs[i] = newRec() end
    local l = ed.contrail and self.contrails or self.sprites
    l[#l + 1] = b
    return b
end
local function removeVal(t, v) for _ in next, NOJIT do end for i = 1, #t do for _ in next, NOJIT do end if t[i] == v then table.remove(t, i); return end end end
-- 0x759B00 -> 0x759510 / 0x758480
function PS:createGroup(key, flags) for _ in next, NOJIT do end
    local g = self.data.groups[key]
    if not g then return nil end
    if not (self.unlimited ~= 0 or #self.groups < 200) then return nil end
    local G = { key = key, flags = bor(flags, 0x10), M = ident(), prev = { 0, 0, 0 }, far = f32(g.far_clip), intensity = 1, scale = 1, emitters = {} }
    local n = #g.emitters
    for i, ek in ipairs(g.emitters) do for _ in next, NOJIT do end
        if ek and ek ~= "00000000" then
            local E = { st = 1, t = 0, frac = 0, seed = u32(trunc(rand(2147483648.0, self.emitterSeed))), flags = band(G.flags, 0xffff0000),
                count = 0, vel = { 0, 0, 0 }, lo = 0, hi = 1000000.0, ed = self:emitterData(ek), group = G, batch = nil }
            E.rect = self.data.rects[E.ed.tex]
            if g.ranges and #g.ranges == n then                -- 0x736A10
                local lo, hi = g.ranges[i][1], g.ranges[i][2]
                if lo == hi or hi < lo then lo, hi = 0, 1 end
                E.lo, E.hi = f32(lo), f32(hi)
            end
            G.emitters[#G.emitters + 1] = E
        end
    end
    for _, E in ipairs(G.emitters) do for _ in next, NOJIT do end E.flags = bor(E.flags, 0x10) end   -- 0x74ABA0
    self.groups[#self.groups + 1] = G
    return G
end
function PS:destroyGroup(G) for _ in next, NOJIT do end                                -- 0x750E30
    for _, E in ipairs(G.emitters) do for _ in next, NOJIT do end if E.batch then E.batch.refs = E.batch.refs - 1; E.batch = nil end end
    removeVal(self.groups, G)
    if G.node and G.node.group == G then error("car effect group " .. G.key .. " freed by the manager (dangling node)") end
end

local simBatch, cycle, spawn
-- 0x75B210(dT)
function PS:update(dT) for _ in next, NOJIT do end
    dT = f32(dT)
    for _, list in ipairs({ self.sprites, self.contrails }) do for _ in next, NOJIT do end
        local i = 1
        while i <= #list do for _ in next, NOJIT do end
            local b = list[i]
            if b.n == 0 and b.refs == 0 then table.remove(list, i)
            else simBatch(b, dT); i = i + 1 end
        end
    end
    local gs = {}
    for i, G in ipairs(self.groups) do for _ in next, NOJIT do end gs[i] = G end
    for _, G in ipairs(gs) do for _ in next, NOJIT do end
        if band(G.flags, 1) ~= 0 then self:updateGroup(G, dT) end
        if #G.emitters == 0 and band(G.flags, 2) == 0 then self:destroyGroup(G)
        elseif band(rshift(G.flags, 19), 1) ~= 0 then self:destroyGroup(G) end
    end
end
-- 0x745D20(pos, far, mode, 0.7)
function PS:visible(G) for _ in next, NOJIT do end
    if band(G.flags, 0x20000) ~= 0 then return true end
    local mode = band(bnot(rshift(G.flags, 18)), 1)
    local px, py, pz = G.M[13], G.M[14], G.M[15]
    for _, v in ipairs(self.views) do for _ in next, NOJIT do end
        local dx, dy, dz = f32(px - v.eye[1]), f32(py - v.eye[2]), f32(pz - v.eye[3])
        local dist = sqrt(dx * dx + dy * dy + dz * dz)
        if mode == 0 then
            if dist < G.far then return true end
        else
            if dist < 20.0 then return true end
            if dist < G.far then
                local k = 1.0 / dist
                if dz * k * v.dir[3] + k * dy * v.dir[2] + dx * k * v.dir[1] > 0.7 then return true end
            end
        end
    end
    return false
end
-- 0x755DD0(dT)
function PS:updateGroup(G, dT) for _ in next, NOJIT do end
    if band(G.flags, 0x10) == 0 then return end
    local vis = self:visible(G)
    local es = {}
    for i, E in ipairs(G.emitters) do for _ in next, NOJIT do end es[i] = E end
    for _, E in ipairs(es) do for _ in next, NOJIT do end
        local px, py, pz = G.M[13], G.M[14], G.M[15]
        local dx, dy, dz = f32(px - G.prev[1]), f32(py - G.prev[2]), f32(pz - G.prev[3])
        local dist = f32(sqrt(dx * dx + dy * dy + dz * dz))
        local dir = { 0, 0, 0 }
        if 0 < dist then local k = f32(1.0 / dist); dir = { f32(dx * k), f32(dy * k), f32(dz * k) } end
        self:updateEmitter(E, dT, vis, G.intensity, G.M, dir, dist, G.scale)
        G.prev = { px, py, pz }
        if E.st == 6 or band(rshift(G.flags, 19), 1) ~= 0 then
            removeVal(G.emitters, E)
            if E.batch then E.batch.refs = E.batch.refs - 1; E.batch = nil end
        end
    end
end
-- 0x755CC0
function PS:updateEmitter(E, dT, vis, inten, M, dir, dist, scale) for _ in next, NOJIT do end
    if band(E.flags, 0x10) == 0 then return end
    local go, ot = cycle(self, E, dT)
    if go and vis then
        local dur = f32(dT + ot)
        if 0 < dur then spawn(self, E, dur, inten, M, dir, dist, scale) end
    end
    if E.ed.contrail and E.batch and E.batch.n > 0 then    -- the last point follows the emitter
        local r = E.batch.recs[E.batch.n]
        r.px, r.py, r.pz = M[13], M[14], M[15]
    end
end

local function nz(x) for _ in next, NOJIT do end return x > 0 or x < 0 end
local function isnan(x) for _ in next, NOJIT do end return x ~= x end
-- 0x74A650: the emission cycle; returns (spawns, time offset of the switch inside the frame)
cycle = function(P, E, dT) for _ in next, NOJIT do end
    local ed = E.ed
    local sd = ed:F(L.DELAY)
    if ed:B(L.RND_DELAY) ~= 0 then sd = rand(sd, P.global) end
    local on, onV, off, offV = ed:F(L.ON), ed:F(L.ON_VAR), ed:F(L.OFF), ed:F(L.OFF_VAR)
    local oneShot = ed:B(L.ONE_SHOT) ~= 0 or band(rshift(E.flags, 22), 1) ~= 0
    local hasDelay = sd ~= 0 and not isnan(sd)
    local hasOn = nz(on) or nz(onV)
    local hasOff = nz(off) or nz(offV)
    if hasOn and not oneShot and not hasOff then hasOn = false end
    local st = E.st
    if st == 1 then
        if hasDelay then E.st = 2; E.t = f32(sd - dT); return false, 0 end
        if hasOn then
            E.st = 3
            local t = rand(onV, P.cycleSeed) + on - dT
            E.t = f32(t)
            if t < 0 then E.t = 0 end
            return true, 0
        end
        E.st = 5; E.t = 0; return true, 0
    elseif st == 2 then
        local t = f32(E.t - dT); E.t = t
        if not (t <= 0) then return false, 0 end
        if hasOn then E.st = 3; E.t = f32(rand(onV, P.cycleSeed) + on + E.t); return true, t end
        E.st = 5; E.t = 0; return true, t
    elseif st == 3 then
        local t = f32(E.t - dT); E.t = t
        if not (t <= 0) then return true, 0 end
        local ot = f32(t + dT)
        if oneShot then E.st = 6; E.t = 0; return true, ot end
        E.st = 4; E.t = f32(rand(offV, P.cycleSeed) + off + E.t); return true, ot
    elseif st == 4 then
        local t = f32(E.t - dT); E.t = t
        if not (t <= 0) then return false, 0 end
        E.st = 3; E.t = f32(rand(onV, P.cycleSeed) + on + E.t); return true, t
    elseif st == 5 then return true, 0 end
    return false, 0
end
X.cycle = cycle

local function packByte(x) for _ in next, NOJIT do end                                 -- 0x7367A0: clamp [0, 4], ftol(x * 63.75) & 0xFF
    local v = x
    if not (x > 0) and not isnan(x) then v = 0
    elseif not (v < 4.0) and not isnan(v) then v = 4.0 end
    return band(ftol(v * 63.75), 0xff)
end
X.packByte = packByte

local function coneDir(E, M, seed) for _ in next, NOJIT do end                         -- 0x73FF00
    local S_ = E.ed:F(L.SPREAD)
    local h = f32(S_ * 0.5)
    local a1, a2, a3 = f32(rand(S_, seed) - h), f32(rand(S_, seed) - h), f32(rand(S_, seed) - h)
    local m = mmul(ident(), rotX(deg16(a1)))
    m = mmul(m, rotY(deg16(a2)))
    m = mmul(m, rotZ(deg16(a3)))
    return vmul(m, { M[9], M[10], M[11], M[12] })
end
local function discDir(E, M, seed) for _ in next, NOJIT do end                         -- 0x73FDC0
    local S_ = E.ed:F(L.SPREAD)
    local Mr = {}
    for i = 1, 16 do for _ in next, NOJIT do end Mr[i] = M[i] end
    Mr[13], Mr[14], Mr[15], Mr[16] = 0, 0, 0, 1
    local r1 = f32(rand(S_, seed) - f32(S_ * 0.5))
    local a = deg16(rand(360.0, seed) - 180.0)
    local v = vmul(rotY(deg16(r1)), { f32(cos16(a)), f32(sin16(a)), 0, 0 })
    return vmul(Mr, v)
end

-- 0x754DB0(duration, intensity, M, motion, scale)
spawn = function(P, E, a1, a2, M, mdir, mdist, a5) for _ in next, NOJIT do end
    if not (0 < a2) and not isnan(a2) then return end
    if a2 > E.hi or a2 < E.lo then return end
    local ed, seed = E.ed, { s = E.seed }
    local ang = f32(ed:F(L.ANGLE_RANGE) * 182.04444885253906)
    local angOff = f32(ang * -0.5)
    local rate, life = f32(a2 * ed:F(L.NUM) * a5), f32(ed:F(L.LIFE) / a5)
    local lifeV = f32(ed:F(L.LIFE_VAR) * life)
    local lifeB = f32(life - lifeV)
    local mi = ed:F(L.INHERIT)
    local miV = f32(ed:F(L.INHERIT_VAR) * mi)
    local miB = f32(mi - miV)
    local sp = ed:F(L.SPEED)
    local spV = f32(ed:F(L.SPEED_VAR) * sp)
    local spB = f32(sp - spV)
    local sizeV, brightV, rotV = ed:F(L.SIZE_VAR), f32(ed.table.f814f), ed:F(L.ROT_VAR)
    local onC, onV = ed:F(L.ON), ed:F(L.ON_VAR)
    local hasOn = nz(onC) or nz(onV)
    local burst = band(E.flags, 1) ~= 0 or band(E.flags, 0x400000) ~= 0
    local nRate = rate - rate * ed:F(L.NUM_VAR)
    local n = nRate * ((burst and not hasOn) and lifeB or a1)
    local count = ftol(n)
    if count == 0 then
        local fr = n + E.frac
        E.frac = f32(fr)
        if fr > 1.0 then E.frac = f32(fr - 1.0); count = 1 end
    end
    local Mc = {}
    for i = 1, 16 do for _ in next, NOJIT do end Mc[i] = M[i] end
    local sx, sy, sz = 0, 0, 0
    if count > 0 then local s = mdist / count; sx, sy, sz = f32(s * mdir[1]), f32(s * mdir[2]), f32(s * mdir[3]) end
    local VS, VD, AB, AD, VE, VC = ed.VS, ed.VD, ed.AB, ed.AD, ed.VE, ed.VC
    local rec = newRec()
    local flags = 0
    local r = E.rect.rect                                  -- 0x740030: {u0, u1, v0, v1}
    local uv0 = u32(bor(lshift(ftol(r[1] * 65535.0), 16), band(ftol(r[3] * 65535.0), 0xffff)))
    local uv1 = u32(bor(lshift(ftol(r[2] * 65535.0), 16), band(ftol(r[4] * 65535.0), 0xffff)))
    local disc, linear, noInh, rndRot = ed:U(L.DISC) ~= 0, ed:B(L.LINEAR) ~= 0, ed:U(L.NO_INHERIT) ~= 0, ed:U(L.RND_ROT_DIR) ~= 0
    for _ = 1, count do for _ in next, NOJIT do end
        if not E.batch then E.batch = P:allocBatch(ed)
        elseif E.batch.n == 50 then
            local old, A, B = E.batch, newRec(), newRec()
            if ed.contrail then copyRec(A, old.recs[old.n]); copyRec(B, old.recs[old.n - 1]) end
            old.refs = old.refs - 1
            E.batch = P:allocBatch(ed)
            if ed.contrail then
                writeRec(E.batch, A)
                local Cr = copyRec(newRec(), A)
                local dx, dy, dz = f32(A.px - B.px), f32(A.py - B.py), f32(A.pz - B.pz)
                local l = sqrt(dx * dx + dy * dy + dz * dz) / 0.0010000000474974513
                if l ~= 0 then dx, dy, dz = f32(dx * (1.0 / l)), f32(dy * (1.0 / l)), f32(dz * (1.0 / l))
                else dx, dy, dz = 0.0010000000474974513, 0, 0 end
                Cr.px, Cr.py, Cr.pz = f32(Cr.px + dx), f32(Cr.py + dy), f32(Cr.pz + dz)
                writeRec(E.batch, Cr)
            end
        end
        Mc[13], Mc[14], Mc[15] = f32(Mc[13] + sx), f32(Mc[14] + sy), f32(Mc[15] + sz)
        local vx, vy, vz, ax, ay, az = 0, 0, 0, 0, 0, 0
        local speed = f32(rand(spV, seed) + spB)
        if nz(spB) then
            local d = disc and discDir(E, Mc, seed) or coneDir(E, Mc, seed)
            vx, vy, vz = f32(d[1] * speed), f32(d[2] * speed), f32(d[3] * speed)
        elseif linear then
            local rz, ry, rx = f32(rand(VD[3], seed)), f32(rand(VD[2], seed)), f32(rand(VD[1], seed))
            local qz, qy = f32(rand(AD[3], seed)), f32(rand(AD[2], seed))
            local qx = rand(AD[1], seed)
            vx, vy, vz = f32(rx + VS[1]), f32(ry + VS[2]), f32(rz + VS[3])
            ax, ay, az = f32(qx + AB[1]), f32(qy + AB[2]), f32(qz + AB[3])
        else
            local tz = f32(VS[3] - VD[3] + rand(VD[3], seed) * 2)
            vx, vy, vz = f32(Mc[9] * tz), f32(Mc[10] * tz), f32(Mc[11] * tz)
            local ty = f32(VS[2] - VD[2] + rand(VD[2], seed) * 2)
            vx, vy, vz = f32(vx + f32(Mc[5] * ty)), f32(vy + f32(Mc[6] * ty)), f32(vz + f32(Mc[7] * ty))
            local tx = f32(VS[1] - VD[1] + rand(VD[1], seed) * 2)
            vx, vy, vz = f32(vx + f32(Mc[1] * tx)), f32(vy + f32(Mc[2] * tx)), f32(vz + f32(Mc[3] * tx))
            ax = f32(AB[1] - AD[1] + rand(AD[1], seed) * 2)
            ay = f32(AB[2] - AD[2] + rand(AD[2], seed) * 2)
            az = f32(AB[3] - AD[3] + rand(AD[3], seed) * 2)
        end
        local px = f32(rand(VE[1], seed) - VE[1] * 0.5 + VC[1])
        local py = f32(rand(VE[2], seed) - VE[2] * 0.5 + VC[2])
        local pz = f32(rand(VE[3], seed) - VE[3] * 0.5 + VC[3])
        local p = vmul(Mc, { px, py, pz, 1.0 })
        local lf = f32(rand(lifeV, seed) + lifeB)
        local a = f32(rand(ang, seed) + angOff)
        if nz(miB) or isnan(miB) then
            local m = f32(rand(miV, seed) + miB)
            if not (m > 0) then m = 0 elseif not (1.0 > m) and not (m == 1.0) then m = 1.0 end
            if not noInh then vx, vy, vz = f32(vx + E.vel[1] * m), f32(vy + E.vel[2] * m), f32(vz + E.vel[3] * m) end
        end
        local ang16 = band(ftol(a), 0xfffe)
        if lf > 60.0 then lf = 60.0 end
        if P.unlimited ~= 0 or P:count() < 0x400 then
            E.count = E.count + 1
            rec.px, rec.py, rec.pz = p[1], p[2], p[3]
            if rndRot then flags = bor(band(flags, bnot(1)), band(seed.s, 1)) end
            local r8 = randInt(8, seed)
            flags = bor(band(flags, bnot(0xe)), band(r8 * 2, 0xe))
            rec.vx, rec.vy, rec.vz, rec.ax, rec.ay, rec.az = vx, vy, vz, ax, ay, az
            rec.life = u16(ftol(lf * 1024.0))
            rec.ang = ang16
            rec.frame = 0
            flags = bor(band(flags, 0xfffff00f), lshift(packByte(rand(sizeV + sizeV, P.global) - sizeV + 1.0), 4))
            flags = bor(band(flags, 0xfff00fff), lshift(packByte(rand(brightV + brightV, P.global) - brightV + 1.0), 12))
            flags = bor(band(flags, 0xf00fffff), lshift(packByte(rand(rotV + rotV, P.global) - rotV + 1.0), 20))
            rec.flags = u32(flags)
            rec.uv0, rec.uv1 = uv0, uv1
            writeRec(E.batch, rec)
        end
    end
    E.seed = seed.s
end
X.spawn = spawn

-- 0x73A6B0(dT): one batch, records compacted in place
simBatch = function(b, dT) for _ in next, NOJIT do end
    if b.n == 0 then return end
    local ed = b.ed
    local drag, grav, rotK = ed:F(L.DRAG), ed:F(L.GRAVITY), ed:F(L.ROT_SPEED)
    local dl = ftol(dT * 1024.0)
    local w, n0, recs = 0, b.n, b.recs
    for i = 1, n0 do for _ in next, NOJIT do end
        local r = recs[i]
        if not (r.life > dl) then b.n = b.n - 1
        else
            local vx, vy, vz = r.vx, r.vy, r.vz
            if drag > 0 then
                local k = -(sqrt(vy * vy + vx * vx + vz * vz) * drag * dT)
                if k < -1.0 then k = -1.0 end
                k = f32(k)
                vx, vy, vz = f32(vx + vx * k), f32(vy + vy * k), f32(vz + vz * k)
            end
            vz = f32(vz - grav * dT)
            vx, vy, vz = f32(vx + r.ax * dT), f32(vy + r.ay * dT), f32(vz + r.az * dT)
            local rs = band(rshift(r.flags, 20), 0xff) * 0.01568627543747425 * rotK * dT
            local bt = band(r.flags, 1)
            local deg = (rs - 2 * bt * rs) + r.ang * 0.0054931640625
            w = w + 1
            local d = recs[w]
            if d ~= r then recs[w], recs[i] = r, d end         -- keep the record tables (the slot order is what counts)
            r.vx, r.vy, r.vz = vx, vy, vz
            r.px, r.py, r.pz = f32(r.px + vx * dT), f32(r.py + vy * dT), f32(r.pz + vz * dT)
            r.life = u16(r.life - dl); r.ang = u16(trunc(ftol(deg * 65536.0) / 360))
        end
    end
end
X.simBatch = simBatch

-- ------------------------------------------------------------------ the car effect (0x7BF2A0 / 0x7BF1D0 / 0x74ABC0)
local function setMatrix(g, M, motion) for _ in next, NOJIT do end                     -- 0x740210 / 0x7401D0
    if motion then g.prev = { g.M[13], g.M[14], g.M[15] } else g.prev = { M[13], M[14], M[15] } end
    g.M = M
end
local function copy16(M) for _ in next, NOJIT do end local o = {}; for i = 1, 16 do for _ in next, NOJIT do end o[i] = M[i] end; return o end
function X.nodeSet(P, node, xf, key, dT, inten, vel) for _ in next, NOJIT do end
    if key ~= node.key then
        if node.group then local g = node.group; node.group = nil; P:destroyGroup(g) end
        node.key = key
        if key and key ~= "00000000" then
            if not P.data.groups[key] then return end
            local g = P:createGroup(key, 0x10800000)
            node.group = g
            if g then g.node = node; setMatrix(g, xf and mmul(node.L, xf) or copy16(node.L), false) end
        end
    end
    local g = node.group
    if not g then return end
    setMatrix(g, xf and mmul(node.L, xf) or copy16(node.L), true)
    for _, E in ipairs(g.emitters) do for _ in next, NOJIT do end E.flags = bor(E.flags, 0x10) end
    g.flags = bor(g.flags, 0x10)
    g.intensity = f32(inten)
    for _, E in ipairs(g.emitters) do for _ in next, NOJIT do end if E.ed:B(L.ONE_SHOT) ~= 0 then E.flags = bor(E.flags, 1) end end
    if vel then for _, E in ipairs(g.emitters) do for _ in next, NOJIT do end E.vel = { vel[1], vel[2], vel[3] } end end
    P:updateGroup(g, dT)
end
function X.nodeStop(node) for _ in next, NOJIT do end                                  -- 0x74ABC0
    local g = node.group
    if not g then return end
    for _, E in ipairs(g.emitters) do for _ in next, NOJIT do end E.flags = band(E.flags, bnot(0x10)); if E.batch then E.batch.refs = E.batch.refs - 1; E.batch = nil end end
    g.flags = band(g.flags, bnot(0x10))
end
function X.nodeOneShot(P, node, xf, key) for _ in next, NOJIT do end                   -- 0x7BF1D0
    if not key or key == "00000000" or not P.data.groups[key] then return end
    error("one-shot exhaust group " .. key .. " (0x7BF1D0): no installed car has one; not exercised")
end

-- ------------------------------------------------------------------ draw data (0x75AA10)
local function clampByte(x) for _ in next, NOJIT do end local i = ftol(x); if i < 1 then return 0 elseif i > 255 then return 255 end return i end
local function colour(ed, t, t2, t3, flags) for _ in next, NOJIT do end
    local c = vmul(ed.col, { t3, t2, t, 1.0 })
    local br = band(rshift(flags, 12), 0xff) * 0.01568627543747425 * 255.0
    return clampByte(c[1] * br), clampByte(c[2] * br), clampByte(c[3] * br), clampByte(c[4] * br)
end
-- sprites 0x73AAE0: calls f(additive, x, y, z, r, g, b, a, halfSize, angle, rect key) per particle
function PS:eachSprite(f) for _ in next, NOJIT do end
    for _, b in ipairs(self.sprites) do for _ in next, NOJIT do end
        if b.n > 0 then
            local ed = b.ed
            local k = f32(1.0 / (ed:F(L.LIFE) * 1024.0))
            local rect = self.data.rects[ed.tex]
            local add, sz = band(rect.flag, 1), ed.size
            for i = 1, b.n do for _ in next, NOJIT do end
                local r = b.recs[i]
                local t = f32(1.0 - r.life * k)
                local t2 = f32(t * t)
                local t3 = f32(t2 * t)
                local size = f32(band(rshift(r.flags, 4), 0xff) * 0.01568627543747425 * (t3 * sz[1] + t * sz[3] + t2 * sz[2] + sz[4]))
                local cr, cg, cb, ca = colour(ed, t, t2, t3, r.flags)
                f(add, r.px, r.py, r.pz, cr, cg, cb, ca, size, f32(r.ang * 9.58738019107841e-05), rect)
            end
        end
    end
end
-- contrails 0x759E20 (sorted by life left, ascending): strips of up to 33 points; calls f(strip) with
-- strip = { {ax, ay, az, bx, by, bz, u, r, g, b, a}, ... }
function PS:eachStrip(eye, f) for _ in next, NOJIT do end
    for _, b in ipairs(self.contrails) do for _ in next, NOJIT do end
        if b.n >= 2 then
            if b.n > 0x1c then error("contrail batch of " .. b.n .. " points: the introsort path of 0x7567D0 is not ported") end
            local R = b.recs
            for i = 2, b.n do for _ in next, NOJIT do end                                  -- insertion sort (0x74C2C0), stable
                local x, j = R[i], i
                while j > 1 and x.life < R[j - 1].life do for _ in next, NOJIT do end R[j] = R[j - 1]; j = j - 1 end
                R[j] = x
            end
            local ed = b.ed
            local k = f32(1.0 / (ed:F(L.LIFE) * 1024.0))
            local sz = ed.size
            local i0 = 1
            while true do for _ in next, NOJIT do end
                local cnt, strip, u = min(0x20, b.n - i0 + 1), {}, 0
                for i = i0, i0 + cnt - 1 do for _ in next, NOJIT do end
                    local r = R[i]
                    local t = f32(1.0 - r.life * k)
                    local t2 = f32(t * t)
                    local t3 = f32(t2 * t)
                    local cr, cg, cb, ca = colour(ed, t, t2, t3, r.flags)
                    if i == 1 or i == b.n then ca = 0 end
                    local w = f32((sz[4] + t * sz[3] + t2 * sz[2] + t3 * sz[1]) * (band(rshift(r.flags, 4), 0xff) * 0.01568627543747425))
                    local ex, ey, ez = norm3(r.px - eye[1], r.py - eye[2], r.pz - eye[3])
                    local dx, dy, dz
                    if i < b.n then local q = R[i + 1]; dx, dy, dz = f32(q.px - r.px), f32(q.py - r.py), f32(q.pz - r.pz)
                    else local q = R[i - 1]; dx, dy, dz = -f32(q.px - r.px), -f32(q.py - r.py), -f32(q.pz - r.pz) end
                    dx, dy, dz = norm3(dx, dy, dz)
                    local sx, sy, sz_ = norm3(dy * ez - dz * ey, dz * ex - dx * ez, dx * ey - dy * ex)   -- d x e
                    sx, sy, sz_ = f32(sx * w), f32(sy * w), f32(sz_ * w)
                    -- D3DCOLOR R = c2, G = c1, B = c0
                    strip[#strip + 1] = { f32(sx + r.px), f32(r.py + sy), f32(sz_ + r.pz), f32(r.px - sx), f32(r.py - sy), f32(r.pz - sz_), u, cb, cg, cr, ca }
                    u = (u ~= 0) and 0 or 1.0
                end
                f(strip)
                i0 = i0 + cnt
                if i0 <= b.n then i0 = i0 - 1 else break end
            end
        end
    end
end

-- ------------------------------------------------------------------ the chip's draw (index.html drawParticles)
-- mats = { sprite = material, trail = material, trailBlend = {src, dst} (BLEND ids) }; toWorld(x, y, z) -> Vector;
-- eye / right / up / fwd in W (unit axes). Returns the quad count.
local MAXQ = 2048                                          -- quads per mesh.generate (8192 primitives allowed)
local function flush(q, n) for _ in next, NOJIT do end
    if n == 0 then return end
    mesh.generate(nil, MATERIAL_QUADS, n, function() for _ in next, NOJIT do end
        for i = 1, n * 4 do for _ in next, NOJIT do end
            local v = q[i]
            mesh.writePosition(v[1]); mesh.writeColor(v[2], v[3], v[4], v[5]); mesh.writeUV(0, v[6], v[7]); mesh.advanceVertex()
        end
    end)
end
local function cap2(x) for _ in next, NOJIT do end x = x + x; if x > 255 then return 255 end return x end
function PS:draw(v, mats, toWorld) for _ in next, NOJIT do end
    self.views[1] = { eye = v.eye, dir = v.fwd }           -- manager +0x00 / +0x20 (0x745D20), for the next frame
    local R, Up = v.right, v.up
    local bufs = { [0] = {}, [1] = {} }
    self:eachSprite(function(add, x, y, z, cr, cg, cb, ca, s, a, rect) for _ in next, NOJIT do end
        local q = bufs[add]
        local c, sn = math.cos(a), math.sin(a)
        local rx, ry, rz = R[1] * c + Up[1] * sn, R[2] * c + Up[2] * sn, R[3] * c + Up[3] * sn
        local ux, uy, uz = Up[1] * c - R[1] * sn, Up[2] * c - R[2] * sn, Up[3] * c - R[3] * sn
        local A = rect.atlas
        cr, cg, cb, ca = cap2(cr), cap2(cg), cap2(cb), cap2(ca)
        local function vtx(ox, oy, uu, vv) for _ in next, NOJIT do end
            q[#q + 1] = { toWorld(x + rx * ox + ux * oy, y + ry * ox + uy * oy, z + rz * ox + uz * oy), cr, cg, cb, ca, uu, vv }
        end
        vtx(s, s, A[2], A[3]); vtx(s, -s, A[2], A[4]); vtx(-s, -s, A[1], A[4]); vtx(-s, s, A[1], A[3])
    end)
    local quads = 0
    render.setMaterial(mats.sprite)
    for add = 0, 1 do for _ in next, NOJIT do end
        local q = bufs[add]
        local n = #q / 4
        if n > 0 then
            if add == 0 then render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE_MINUS_SRC_ALPHA, BLENDFUNC.ADD)
            else render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE, BLENDFUNC.ADD) end
            local i0 = 0
            while i0 < n do for _ in next, NOJIT do end
                local m = min(MAXQ, n - i0)
                local sub = {}
                for i = 1, m * 4 do for _ in next, NOJIT do end sub[i] = q[i0 * 4 + i] end
                flush(sub, m); i0 = i0 + m
            end
            quads = quads + n
        end
    end
    local tq = {}
    self:eachStrip(v.eye, function(p) for _ in next, NOJIT do end
        for i = 1, #p - 1 do for _ in next, NOJIT do end
            local A, B = p[i], p[i + 1]
            local function vtx(P_, a, vv) for _ in next, NOJIT do end tq[#tq + 1] = { a and toWorld(P_[1], P_[2], P_[3]) or toWorld(P_[4], P_[5], P_[6]), P_[8], P_[9], P_[10], P_[11], P_[7], vv } end
            vtx(A, true, 0); vtx(B, true, 0); vtx(B, false, 1); vtx(A, false, 1)
        end
    end)
    local n = #tq / 4
    if n > 0 then
        render.setMaterial(mats.trail)
        render.overrideBlend(true, mats.trailBlend[1], mats.trailBlend[2], BLENDFUNC.ADD)
        flush(tq, min(n, MAXQ))
        quads = quads + n
    end
    render.overrideBlend(false)
    return quads
end

return X
