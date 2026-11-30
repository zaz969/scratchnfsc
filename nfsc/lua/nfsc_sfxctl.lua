--@name NFSC SFX controllers
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sfxctl.js (SPEC.md 26.13): SFXCTL_Engine, SFXCTL_Physics, SFXCTL_Shifting,
-- SFXCTL_AccelTrans, their hook-ups and the per-frame order. f32 per op; fild of an int times a float rounds once from
-- the exact product (mulRound). The JS's comments cite every rule; the JS's getters are computed fields here (class()).

local U = require("nfsc_util.lua")
local S3 = require("nfsc_sfx3d.lua")
local f32 = U.f32
local band, bor = bit.band, bit.bor
local abs, sqrt = math.abs, math.sqrt
local toi32 = U.toi32

local M = {}
local UT, KC, KS
function M.setConsts(all, util) for _ in next, NOJIT do end
    UT = util; KS = util.K(); KC = {}
    for k, v in pairs(all.sfxctl) do for _ in next, NOJIT do end KC[k] = U.bitsF32(v) end
end
local function c(a) for _ in next, NOJIT do end local v = KC[a]; if v == nil then error("sfxctl const " .. a) end return v end
local B = U.bitsF32
local IMM = { R15 = B(0x3E199998), R85 = B(0x3F59999A), ONE = B(0x3F800000), F50 = B(0x42480000), F200 = B(0x43480000),
    F100 = B(0x42C80000), F10000 = B(0x461C4000), F1000 = B(0x447A0000), D001 = B(0x3C23D70A), D0001 = B(0x3A83126F),
    D01 = B(0x3DCCCCCD), D005 = B(0x3D4CCCCD), HALF = B(0x3F000000), F08 = B(0x3F4CCCCD), F02 = B(0x3E4CCCCD),
    F800 = B(0x44480000), F60 = B(0x42700000), F10 = B(0x41200000) }
M.IMM = IMM

local function idleRamp() for _ in next, NOJIT do end local r = UT.Ramp(); r:set(0, 0, 0, 0, 0, 0, 1); return r end
local function fimU(i, f) for _ in next, NOJIT do end return UT.mulRound(UT.u32f(i), f) end
local function fim(i, f) for _ in next, NOJIT do end return UT.mulRound(toi32(i), f) end
local function durU(i) for _ in next, NOJIT do end local d = fimU(i, c("9c28c8")); if d <= 0 then return IMM.D001 end return d end
local function mph(C) for _ in next, NOJIT do end
    local v = C.x50
    return f32(f32(sqrt(f32(f32(f32(v[1] * v[1]) + f32(v[2] * v[2])) + f32(v[3] * v[3])))) * c("9c583c"))
end
M.mph = mph
local function clampMix(v) for _ in next, NOJIT do end if v > 0 then if v > 0x7FFF then return 0x7FFF end return v end return 0 end
local function shActive(Sh) for _ in next, NOJIT do end return Sh ~= nil and Sh.x34 ~= 0 end

-- a class whose getters (G) are read as fields
local function class(getters) for _ in next, NOJIT do end
    local cl = {}
    cl.__index = function(t, k) for _ in next, NOJIT do end
        local g = getters[k]
        if g then return g(t) end
        return cl[k]
    end
    return cl
end
local function base(self, id) for _ in next, NOJIT do end self.id = id; self.x1C = id; self.ms = nil; self.S = nil end
local function setf(self, ch, v) for _ in next, NOJIT do end if self.ms then self.ms:set(ch, toi32(v)) end end
local function getf(self, ch) for _ in next, NOJIT do end if self.ms then return toi32(self.ms:get(ch)) end return 0 end

-- ---------------------------------------------------------------- SFXCTL_Engine (ctor 0x519180)
local E = class({ C = function(t) for _ in next, NOJIT do end return t.S.x34 end, x5C = function(t) for _ in next, NOJIT do end return t.a50.avg end, xAC = function(t) for _ in next, NOJIT do end return t.aA0.avg end,
    xEC = function(t) for _ in next, NOJIT do end return t.rD8.out end, x108 = function(t) for _ in next, NOJIT do end return t.rF4.out end, x1CC = function(t) for _ in next, NOJIT do end return t.k158.out end })
M.Engine = E
function E.new(env) for _ in next, NOJIT do end
    local self = setmetatable({ tag = "E" }, E)
    base(self, 0x20040)
    self.env = env
    self.x20 = 0; self.sh = nil; self.at = nil; self.p = nil; self.c3d = nil
    self.x40 = { 0, 0, 0 }
    self.a50 = UT.AvgWindow(3); self.a78 = UT.AvgWindow(0); self.aA0 = UT.AvgWindow(2)
    self.xC8 = 0; self.xCC = 0; self.xD0 = 0; self.xD4 = 0; self.xD5 = 0
    self.rD8 = UT.Ramp(); self.rD8:set(0, IMM.D0001, 0, 0, 0, 0, 0)
    self.rF4 = UT.Ramp(); self.rF4:set(0, IMM.D0001, 1, 1, 0, 1, 0)
    self.x110 = 0; self.x114 = 0; self.x118 = 0; self.x11C = 0; self.x120 = 0
    self.x124 = 0; self.x128 = 0; self.x12C = 0; self.x130 = 0; self.x134 = 0; self.x138 = 0
    self.x13C = 0; self.x140 = 0; self.x144 = 0; self.x148 = 0; self.x14A = 0; self.x14C = 0
    self.x150 = 0; self.x154 = 1
    self.k158 = UT.KeyRamp(); self.k158:add(0, 0, 0, 0)
    return self
end
E.set, E.get = setf, getf
function E:vf30() for _ in next, NOJIT do end end
function E:vf44() for _ in next, NOJIT do end return self.x118 end
function E:vf48() for _ in next, NOJIT do end return self.x120 end
function E:vf4C() for _ in next, NOJIT do end return self.x124 end
function E:vf50() for _ in next, NOJIT do end return self.x128 end
function E:hook(o) for _ in next, NOJIT do end
    if o.tag == "Sh" then self.sh = o elseif o.tag == "AT" then self.at = o elseif o.tag == "P" then self.p = o else self.c3d = o end
end
function E:attach(S) for _ in next, NOJIT do end self.S = S; self.x20 = S:vf40() end
function E:vf1C() for _ in next, NOJIT do end
    local C = self.C
    self.x12C = 0x96; self.x130 = 0
    self.a50:reset(0); self.aA0:reset(0); self.a78:reset(0)
    self.x11C = 0; self.x138 = 0; self.x13C = 0; self.x140 = 0; self.x144 = 0
    self.x148 = 0; self.x14A = 0; self.x14C = 0; self.x134 = 0x5DC0
    self.c3d:setPos(self.x40); self.c3d:setVel(C.x50); self.c3d:setMat(C.x10)
    self.x150 = toi32(self.env.ticks)
    local k = self.S:vf40()
    if k == 1 then self:set(0, 0x2AAA) elseif k == 2 then self:set(0, 0x5554) elseif k == 3 then self:set(0, 0x7FFF) else self:set(0, 0) end
    self.xC8 = 0
    self.xCC = 0
end
-- update vf24 0x5107D0(dt)
function E:vf24(dt) for _ in next, NOJIT do end
    local S, C, env = self.S, self.C, self.env
    self:set(3, 0)
    self:set(2, S.xC0:u16(0x22)); self:set(5, S.xC0:u16(0x24)); self:set(4, S.xC0:u16(0x20))
    self.c3d:setMat(C.x10)
    local Mx = C.x10
    self.x40[1] = f32(Mx[13]); self.x40[2] = f32(Mx[14]); self.x40[3] = f32(Mx[15])
    local u = S3.norm3(Mx[1], Mx[2], Mx[3])
    local o
    if S.x14 == 3 or S.x14 == 4 then local k = c("9cacc0"); o = { f32(u[1] * k), f32(u[2] * k), f32(u[3] * k) }
    elseif S.x14 == 0xC or S.xB4 == 1 then o = { f32(u[1] + u[1]), f32(u[2] + u[2]), f32(u[3] + u[3]) }
    else local k = c("9cacb8"); o = { f32(u[1] * k), f32(u[2] * k), f32(u[3] * k) } end
    self.x40[1] = f32(o[1] + self.x40[1]); self.x40[2] = f32(o[2] + self.x40[2]); self.x40[3] = f32(o[3] + self.x40[3])
    local b = 0
    if C.x21C == 0 and self.at.x80 == 0 then b = self:vf44() > c("9caca8") and 0 or 1 end
    self.x138 = b
    self:vf54(dt); self:f508190(dt); self:vf34(dt); self:vf38(dt); self:vf3C(dt); self:f508090(); self:vf40(dt)
    C.x244 = S.x70
    if (C.x1C4 == 1 or C.x1C4 == 2) and self.x130 == 0 then
        self.x130 = 1
        if env.moment then env.moment(C.x1C4 == 2 and 0xBAE41D1B or 0xBC2DFA2F) end
    end
    local ticks = toi32(env.ticks)
    if f32(C.xA4 * c("9c24a4")) > c("9c2874") or f32(C.x08 * c("9cacd0")) < S.x70 or S.x6C > c("9c2938") then self.x150 = ticks end
    local e = fim(toi32(ticks - self.x150), c("9c2664"))
    self:set(6, (e > c("9cac4c") and C.x21C == 0) and 0x7FFF or 0)
end
-- vf54 0x508320(dt): shift wobble
function E:vf54(dt) for _ in next, NOJIT do end
    local Sh = self.sh
    local a, b, cc, p1, p2, p3 = 0, 0, 0, 0, 0, 0
    if shActive(Sh) then a = Sh.x3C; b = Sh.x44; cc = Sh.x4C; p1 = Sh.x40; p2 = Sh.x48; p3 = Sh.x50
    else self.x13C = 0; self.x14C = 0x4097; self.x140 = 0; self.x148 = 0x4097; self.x144 = 0; self.x14A = 0x4097 end
    local function lim(p) for _ in next, NOJIT do end if p > 1 then if p > 10000 then return 10000 end return p end return 1 end
    p3 = lim(p3); p2 = lim(p2); p1 = lim(p1)
    local function phase(p, ph) for _ in next, NOJIT do end
        local q = UT.ftol(f32(f32(dt / fim(p, c("9c28c8"))) * c("9cb78c")))
        return band(ph - q, 0xFFFF) % 0xFFFF
    end
    if cc ~= 0 then self.x148 = phase(p3, self.x148); self.x140 = UT.mulRound(UT.sin16(self.x148), cc) end
    if b ~= 0 then self.x14A = phase(p2, self.x14A); self.x144 = UT.mulRound(UT.sin16(self.x14A), b) end
    if a ~= 0 then self.x14C = phase(p1, self.x14C); self.x13C = UT.mulRound(UT.sin16(self.x14C), a) end
end
-- 0x508190(dt): the engine-start blip
function E:f508190(dt) for _ in next, NOJIT do end
    self:set(1, 0)
    self.k158:step(dt)
    if self.x154 == 0 then return end
    local R = self.env.seed
    local n = toi32(UT.randInt(100, R) + 0x19)
    local x = f32(UT.randFloat(IMM.F100, R) + c("9cacdc"))
    self.k158:reset()
    self.k158:add(0, x, n, 5)
    self.k158:add(x, 0, n, 5)
    self.x154 = 0
    self:set(1, 0x7FFF)
end
-- vf34 0x510DF0(dt): rpm
function E:vf34(dt) for _ in next, NOJIT do end
    local S, C, Sh, AT = self.S, self.C, self.sh, self.at
    local bs
    if shActive(Sh) then bs = Sh.x98
    elseif AT and AT.x80 ~= 0 then bs = AT.x40
    else bs = S.x60 end
    if self.x138 ~= 0 and Sh.x34 == 0 then
        local r, e = S.x60, self:vf44()
        local hi = f32(e + c("9c33c4"))
        if r > hi then bs = hi
        else
            local lo = f32(e - c("9caca4"))
            bs = r < lo and lo or r
        end
    end
    bs = f32(bs)
    self.x11C = self.x118
    local nv = f32(f32(f32(bs + self.x140) + self.x1CC) + self.x140)
    self.x118 = nv
    self.x120 = f32(f32(self.x120 * c("9cb6b0")) + f32(nv * c("9c28c0")))
    local v
    if Sh.x34 == 2 or Sh.x34 == 1 then v = Sh.x15C
    elseif AT.x80 == 1 then v = S.x60
    elseif self.xD4 ~= 0 then
        if self.x110 ~= 0 then
            self.x114 = UT.rateLimit(self.x114, IMM.F200, IMM.F50)
            if self.x114 == c("9cbba0") then self.x110 = 0 end
        else
            self.x114 = UT.rateLimit(self.x114, 0, IMM.F50)
            if self.x114 == c("9c248c") then self.x110 = 1 end
        end
        v = f32(bs - self.x114)
    else v = bs end
    self.aA0:add(v); self.aA0:recompute()
    local k = f32(f32(self.xAC - c("9cad08")) * c("9cbb9c"))
    if C.x21C ~= 0 then S.x70 = k; return end
    if self.xCC ~= 0 then S.x70 = f32(C.x1B8); return end
    if not (self.xC8 > c("9c248c")) then S.x70 = k; return end
    local t = f32(self.xC8 - dt)
    self.xC8 = t
    if t < c("9c248c") then self.xC8 = 0 end
    local w = f32(f32(c("9cacb4") - self.xC8) * c("9cbb98"))
    S.x70 = f32(f32(f32(k - C.x1B8) * w) + C.x1B8)
end
-- vf38 0x508290: throttle average
function E:vf38(dt) for _ in next, NOJIT do end
    local Sh, AT = self.sh, self.at
    if shActive(Sh) then self.a50:reset(Sh.x7C)
    elseif AT.x80 ~= 0 then self.a50:reset(AT.x78)
    else self.a50:add(self.S.x5C) end
    self.a50:recompute()
    local t = f32(self.x144 + self.x5C)
    self.x124 = t
    self.x128 = f32(f32(t * c("9c28c0")) + f32(self.x128 * c("9cb6b0")))
end
-- vf3C 0x508240: volume
function E:vf3C(dt) for _ in next, NOJIT do end
    self.xD0 = 0x7FFF
    if shActive(self.sh) then self.xD0 = toi32(0x7FFF - UT.ftol(f32(self.sh.xB4 * c("9cb788")))) end
    self.xD0 = toi32(self.xD0 + UT.ftol(self.x13C))
end
-- 0x508090: +0x134 filter cutoff from the 3DCarPos distance
function E:f508090() for _ in next, NOJIT do end
    local S, ms = self.S, self.c3d.ms
    local v = ms and toi32(ms:get((S.x14 == 3 or S.x14 == 4) and 0 or 1)) or 0
    local u = f32(f32(f32(fim(v, c("9c2938")) - c("9cb784"))) * c("9cb780"))
    if not (u > c("9c248c")) then u = c("9c248c") elseif c("9c2478") < u then u = c("9c2478") end
    local y = UT.mbToLin(UT.curve(6, UT.ftol(f32(u * c("9cb77c"))), 1))
    local r = UT.ftol(f32(f32(fim(y, c("9c8804")) * c("9cb778")) + c("9cacac")))
    self.x134 = clampMix(r)
end
-- vf40 0x510C30(dt): rev limiter
function E:vf40(dt) for _ in next, NOJIT do end
    local S, C, Sh = self.S, self.C, self.sh
    self.xD5 = self.xD4
    if S.x14 == 3 then return end
    local on0 = self.xD4
    if on0 == 0 and not shActive(Sh) and S.x68 ~= C.x1D8 and self:vf44() > c("9cacf8") then
        self.xD4 = 1
        local g = UT.linMap(KS.GEAR_TABLE, f32(toi32(S.x68)))
        self.rF4:start(self.x108, IMM.R15, f32(f32(g * self.x108) * c("9c33ac")), 0)
        self.rD8:start(self.xEC, IMM.R85, f32(f32(f32(c("9c2478") - self.xEC) * g) * c("9cbb94")), 0)
        self.x110 = 1; self.x114 = 0
    elseif on0 ~= 0 then
        local e = self:vf44()
        if (e < c("9cacf8") or shActive(Sh)) and self.xD4 ~= 0 then
            self.rF4:start(self.x108, IMM.ONE, f32(f32(c("9c2478") - self.x108) * c("9c2930")), 0)
            self.xD4 = 0
            self.rD8:start(self.xEC, 0, f32(self.xEC * c("9c2930")), 0)
        end
    end
    self.rF4:step(dt); self.rD8:step(dt)
end

-- ---------------------------------------------------------------- SFXCTL_Physics (ctor 0x519780)
local P = class({ C = function(t) for _ in next, NOJIT do end return t.S.x34 end, x5C = function(t) for _ in next, NOJIT do end return t.a50.avg end })
M.Physics = P
function P.new(env) for _ in next, NOJIT do end
    local self = setmetatable({ tag = "P" }, P)
    base(self, 0x20000)
    self.env = env
    self.x20 = 0
    self.a50 = UT.AvgWindow(2); self.a50:reset(0)
    self.x88 = 1; self.x8C = 1; self.xB4 = 1; self.x48 = 0; self.x44 = 0; self.x7C = 0
    self.x28 = IMM.F1000; self.x3C = 0; self.x40 = 0; self.xA8 = 0; self.xB0 = 0; self.xAC = 0
    self.xC4 = IMM.F1000; self.xC8 = 0; self.x90 = nil; self.x9C = 0; self.xA0 = 0; self.xB8 = 0
    self.x34 = IMM.F10000; self.xA4 = -1
    self.x2C = 0; self.x30 = 0; self.x38 = 0; self.x4C = 0; self.x78 = 0; self.x80 = 0; self.x84 = 0
    return self
end
P.set, P.get = setf, getf
function P:vf34() for _ in next, NOJIT do end return self.x3C end
function P:hook() for _ in next, NOJIT do end end
function P:attach(S) for _ in next, NOJIT do end self.S = S; S.x58 = self end
function P:vf1C() for _ in next, NOJIT do end
    local S, C = self.S, self.C
    self.x40 = C.x00; self.x34 = C.x04; self.x30 = C.x08
    self.x38 = f32(C.x0C)
    self.x78 = 0
    self.x2C = f32(f32(C.x0C / self.x34) * c("9cb844"))
    self.x90 = S.xD0:field(0x07E3C833, 0)
    if C.x1DC.truck ~= 0 and C.x1DC.truck ~= false then self:set(0xB, 0x7FFF) end
end
function P:vf24(dt) for _ in next, NOJIT do end
    local S, C = self.S, self.C
    self.x8C = self.x88; self.x88 = toi32(C.x1CC); self.x48 = self.x44
    if C.x254 == 2 then
        self.a50:add(f32(C.x250 - self.x4C))
        self.x4C = f32(C.x250)
        self.a50:recompute()
        if self.x5C > c("9c2914") and self.x78 < c("9c248c") then self.x44 = UT.rateLimit(self.x44, IMM.F100, IMM.F50)
        else
            if self.x5C < c("9c248c") then self.x78 = IMM.HALF end
            self.x78 = f32(self.x78 - dt)
            self.x44 = UT.rateLimit(self.x44, c("9c248c"), c("9c2930"))
        end
    else self.x44 = f32(C.x1BC * c("9c2c44")) end
    if self.x44 > c("9cad0c") then
        if self.x7C == 0 then self.x7C = 1; self.x84 = S.x3C end
    elseif self.x7C ~= 0 then self.x7C = 0; self.x80 = S.x3C end
    self.x3C = UT.rateLimit(self.x3C, self.x44, c("9c2c44"))
    local r = f32(C.x1B8)
    if S.x14 == 2 and self.x90 then
        local Q = self.x90
        r = UT.bezier1(r, { [0] = Q:f32(4), Q:f32(0x14), Q:f32(0x24), Q:f32(0x34) })
    end
    self.x28 = f32(f32(r * c("9cbed4")) + c("9cad08"))
    S.x5C = self.x3C; S.x60 = self.x28; S.x64 = self.x7C ~= 0 and 1 or 0; S.x68 = self.x88; S.x6C = self.x44
end
-- vf30 0x512870: mix inputs
function P:vf30() for _ in next, NOJIT do end
    local S, C = self.S, self.C
    local function sp() for _ in next, NOJIT do end
        local v = C.x50
        return f32(sqrt(f32(f32(f32(v[1] * v[1]) + f32(v[2] * v[2])) + f32(v[3] * v[3]))))
    end
    for _, e in ipairs({ { 0, "9c5a78" }, { 1, "9cbc14" }, { 2, "9c2938" }, { 3, "9cbc10" } }) do for _ in next, NOJIT do end
        local x = abs(f32(sp() * c("9c583c")))
        self:set(e[1], clampMix(UT.ftol(f32(f32(x * c(e[2])) * c("9c8800")))))
    end
    self:set(4, clampMix(UT.ftol(f32(f32(f32(c("9cb844") - S.x60) * c("9cbb9c")) * c("9c8800")))))
    if self.ms then self:set(10, self.x7C ~= 0 and 0x7FFF or 0) end
    local n = 0
    for _, w in ipairs(C.wheels) do for _ in next, NOJIT do end if w.x10 ~= 0 then n = n + 1 end end
    if self.ms then self:set(5, UT.ftol(f32(n * c("9c8800")))) end
    local b = toi32(S.xB4)
    local t = b == 1 and 0xFA0 or ((b >= 2 and b <= 4) and 0x7FFF or 0)
    local cur = self.ms and self:get(6) or 0
    local hi = toi32(cur + 0x3FFF)
    if t > hi then t = hi
    else local lo = toi32(cur - 0x3FFF); if t < lo then t = lo end end
    self:set(6, t)
    self:set(8, 0)
    self:set(7, 0)
end

-- ---------------------------------------------------------------- SFXCTL_Shifting (ctor 0x5077D0)
local Sh = class({ C = function(t) for _ in next, NOJIT do end return t.S.x34 end, x7C = function(t) for _ in next, NOJIT do end return t.r68.out end, x98 = function(t) for _ in next, NOJIT do end return t.r84.out end,
    x9C = function(t) for _ in next, NOJIT do end return t.r84.done end, xB4 = function(t) for _ in next, NOJIT do end return t.rA0.out end, x120 = function(t) for _ in next, NOJIT do end return t.r10C.out end,
    x124 = function(t) for _ in next, NOJIT do end return t.r10C.done end, x13C = function(t) for _ in next, NOJIT do end return t.r128.out end, x140 = function(t) for _ in next, NOJIT do end return t.r128.done end,
    x15C = function(t) for _ in next, NOJIT do end return t.r148.out end, xF4 = function(t) for _ in next, NOJIT do end return t.pts[7][1] end, P = function(t) for _ in next, NOJIT do end return t.e.p end,
    L = function(t) for _ in next, NOJIT do end return t.S.xF0 end })
M.Shifting = Sh
function Sh.new(env) for _ in next, NOJIT do end
    local self = setmetatable({ tag = "Sh" }, Sh)
    base(self, 0x20020)
    self.env = env
    self.x20 = 0; self.e = nil; self.x30 = nil
    self.x28 = 0; self.x29 = 0; self.x2A = 0; self.x2B = 0; self.x2C = 0; self.x2D = 0; self.x2E = 0
    self.x34 = 0; self.x38 = 0; self.x3C = 0; self.x40 = 0; self.x44 = 0; self.x48 = 0; self.x4C = 0; self.x50 = 0
    self.x54 = 0; self.x58 = 0; self.x5C = 0; self.x60 = 0; self.x64 = 0
    self.r68 = idleRamp(); self.r84 = idleRamp(); self.rA0 = idleRamp()
    self.pts = {}
    for i = 1, 7 do for _ in next, NOJIT do end self.pts[i] = { 0, 0 } end
    self.xFC = 0; self.x100 = 0; self.x102 = 0; self.x104 = 0; self.x108 = 0
    self.r10C = idleRamp(); self.r128 = idleRamp(); self.x144 = 0; self.r148 = idleRamp()
    return self
end
Sh.set, Sh.get = setf, getf
function Sh:hook(o) for _ in next, NOJIT do end self.e = o end
function Sh:attach(S) for _ in next, NOJIT do end
    self.S = S
    self.x20 = toi32(S.xB0); self.x30 = S
    self.x108 = math.fmod(toi32(S.xB0), 2)
end
function Sh:vf1C() for _ in next, NOJIT do end
    self.x3C = 0; self.x40 = 0; self.x44 = 0; self.x48 = 0; self.x4C = 0; self.x50 = 0
    self.x34 = 0; self.x38 = 0; self.x144 = 0
    self.x54 = 0; self.x2D = 0; self.x2E = 0; self.x58 = 1; self.x5C = 0; self.x60 = 0; self.x108 = 0
    self.x2C = 0; self.x2B = 0; self.x104 = 0
end
function Sh:reset() for _ in next, NOJIT do end self.x144 = 0; self.x3C = 0; self.x40 = 0; self.x44 = 0; self.x48 = 0; self.x4C = 0; self.x50 = 0; self.x34 = 0; self.x38 = 0 end
-- a curve element as 4 rows of 4 floats (0-based [row][col])
function Sh:curveOf(fk, i) for _ in next, NOJIT do end
    local D = self.L:field(fk, i)
    local Pm = {}
    for r = 0, 3 do for _ in next, NOJIT do end local row = {}; for k = 0, 3 do for _ in next, NOJIT do end row[k] = D:f32(16 * r + 4 * k) end; Pm[r] = row end
    return Pm
end
function Sh:scale(i, o) for _ in next, NOJIT do end return self.L:field(0xF2D90101, i):s16(o) end
function Sh:setGraph(Pm, xs, ys) for _ in next, NOJIT do end self.pts = UT.graphFromCurve(Pm, 7, f32(xs), f32(ys)) end
function Sh:instantY(x) for _ in next, NOJIT do end
    local y = UT.clamp(f32(UT.graphAt(self.pts, x) + self.x102), IMM.F1000, IMM.F10000)
    self.r84:start(y, y, 0, 0)
end
function Sh:swapE() for _ in next, NOJIT do end
    local Eo = self.e
    local r = Eo.x11C
    self.x64 = r
    local old = Eo.x118
    Eo.x118 = r
    Eo.x11C = old
    Eo.x120 = f32(f32(r * c("9c28c0")) + f32(Eo.x120 * c("9cb6b0")))
end
function Sh:vf24(dt) for _ in next, NOJIT do end
    self.x2C = 0; self.x2B = 0; self.x28 = 0; self.x29 = 0; self.x2A = 0
    local Pp = self.P
    if Pp.x88 > Pp.x8C then self:f50FF90()
    elseif Pp.x88 < Pp.x8C then self:f510290() end
    self:f518940(dt)
end
-- 0x50FF90: upshift
function Sh:f50FF90() for _ in next, NOJIT do end
    local Pp, L, env = self.P, self.L, self.env
    self:reset()
    if Pp.x28 < c("9c77b8") then return end
    self.x34 = 1; self.x38 = 1
    self:swapE()
    self.x60 = env.clock
    self:setGraph(self:curveOf(0xF040E6B0, 0), self:scale(0, 2), self:scale(0, 0))
    self.xFC = 0; self.x100 = 0
    self.x102 = band(UT.ftol(self.x64), 0xFFFF)
    self.r84:set(0, IMM.D001, self.x64, self.x64, 0, self.x64, 0)
    self.rA0:set(0, IMM.D0001, 0, 0, 0, 0, 0)
    local t = Pp:vf34()
    self.r68:set(0, IMM.D01, t, 0, 0, t, 0)
    local T = L:count(0xF2D90101) == 1 and self:scale(0, 2) or (self:scale(1, 2) + self:scale(0, 2))
    local to = f32(self.x64 - c("9cbb8c"))
    local n = UT.ftol(f32(L:s16(0x56) + T))
    self.r148:set(0, durU(n), self.x64, to, 5, self.x64, 0)
    self.x5C = f32(env.clock + L:f32(0x2C))
    self.x54 = 1; self.x58 = 1; self.x29 = 1
end
-- 0x510290: downshift
function Sh:f510290() for _ in next, NOJIT do end
    local Pp, L, env = self.P, self.L, self.env
    if Pp.x88 == 1 then return end
    self:reset()
    self.x34 = 4; self.x38 = 4
    self:swapE()
    self.x60 = env.clock
    local t = Pp:vf34()
    self.r68:set(0, IMM.D005, t, 0, 0, t, 0)
    local d = f32(self.x64 - UT.u32f(L:i32(0x40)))
    local to
    if not (d > c("9cad08")) then to = c("9cad08")
    else to = c("9cb844") < d and c("9cb844") or d end
    self.r84:set(0, durU(L:i32(0x38)), self.x64, to, 0, self.x64, 0)
    self.rA0:set(0, IMM.D0001, 0, 0, 0, 0, 0)
    self.x5C = f32(env.clock + L:f32(0x08))
    if Pp.x28 > c("9c77b8") then self.x54 = 1 end
    self.x58 = 0
end
-- 0x5104E0: wobble ramps (gear < 7)
function Sh:f5104E0() for _ in next, NOJIT do end
    local Pp, L = self.P, self.L
    local g = Pp.x88
    if g >= 7 then return end
    local f = g == 3 and c("9cac94") or g == 4 and c("9cacb4") or g == 5 and c("9cac9c") or g == 6 and c("9caca0") or c("9c2478")
    self.x144 = 1
    local a = UT.mulRound(UT.u32f(L:i32(0x10)), f)
    self.r10C:set(0, durU(L:i32(0x20)), a, 0, 0, a, 0)
    local b = f32(UT.u32f(L:i32(0x14)))
    self.r128:set(0, durU(L:i32(0x50)), b, 0, 0, b, 0)
end
function Sh:f510450(dt) for _ in next, NOJIT do end
    if self.x144 == 0 then return end
    self.r10C:step(dt); self.r128:step(dt)
    if self.r10C.done ~= 0 then self:reset(); return end
    self.x4C = UT.ftol(self.x120); self.x50 = self.L:i32(0x4C)
    self.x3C = UT.ftol(self.x13C); self.x40 = self.L:i32(0x3C)
end
-- 0x518940(dt): the shift state machine
function Sh:f518940(dt) for _ in next, NOJIT do end
    local Pp, Eo, L, C, S, env = self.P, self.e, self.L, self.C, self.S, self.env
    local G = env.g
    if env.clock > self.x5C and self.x54 ~= 0 then self.x28 = 1; self.x54 = 0 end
    self.x2D = Pp.x88 == 0 and 1 or 0
    if C.x21C == 0 then
        local ticks = toi32(env.ticks)
        local e = fim(toi32(ticks - self.x104), c("9c2664"))
        if G.a8dd20 == 0 then G.a8dd20 = 1; G.a8dd1c = C.x80 end
        local set = false
        if not (C.x80 < c("9c2478")) and C.x80 == C.x80 and self.x2E == 0 then
            if e > c("9c2478") and G.a8dd1c == 0 and mph(C) > c("9c2874") then self.x2E = 1; set = true end
        end
        if not set and self.x2E ~= 0 then
            self.x104 = ticks
            if C.x80 == 0 then self.x2E = 0 end
        end
        G.a8dd1c = C.x80
    end
    self.x38 = 0
    if self.x34 == 0 then return end
    self:f50FEE0(dt); self:f50FE60(dt); self.rA0:step(dt); self:f510450(dt)
    local ms = f32(dt * c("9cad08"))
    self.xFC = f32(ms + self.xFC)
    local st = self.x34
    if st == 1 then
        if not (self.xFC > self.xF4) then self:instantY(self.xFC); return end
        self.x100 = band(self.x100 + 1, 0xFF)
        local seg = self.x100
        if seg < L:count(0xF2D90101) then
            self:setGraph(self:curveOf(0xF040E6B0, seg), self:scale(seg, 2), self:scale(seg, 0))
            self.xFC = ms
            self.x102 = band(UT.ftol(self.x98), 0xFFFF)
            self:instantY(ms)
            return
        end
        self.x34 = 2; self.x38 = 2
        self:setGraph(self:curveOf(0x68DA6275, 0), L:s16(0x56), L:s16(0x54))
        self.xFC = 0
        self.x102 = band(UT.ftol(Pp.x28), 0xFFFF)
        self:instantY(0)
        local g = toi32(S.x68 - 2)
        if g > 0 then if g > 3 then g = 3 end else g = 0 end
        local ms2 = f32(KS.SHIFT_N[g])
        local to = Pp:vf34()
        self.r68:start(f32(Pp:vf34() * KS.SHIFT_K[g]), to, ms2, 0)
        self.rA0:start(L:f32(0xC), 0, f32(UT.u32f(L:i32(0x1C))), 0)
        self:f5104E0()
        self:f510450(dt)
        self.x2A = 1
    elseif st == 2 then
        if self.xFC > self.xF4 then self.x34 = 3; self.x38 = 3; return end
        self.x102 = band(UT.ftol(Pp.x28), 0xFFFF)
        self:instantY(self.xFC)
    elseif st == 3 then
        if self.x124 ~= 0 and self.x140 ~= 0 then self:reset(); return end
        if self.x144 == 0 then self:reset() end
    elseif st == 4 then
        if self.x9C == 0 then return end
        self.x34 = 5; self.x38 = 5
        local n = L:i32(0x18)
        if Pp.x88 < 3 then n = UT.ftol(fim(n, c("9cacb4"))) end
        local f = Eo:vf44() < c("9cad7c") and 0 or IMM.ONE
        local to = UT.clamp(f32(fimU(L:i32(0x48), f) + Pp.x28), IMM.F1000, IMM.F10000)
        self.r84:start(Eo:vf44(), to, f32(n), 5)
        self.r68:start(Eo:vf4C(), f32(KS.DOWN_TH * f), f32(KS.DOWN_MS), 0)
    elseif st == 5 then
        if self.x9C == 0 then return end
        self.x34 = 6; self.x38 = 6
        local n = L:i32(0x28)
        if Pp.x88 < 3 and self.x20 <= 1 then n = UT.ftol(fim(n, c("9cacb4"))) end
        local f = Eo:vf44() < c("9cad7c") and 0 or IMM.ONE
        local to = f32(Eo:vf44() - fimU(L:i32(0x30), f))
        self.r84:start(Eo:vf44(), to, f32(n), 0)
        self.r68:start(f32(KS.DOWN_TH * f), 0, f32(KS.DOWN_MS), 0)
    elseif st == 6 then
        if self.x9C == 0 then return end
        self.x34 = 7; self.x38 = 7
        local x = Pp.x28
        local a = abs(f32(f32(Eo:vf44() - x) * L:f32(0x24)))
        local n = UT.ftol(UT.clamp(a, 0, IMM.F800))
        self.r84:start(Eo:vf44(), x, f32(n), 5)
        self.r68:start(0, Pp:vf34(), IMM.F60, 0)
    elseif st == 7 then
        if self.x9C ~= 0 then self:reset() end
    end
end
function Sh:vf30() for _ in next, NOJIT do end
    if self.ms then
        self:set(0, self.x34 == 1 and 0x7FFF or 0)
        self:set(1, self.x38 == 2 and 0x7FFF or 0)
    end
    local d = self.x34 >= 4 and self.x34 <= 7
    self:set(2, d and 0x7FFF or 0)
end
function Sh:f50FEE0(dt) for _ in next, NOJIT do end
    local Pp = self.P
    if self.r148.done == 0 then self.r148:track(dt, Pp.x28) end
    local s = self.x34
    if s == 3 or s == 7 then self.r84:track(dt, Pp.x28)
    elseif s >= 1 and s <= 7 then self.r84:step(dt) end
end
function Sh:f50FE60(dt) for _ in next, NOJIT do end
    local s = self.x34
    if s == 2 or s == 3 or s == 7 then self.r68:track(dt, self.P:vf34())
    elseif s >= 1 and s <= 7 then self.r68:step(dt) end
end

-- ---------------------------------------------------------------- SFXCTL_AccelTrans (ctor 0x508760)
local AT = class({ C = function(t) for _ in next, NOJIT do end return t.S.x34 end, x40 = function(t) for _ in next, NOJIT do end return t.r2C.out end, x44 = function(t) for _ in next, NOJIT do end return t.r2C.done end,
    x5C = function(t) for _ in next, NOJIT do end return t.r48.out end, x78 = function(t) for _ in next, NOJIT do end return t.r64.out end, x7C = function(t) for _ in next, NOJIT do end return t.r64.done end,
    I = function(t) for _ in next, NOJIT do end return t.S.x110 end, P = function(t) for _ in next, NOJIT do end return t.e.p end })
M.AccelTrans = AT
function AT.new(env) for _ in next, NOJIT do end
    local self = setmetatable({ tag = "AT" }, AT)
    base(self, 0x20030)
    self.env = env
    self.x20 = 0; self.e = nil; self.sh = nil
    self.r2C = idleRamp(); self.r48 = idleRamp(); self.r64 = idleRamp()
    self.x80 = 0; self.x84 = 0; self.x88 = 0; self.x89 = 0; self.x90 = 0
    return self
end
AT.set, AT.get = setf, getf
function AT:vf30() for _ in next, NOJIT do end end
function AT:hook(o) for _ in next, NOJIT do end if o.tag == "E" then self.e = o else self.sh = o end end
function AT:attach(S) for _ in next, NOJIT do end self.S = S; self.x20 = S:vf40() end
function AT:vf1C() for _ in next, NOJIT do end self.x84 = 0; self.x80 = 0; self.x88 = 0; self.x89 = 0; self.x90 = 0 end
local function mphS(S) for _ in next, NOJIT do end return mph(S.x34) end
function AT:vf24(dt) for _ in next, NOJIT do end
    local S = self.S
    if S.x14 == 3 then return end
    local old = self.x88
    self.x90 = 0; self.x89 = old; self.x88 = S.x64 ~= 0 and 1 or 0; self.x90 = 0
    if self.x88 ~= 0 then
        if old == 0 then
            if self:f5116F0() then self:f508940()
            elseif self:f508A30() then self:f5088B0() end
        end
    elseif self.x89 ~= 0 and self:f508AC0() then self.sh.x2C = 1 end
    self:f5114F0(dt)
end
function AT:f5116F0() for _ in next, NOJIT do end
    local S, Pp = self.S, self.P
    if mphS(S) > c("9cad80") then return false end
    if f32(S.x6C - Pp.x48) < c("9cad0c") then return false end
    if S.x58.xB0 ~= 0 then return false end
    if self.x80 ~= 0 then return false end
    if self.sh and shActive(self.sh) then return false end
    if S.x68 ~= 2 then return false end
    if S.x60 > c("9cad7c") then return false end
    return true
end
function AT:f508940() for _ in next, NOJIT do end
    local S, I = self.S, self.I
    self.x84 = self.env.clock; self.x80 = 2
    local from = S.x60
    local to = f32(UT.u32f(I:i32(8)) + S.x60)
    self.r2C:set(0, durU(I:i32(0)), from, to, 0, from, 0)
    self.r48:set(0, durU(I:i32(0)), 0, I:f32(0xC), 0, 0, 0)
    self.r64:set(0, IMM.D001, S.x5C, S.x5C, 0, S.x5C, 0)
end
function AT:f508A30() for _ in next, NOJIT do end
    local S, Pp = self.S, self.P
    if f32(S.x6C - Pp.x48) < c("9cad0c") then return false end
    if self.x80 ~= 0 then return false end
    if self.sh and shActive(self.sh) then return false end
    if S.x60 < c("9c77b8") then return false end
    if f32(self.env.clock - self.x84) < c("9cac4c") then return false end
    return self.C.x21C == 1 or S.x68 >= 3
end
function AT:f5088B0() for _ in next, NOJIT do end
    local S = self.S
    local up = f32(S.x60 + c("9cad08"))
    self.r2C:set(0, IMM.HALF, up, S.x60, 5, up, 0)
    self.x80 = 1
    self.r48:set(0, IMM.F02, IMM.F08, 0, 0, IMM.F08, 0)
    self.sh.x2B = 1
    self.r64:set(0, IMM.D001, IMM.F100, IMM.F100, 0, IMM.F100, 0)
    self.x84 = self.env.clock
end
function AT:f508AC0() for _ in next, NOJIT do end
    local S = self.S
    if self.x80 ~= 0 then return false end
    if self.sh and shActive(self.sh) then return false end
    if S.x60 < c("9cb7d0") then return false end
    return S.x68 >= 3
end
function AT:f5114F0(dt) for _ in next, NOJIT do end
    local S, Eo = self.S, self.e
    self.r48:step(dt)
    local s = self.x80
    if s == 1 or s == 3 or s == 4 then self.r2C:track(dt, S.x60)
    elseif s == 2 then self.r2C:step(dt) end
    if s > 0 and s <= 4 then
        self.r64:track(dt, S.x5C)
        if self.r64.done ~= 0 then self.r64:start(S.x5C, S.x5C, 0, 0) end
    end
    if self.x80 == 0 then return end
    if S.x64 == 0 and self.x80 ~= 4 then
        local ms = f32(UT.u32f(self.I:field(0x49FB8CE5, 0):i32(0)))
        self.r2C:start(Eo:vf44(), S.x60, ms, 5)
        self.x80 = 4
        self.r48:start(self.x5C, 0, ms, 0)
    end
    local t = self.x80
    if t == 1 or t == 3 or t == 4 then if self.x44 ~= 0 then self.x80 = 0 end
    elseif t == 2 and self.x44 ~= 0 then
        self.x80 = 3
        local ms = f32(UT.u32f(self.I:i32(4)))
        self.r2C:start(self.x40, S.x60, ms, 0)
        self.r48:start(self.x5C, 0, ms, 0)
    end
end

-- the player controllers of one car state, hooked up as 0x54F230 does; list in the per-frame order
function M.makePlayerControllers(env, S, c3d) for _ in next, NOJIT do end
    local Eo, Sho, ATo, Po = E.new(env), Sh.new(env), AT.new(env), P.new(env)
    Eo:hook(Sho); Eo:hook(ATo); Eo:hook(Po); Eo:hook(c3d)
    Sho:hook(Eo); ATo:hook(Eo); ATo:hook(Sho)
    for _, o in ipairs({ Eo, Sho, ATo, Po }) do for _ in next, NOJIT do end o:attach(S) end
    c3d.x1C = 0x20070
    return { E = Eo, Sh = Sho, AT = ATo, P = Po, c3d = c3d, list = { Eo, c3d, Sho, ATo, Po } }
end
return M
