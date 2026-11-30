--@name NFSC sound 3D inputs
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sfx3d.js (SPEC.md 26.11): the camera fields sound reads (tail of 0x4822F0), the
-- listener 0x52AEC0 and SFXCTL_3DCarPos (0x519F10). f32 per op; the JS's comments cite every rule.
-- Vectors are 1-based Lua lists (the JS's [k] is [k + 1]); per-player arrays keep the game's 0-based index; matrices
-- (the camera's view, the car struct's +0x10) are 1-based 16-arrays.

local U = require("nfsc_util.lua")
local f32 = U.f32
local band, bor, bnot = bit.band, bit.bor, bit.bnot
local sqrt = math.sqrt

local M = {}
local K, ASIN, ASIN_LEVELS, UT
function M.setConsts(all, util) for _ in next, NOJIT do end
    UT = util
    local s = all.sfx3d
    K = {}
    for k, v in pairs(s.f) do for _ in next, NOJIT do end K[k] = U.bitsF32(v) end
    ASIN = {}
    for i, e in ipairs(s.ASIN_A4D3D8) do for _ in next, NOJIT do end ASIN[i - 1] = { e[1], U.bitsF32(e[2]) } end
    ASIN_LEVELS = s.ASIN_LEVELS
end
local function ftol(x) for _ in next, NOJIT do end return UT.ftol(x) end

-- 0x46DE10 asin16(v)
local function asin16(v) for _ in next, NOJIT do end
    v = f32(v)
    local neg = 0
    if v < K.ZERO then neg = 1; v = f32(-v) end
    if not (v < K.ONE) and v == v then return (neg ~= 0 and 0x8000 or 0) + 0x4000 end
    local i = ftol(f32(v * K.ASIN_IN))
    local edx, ecx, lvl = 0x8000, 0x8000, 0
    while i >= ecx and lvl < ASIN_LEVELS do for _ in next, NOJIT do end edx = bit.arshift(edx, 1); ecx = ecx + edx; lvl = lvl + 1 end
    local base = ecx - edx
    local k = bit.arshift(i - base, 11 - lvl)
    local node = bit.arshift(edx, 4) * k + base
    local e = ASIN[bit.lshift(lvl, 4) + k]
    local d = ftol(f32(f32(f32(v - f32(node * K.ASIN_NODE)) * e[2]) * K.ASIN_OUT))
    local cx = band(e[1] - d, 0xFFFF)
    if neg ~= 0 then return 0x10000 - cx end
    return cx
end
M.asin16 = asin16
local function norm2(x, y) for _ in next, NOJIT do end                                 -- 0x46F690
    local len = f32(sqrt(f32(f32(y * y) + f32(x * x))))
    if len == 0 then return { K.ONE, K.ZERO } end
    local inv = f32(K.ONE / len)
    return { f32(inv * x), f32(inv * y) }
end
local function norm3(x, y, z) for _ in next, NOJIT do end                              -- 0x46F760
    local len = f32(sqrt(f32(f32(f32(x * x) + f32(y * y)) + f32(z * z))))
    if len == 0 then return { K.ONE, K.ZERO, K.ZERO } end
    local inv = f32(K.ONE / len)
    return { f32(inv * x), f32(inv * y), f32(inv * z) }
end
local function dist3(a, b) for _ in next, NOJIT do end                                 -- 0x46F610
    local dx, dy, dz = f32(a[1] - b[1]), f32(a[2] - b[2]), f32(a[3] - b[3])
    return f32(sqrt(f32(f32(f32(dz * dz) + f32(dy * dy)) + f32(dx * dx))))
end
local function dist2(a, b) for _ in next, NOJIT do end                                 -- 0x401250
    local dx, dy = f32(a[1] - b[1]), f32(a[2] - b[2])
    return f32(sqrt(f32(f32(dy * dy) + f32(dx * dx))))
end
M.norm2, M.norm3, M.dist2, M.dist3 = norm2, norm3, dist2, dist3
local function c3(v) for _ in next, NOJIT do end return { v[1], v[2], v[3] } end
local function c2(v) for _ in next, NOJIT do end return { v[1], v[2] } end

-- ---------------------------------------------------------------- camera (0x4822F0, the fields sound reads)
local Cam = {}
Cam.__index = Cam
M.CameraSnd = Cam
function Cam.new() for _ in next, NOJIT do end return setmetatable({ x40 = { 0, 0, 0 }, x50 = { 0, 0, 0 }, x130 = { 0, 0, 0 }, x220 = { 0, 0, 0 }, x2D0 = 1, x2D4 = 0 }, Cam) end
-- V: the view matrix (1-based 16, D3D row-major); dt: the mover's dt
function Cam:update(V, dt) for _ in next, NOJIT do end
    self.x130 = c3(self.x40)
    self.x2D4 = f32(dt)
    local v = {}
    for k = 1, 16 do for _ in next, NOJIT do end v[k - 1] = f32(V[k]) end
    local t = { v[12], v[13], v[14] }
    local o = {}
    for c = 0, 2 do for _ in next, NOJIT do end o[c + 1] = f32(f32(f32(f32(v[4 * c] * t[1]) + f32(v[4 * c + 1] * t[2])) + f32(v[4 * c + 2] * t[3])) + v[4 * c + 3]) end
    self.x40 = { f32(-o[1]), f32(-o[2]), f32(-o[3]) }
    self.x50 = norm3(v[2], v[6], v[10])
    if self.x2D0 ~= 0 then self.x2D0 = 0; self.x130 = c3(self.x40); self.x2D4 = K.ONE end
    if not (self.x2D4 > K.ZERO) then return end
    local inv = f32(K.ONE / self.x2D4)
    self.x220 = { f32(inv * f32(self.x40[1] - self.x130[1])), f32(inv * f32(self.x40[2] - self.x130[2])), f32(inv * f32(self.x40[3] - self.x130[3])) }
end

-- ---------------------------------------------------------------- listener (0x52AEC0)
local ACT_DRIVE, ACT_TRACK, ACT_ICE = "CDActionDrive", "CDActionTrackCar", "CDActionIce"
M.ACT_DRIVE, M.ACT_TRACK, M.ACT_ICE = ACT_DRIVE, ACT_TRACK, ACT_ICE
local L = {}
L.__index = L
M.Listener = L
local function pair(f) for _ in next, NOJIT do end return { [0] = f(), f() } end
local function v3() for _ in next, NOJIT do end return { 0, 0, 0 } end
local function v2() for _ in next, NOJIT do end return { 0, 0 } end
function L.new() for _ in next, NOJIT do end
    local self = setmetatable({}, L)
    self.count = 0
    self.cam = {}; self.cat = { [0] = 0, 0 }; self.catPrev = { [0] = 0, 0 }; self.carSpeed = { [0] = 0, 0 }; self.state = {}
    self.pos = pair(v3); self.fwd = pair(v3); self.fwd2a = pair(v2); self.pos2a = pair(v2); self.car2 = pair(v2)
    self.fwd2b = pair(v2); self.pos2b = pair(v2); self.rel2 = pair(v2); self.carFwd2 = pair(v2)
    self.carVel = pair(v3); self.camVel = pair(v3); self.carPos = pair(v3); self.carFwd = pair(v3)
    self.actOld = { [0] = ACT_DRIVE, ACT_DRIVE }; self.actNew = { [0] = ACT_DRIVE, ACT_DRIVE }
    return self
end
function L:setAction(name, player) for _ in next, NOJIT do end
    if player == 1 then self.actNew[0] = name elseif player == 2 then self.actNew[1] = name end
end
-- states(i): PlyrCar state i or nil; cams: 1-based list, eView v (1, 2) at cams[v + 1]
function L:update(states, cams) for _ in next, NOJIT do end
    self.count = 0
    for i = 0, 1 do for _ in next, NOJIT do end
        local s = states(i)
        if s then
            self.state[i] = s
            local C = s.x34
            if C then
                self.count = self.count + 1
                local cam = cams[(i ~= 0 and 1 or 0) + 2]       -- the JS's cams[v] (v = eView 1, 2) is cams[v + 1] here
                if cam then
                    self.cam[i] = cam
                    self.pos[i] = c3(cam.x40)
                    self.fwd[i] = c3(cam.x50)
                    self.fwd2a[i] = norm2(self.fwd[i][1], self.fwd[i][2])
                    self.fwd2b[i] = c2(self.fwd2a[i])
                    self.pos2a[i] = { self.pos[i][1], self.pos[i][2] }
                    self.pos2b[i] = c2(self.pos2a[i])
                    local P = { f32(C.x10[13]), f32(C.x10[14]), f32(C.x10[15]) }
                    self.car2[i] = { P[1], P[2] }
                    self.carPos[i] = c3(P)
                    self.rel2[i] = { f32(self.car2[i][1] - self.pos2a[i][1]), f32(self.car2[i][2] - self.pos2a[i][2]) }
                    self.camVel[i] = c3(cam.x220)
                    self.carFwd[i] = { f32(C.x10[1]), f32(C.x10[2]), f32(C.x10[3]) }
                    self.carPos[i] = c3(P)
                    self.carVel[i] = { f32(C.x50[1]), f32(C.x50[2]), f32(C.x50[3]) }
                    local vx, vy, vz = self.carVel[i][1], self.carVel[i][2], self.carVel[i][3]
                    self.carSpeed[i] = f32(sqrt(f32(f32(f32(vx * vx) + f32(vy * vy)) + f32(vz * vz))))
                    self.carFwd2[i] = norm2(self.carFwd[i][1], self.carFwd[i][2])
                    self.catPrev[i] = self.cat[i]
                    if self.actOld[i] ~= self.actNew[i] then
                        self.actOld[i] = self.actNew[i]
                        local a = self.actOld[i]
                        if a == ACT_DRIVE then
                            local b4 = states(i).xB4
                            self.cat[i] = b4 == 0 and 1 or (b4 == 1 and 2 or 0)
                        elseif a == ACT_TRACK then self.cat[i] = C.xAC == 0 and 5 or 3
                        elseif a == ACT_ICE then self.cat[i] = 4 end
                    end
                end
            end
        end
    end
end
function L:camOf(i) for _ in next, NOJIT do end return self.cam[i] or self.cam[0] end

-- ---------------------------------------------------------------- SFXCTL_3DCarPos
local G = { bc84 = 0, c2ac = 0, c2b0 = 0, bbec = nil, bbe8 = nil, bbf0 = 0 }
M.G = G
local C3 = {}
C3.__index = C3
M.Ctl3DCarPos = C3
function C3.new(env) for _ in next, NOJIT do end
    return setmetatable({ env = env, ms = nil, x24 = nil, x28 = nil, x2C = nil, x30 = 0, x34 = 0, x38 = 0, x3C = 0, x40 = 0,
        x44 = 0, x45 = 0, x46 = 0, x48 = 0, x4C = 0, x50 = 0, x54 = 0 }, C3)
end
function C3:set(ch, v) for _ in next, NOJIT do end if self.ms then self.ms:set(ch, v) end end
function C3:get(ch) for _ in next, NOJIT do end if self.ms then return self.ms:get(ch) end return 0 end
function C3:setPos(p) for _ in next, NOJIT do end self.x24 = p end
function C3:setMat(m) for _ in next, NOJIT do end self.x28 = m end
function C3:setVel(v) for _ in next, NOJIT do end self.x2C = v end
function C3:release() for _ in next, NOJIT do end self.x24 = nil; self.x28 = nil end
-- update vf24 0x51A0A0(dt); Ls = Listener
function C3:update(dt, Ls) for _ in next, NOJIT do end
    if not self.x24 then
        if not self.ms then return end
        self:set(3, 0); self:set(1, -1); self:set(2, 0); self:set(0, -1)
        self:set(15, band(self:get(15), bnot(1)))
        return
    end
    if self.ms then self:set(15, bor(self:get(15), 1)) end
    if self.ms then self:set(11, self.x40) end
    self:vf34(0, Ls)
    self:f513FC0(dt, Ls)
end
-- the position pointer x24 is a 1-based 3-vector (the JS's p[0], p[1] = [1], [2])
function C3:vf34(arg, Ls) for _ in next, NOJIT do end
    if not self.x24 then return end
    self.x40 = arg
    if self.env.eax.x5C == 0 then G.bc84 = 0; self.x40 = 0; self:f509E40(Ls); return end
    G.bc84 = 1
    local p = self.x24
    local t0, t1 = f32(p[1] - Ls.car2[0][1]), f32(p[2] - Ls.car2[0][2])
    local t2, t3 = f32(p[1] - Ls.car2[1][1]), f32(p[2] - Ls.car2[1][2])
    local d0 = f32(sqrt(f32(f32(t1 * t1) + f32(t0 * t0))))
    local d1 = f32(sqrt(f32(f32(t3 * t3) + f32(t2 * t2))))
    self.x40 = d1 > d0 and 0 or 1
    self:f509E40(Ls)
end
function C3:f509D60() for _ in next, NOJIT do end
    local ref, fw = G.bbec, G.bbe8
    local n = norm2(f32(G.c2ac - ref[1]), f32(G.c2b0 - ref[2]))
    local c = f32(f32(n[2] * fw[2]) + f32(n[1] * fw[1]))
    G.bbf0 = band(0x4000 - asin16(c), 0xFFFF)
    local s = f32(f32(n[1] * fw[2]) - f32(n[2] * fw[1]))
    if s < K.ZERO then G.bbf0 = band(0xFFFF - G.bbf0, 0xFFFF) end
end
function C3:dist100() for _ in next, NOJIT do end return ftol(f32(dist2({ G.c2ac, G.c2b0 }, G.bbec) * K.H100)) end
function C3:f509E40(Ls) for _ in next, NOJIT do end
    local li = self.x40
    if not Ls:camOf(li) or not self.x24 then
        if not self.ms then return end
        self:set(3, 0); self:set(1, -1); self:set(2, 0); self:set(0, -1)
        return
    end
    G.c2ac = f32(self.x24[1]); G.c2b0 = f32(self.x24[2])
    local m = G.bc84
    if m <= 3 then
        if m == 0 or m == 1 then
            G.bbec = m == 0 and Ls.pos2a[li] or Ls.pos2b[li]
            G.bbe8 = m == 0 and Ls.fwd2b[li] or Ls.fwd2a[li]
            self:f509D60()
            if self.ms then self:set(3, G.bbf0); self:set(1, self:dist100()) end
            G.bbec = Ls.car2[li]; G.bbe8 = Ls.carFwd2[li]
        else
            G.bbec = Ls.rel2[li]; G.bbe8 = Ls.fwd2a[li]
        end
        self:f509D60()
        if self.ms then self:set(2, G.bbf0); self:set(0, self:dist100()) end
    end
    if not self.x28 and self.ms then self:set(5, 0); self:set(6, 0); self:set(10, 0) end
end
function C3:f513FC0(dt, Ls) for _ in next, NOJIT do end
    local pb = U.toi32(self.env.pause())
    if band(pb, 0x3B) ~= 0 or band(pb, 0x34800) ~= 0 then return end
    local v = self.x2C
    if not v then return end
    local i = self.x40
    local A = { f32(v[1] - Ls.carVel[i][1]), f32(v[2] - Ls.carVel[i][2]), f32(v[3] - Ls.carVel[i][3]) }
    local B = { f32(v[1] - Ls.camVel[i][1]), f32(v[2] - Ls.camVel[i][2]), f32(v[3] - Ls.camVel[i][3]) }
    self.x34 = self.x30
    self.x30 = dist3(Ls.carPos[i], self.x24)
    self.x3C = self.x38
    local d2 = dist3(Ls.pos[i], self.x24)
    self.x38 = d2
    self.x4C = self.x48
    self.x54 = self.x50
    local a = f32(sqrt(f32(f32(f32(A[2] * A[2]) + f32(A[3] * A[3])) + f32(A[1] * A[1]))))
    self.x48 = a
    local b = f32(sqrt(f32(f32(f32(B[3] * B[3]) + f32(B[2] * B[2])) + f32(B[1] * B[1]))))
    self.x50 = b
    if self.x34 > self.x30 then self.x48 = f32(a * K.NEG1) end
    if d2 < self.x3C then self.x50 = f32(b * K.NEG1) end
    if (self.x4C < K.ZERO and self.x48 > K.ZERO) or (self.x4C > K.ZERO and self.x48 < K.ZERO) then
        if self.ms then self:set(15, bor(self:get(15), 0x80000000)) end
    end
    if (self.x54 < K.ZERO and self.x50 > K.ZERO) or (self.x54 > K.ZERO and self.x50 < K.ZERO) then
        if self.ms then self:set(15, bor(self:get(15), 0x40000000)) end
    end
    if self.ms then self:set(14 - 1, ftol(f32(self.x48 * K.H100))) end
    if self.ms then self:set(14, ftol(f32(self.x50 * K.H100))) end
end
return M
