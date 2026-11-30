--@name NFSC FE screens (c: scroller, scroll bar, icon-scroller screen)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part c (JS lines 1060-1690): the scroller 0x5B19F0, the distance
-- factor 0x5763C0, colour lerps 0x576520 / 0x5764B0, the curve 0x479B20 / 0x6A0470, the scroll bar 0x5A44A0, 0x597580,
-- the icon-scroller screen 0x5B21B0 and FeCustomizeMain 0x85A3F0. The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, rshift, tobit = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift, bit.tobit
local abs, sqrt = math.abs, math.sqrt
local notPorted, fhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.findObj, S.idx, S.has, S.truthy
local setText, setPos, setX, setY, setSize, setPosition = S.setText, S.setPos, S.setX, S.setY, S.setSize, S.setPosition
local setColourARGB, colourARGB, colourStrings, playScript, show, hide = S.setColourARGB, S.colourARGB, S.colourStrings, S.playScript, S.show, S.hide
local topLeft, minCorner, extent, size, isQuadType = S.topLeft, S.minCorner, S.extent, S.size, S.isQuadType
local ONE, HALF, ZERO, ONE5, TICK, THREE = S.ONE, S.HALF, S.ZERO, S.ONE5, S.TICK, S.THREE
local function half(n) for _ in next, NOJIT do end return trunc(n / 2) end            -- the JS's (n / 2 | 0)
local function clearList(t) for _ in next, NOJIT do end for k = #t, 1, -1 do for _ in next, NOJIT do end t[k] = nil end end

-- 0x5763C0(p, c, w, flag)
local function dist(p, c, w, flag) for _ in next, NOJIT do end
    local h = f32(w * HALF)
    local hi, lo = f32(h + c), f32(c - h)
    if p < lo or hi < p then return ZERO end
    local f
    if p < lo or c - ONE5 <= p then
        if not (p > hi) and not (c + ONE5 < p) then return ONE end
        f = (hi - p) / h
    else f = (p - lo) / h end
    if truthy(flag) then return f end
    return sqrt(f)
end
-- 0x576520(t, c1, c2): per channel trunc(c2 x (1 - t) + c1 x t), low byte
local function lerpRGB(t, c1, c2) for _ in next, NOJIT do end
    local u = 1 - t
    local function ch(sh) for _ in next, NOJIT do end return band(trunc(band(rshift(c2, sh), 0xFF) * u + band(rshift(c1, sh), 0xFF) * t), 0xFF) end
    return ch(16), ch(8), ch(0)
end
local function lerpA(t, c1, c2) for _ in next, NOJIT do end return band(trunc(rshift(u32(c2), 24) * (1 - t) + rshift(u32(c1), 24) * t), 0xFF) end   -- 0x5764B0
-- 0x479B20: a new target restarts the curve (state 2)
local function setTarget(c, v) for _ in next, NOJIT do end c.tv = v; if v ~= c.v then c.st = 2 end end
-- 0x6A0470(curve, dt, maxVel, maxAcc)
local function curveStep(c, dt, mv, ma) for _ in next, NOJIT do end
    if c.st ~= 1 then
        if c.st ~= 2 then return end
        c.t = 0
        if c.st2 == 0 then c.st = 1 end
        if ZERO < mv then notPorted("0x69FD30 (curve velocity limit)") end
        local d = f32(c.tv - c.v)
        c.d = c.v; c.c = c.dv
        c.a = f32(f32(c.tdv + c.dv) - f32(d + d))
        c.b = f32(f32(f32(d * THREE) - c.tdv) - f32(c.dv + c.dv))
        if ZERO < ma then notPorted("0x69FD80 (curve acceleration limit)") end
    end
    c.t = f32(dt / c.dur + c.t)
    if ONE < c.t then c.t = 1.0; c.v = c.tv; c.dv = c.tdv; c.st = 0 end
    local t = c.t
    c.v = f32(((t * c.a + c.b) * t + c.c) * t + c.d)
    c.dv = f32((c.b + c.b + t * c.a * THREE) * t + c.c)
end
S.dist, S.lerpRGB, S.lerpA, S.setTarget, S.curveStep = dist, lerpRGB, lerpA, setTarget, curveStep
-- 0x597580(obj, x, y): place by the minimum corner
local function setByMin(o, x, y) for _ in next, NOJIT do end
    if not o then return end
    if not isQuadType(o.type) then notPorted("0x597580 on type " .. o.type) end
    local sz = size(o)
    setPosition(o, { f32(sz[1] * HALF + x), f32(sz[2] * HALF + y), FE.gF(o, 0x24) }, 0)
end
S.setByMin = setByMin

-- ------------------------------------------------------------------ the scroll bar 0x5A44A0
local SB = S.class()
S.ScrollBar = SB
function SB.new(host, pkg, name, vert, b, c) for _ in next, NOJIT do end
    local self = setmetatable({ host = host, vert = vert, b1 = b, b2 = 0, b3 = c, on = 0 }, SB)
    local function F(s) for _ in next, NOJIT do end return findObj(pkg, fhash(name .. s)) end
    self.backing = F("_Backing"); self.handle = F("_Handle"); self.arrow1 = F("_Arrow_1"); self.arrow2 = F("_Arrow_2")
    self.end1 = F("_Backing_End_1"); self.end2 = F("_Backing_End_2")
    self.min = (self.backing and minCorner(self.backing)) or { 0, 0 }
    self.size = (self.backing and extent(self.backing)) or { 0, 0 }
    if not truthy(b) then self.hsize = (self.handle and extent(self.handle)) or { 0, 0 }
    elseif truthy(vert) then self.hsize = { self.size[1], self.size[1] }
    else self.hsize = { self.size[2], self.size[2] } end
    self.pos = { 0, 0 }; self.step = 0
    self.press = { 0, 0 }; self.grab = { 0, 0 }; self.res = 0x2711
    return self
end
-- 0x5B2C80(msg, obj, pkg)
function SB:mouse(msg, obj) for _ in next, NOJIT do end
    self.res = 0x2711
    if truthy(self.b3) then return end
    msg = u32(msg)
    local M = self.host.E.mouse
    local mx, my = M.x, M.y
    if msg == 0x9803F6E2 then
        if band(M.prev, 1) ~= 0 and band(M.cur, 1) == 0 then self.b2 = 0 end
        if self.b2 ~= 0 then self:drag(mx, my) end
        return
    end
    if msg ~= 0xF459B307 then return end
    if obj and obj == self.handle then
        self.b2 = 1; self.press = { f32(mx), f32(my) }
        local m = minCorner(self.handle) or { 0, 0 }
        self.grab = { abs(f32(m[1] - self.press[1])), abs(f32(m[2] - self.press[2])) }
    elseif obj and obj == self.backing then self:pageClick(mx, my) end
end
-- 0x5A49F0
function SB:drag(mx, my) for _ in next, NOJIT do end
    local ax = truthy(self.vert) and 2 or 1
    local m = ax == 2 and my or mx
    local t = f32(m - self.grab[ax])
    local e = (self.handle and extent(self.handle)) or { 0, 0 }
    local hi = f32(f32(self.size[ax] + self.min[ax]) - e[ax])
    local v = t <= self.min[ax] and self.min[ax] or t
    if not (hi > v) then v = hi end
    if self.handle then
        local c = minCorner(self.handle) or { 0, 0 }
        if ax == 2 then setByMin(self.handle, c[1], v) else setByMin(self.handle, v, c[2]) end
    end
    local d = f32(f32(m - self.pos[ax]) - self.grab[ax])
    if d > self.step or not (d > -self.step) then self.res = trunc(f32(d / self.step)) end
end
-- 0x5A4B80
function SB:pageClick(mx, my) for _ in next, NOJIT do end
    local r
    if self.handle then for _, x in ipairs(self.handle.pkg.mouseRecs) do for _ in next, NOJIT do end if x.obj == self.handle then r = x; break end end end
    if not r then return end
    local lx, ly = f32(mx - r.x), f32(my - r.y)
    local e = extent(self.handle) or { 0, 0 }
    local l = truthy(self.vert) and ly or lx
    local w = truthy(self.vert) and e[2] or e[1]
    if l < f32(w * -0.5) then self.res = -10000
    elseif f32(w * HALF) < l then self.res = 10000 end
end
-- 0x5B2C10(a, n, i, j)
function SB:update(a, n, i, j) for _ in next, NOJIT do end
    if j == -1 then j = i end
    if a < n and n ~= 0 then self:show(1); self:layout(a, n, i); self:arrow(self.arrow1, j == 1); self:arrow(self.arrow2, j == n)
    else self:show(0) end
end
-- 0x592DD0
function SB:show(on) for _ in next, NOJIT do end
    on = truthy(on)
    self.on = on and 1 or 0
    local L = { self.backing, self.handle, self.arrow1, self.arrow2 }
    if not on then L[5] = self.end1; L[6] = self.end2 end
    for k = 1, on and 4 or 6 do for _ in next, NOJIT do end
        local o = L[k]
        if o then if on then show(o) else hide(o) end; playScript(o, on and 0x1CA7C0 or 0x16A259) end
    end
end
function SB:arrow(o, at) for _ in next, NOJIT do end if o then playScript(o, u32((at and 0x9144A331 or 0) + 0x6EBBFB68)) end end   -- 0x577140 / 0x577180
-- 0x5A4770(a, n, i)
function SB:layout(a, n, i) for _ in next, NOJIT do end
    local fa, fn = f32(a), f32(n)
    local vert = truthy(self.vert)
    local ax = vert and 2 or 1
    local hl = f32((fa / fn) * self.size[ax])
    if self.handle then local e = extent(self.handle); if not vert then setSize(self.handle, hl, e[2]) else setSize(self.handle, e[1], hl) end end
    local d = fn - fa
    if d < ONE then d = ONE end
    self.step = f32((self.size[ax] - hl) / d)
    local v = f32(self.step * (f32(i) - ONE) + self.min[ax])
    self.pos[ax] = v
    if self.b2 == 0 and self.handle then
        local m = minCorner(self.handle)
        if not vert then setByMin(self.handle, v, m[2]) else setByMin(self.handle, m[1], v) end
    end
end

-- ------------------------------------------------------------------ the scroller (sub-object at screen +0x28)
local SC = S.class()
S.Scroller = SC
-- 0x5B19F0(pkg, master, prefix, region, &kind, &flags, &visible)
function SC.new(screen, pkg, master, prefix, region, kind, flags, visible) for _ in next, NOJIT do end
    local self = setmetatable({}, SC)
    self.screen = screen; self.host = screen.host
    self.list = {}; self.own = self.list
    self.cur = nil; self.f10 = nil
    self.prefix = prefix; self.pkg = pkg; self.region = region
    self.count = 0; self.spacers = 0; self.visible = visible; self.curIndex = 0
    self.frontEnd = nil; self.backStart = nil
    self.scrollbar = SB.new(self.host, pkg, "ScrollBar", 0, 0, 1)
    self.sc = { v = 0, dv = 0, tv = 0, tdv = 0, a = 0, b = 0, c = 0, d = 0, t = 0, dur = 1.0, st = 0, st2 = 1 }
    self.fA4 = 0; self.fA8 = 0; self.fAC = 0; self.fB0 = 0
    self.fC0 = 1; self.fC8 = 0; self.fCC = 0; self.fD0 = 0; self.cursor = 0; self.fD8 = 0; self.fDC = 9.0
    self.fE0 = 1; self.fE1 = 0; self.fE2 = 0; self.fE3 = 0; self.fE4 = 1; self.fE5 = 1
    self.colA = 0xFFFFFFFF; self.colB = 0xFFFFFF; self.colMaster = 0xFFFFFFFF
    self.flags = u32(flags)
    self.regionObj = nil
    self.xOfText = nil; self.xOfShadow = nil; self.ofXText = nil; self.ofXShadow = nil
    self.spacingN = 0; self.spacing = 0
    self.kind = kind; self.stamp = 0; self.f120 = 5.0; self.f124 = 1
    self.master = fhash(master)
    local mo = findObj(pkg, self.master)
    if mo then
        local c = { FE.gI(mo, 0), FE.gI(mo, 4), FE.gI(mo, 8), FE.gI(mo, 12) }
        local a = c[4] == 0 and 0xFF or c[4]
        self.colMaster = u32((((a * 0x100 + c[3]) * 0x100 + c[2]) * 0x100) + c[1])
    end
    return self
end
function SC:vert() for _ in next, NOJIT do end return band(self.flags, 2) ~= 0 end
-- 0x5B1C10 (called by the screen ctor)
function SC:setup() for _ in next, NOJIT do end
    local P = self.pkg
    self.regionObj = findObj(P, fhash(self.region))
    local tl, ex = topLeft(self.regionObj) or { 0, 0 }, extent(self.regionObj) or { 0, 0 }
    self.fCC = tl[1]; self.fD0 = tl[2]
    self.fC4 = ex[1]; self.fC8 = ex[2]
    self:setRegion(self:vert() and self.fC8 or self.fC4)
    self.sc.dur = 0.30000001192092896; self.sc.st2 = 0
    local function Sx(n) for _ in next, NOJIT do end local o = findObj(P, fhash(n)); if o and o.type == 2 then return o end return nil end
    self.xOfText = Sx("X_OF_TEXT"); self.xOfShadow = Sx("X_OF_SHADOW"); self.ofXText = Sx("OF_X_TEXT"); self.ofXShadow = Sx("OF_X_SHADOW")
end
-- 0x5A2CE0(v): region length along the axis = v, recentred on its old minimum edge; the attached objects follow
function SC:setRegion(v) for _ in next, NOJIT do end
    local R, P = self.regionObj, self.pkg
    local function F(n) for _ in next, NOJIT do end return findObj(P, fhash(n)) end
    local vert = self:vert()
    local mn, ex = minCorner(R), extent(R)
    local c = f32(v * HALF + (vert and mn[2] or mn[1]))
    local d10 = f32(v - (vert and ex[2] or ex[1]))
    if not vert then setSize(R, v, ex[2]); self.fC4 = v else setSize(R, ex[1], v); self.fC8 = v end
    local p = topLeft(R)
    local dc = f32(c - (vert and p[2] or p[1]))
    if not vert then
        setPos(R, c, p[2])
        if self.kind == 1 then local a = F("CURSOR_MASTER"); if a then setX(a, c) end; local b = F("TYPEGroup"); if b then setX(b, c) end end
        self.fCC = f32(dc + self.fCC)
        return
    end
    setPos(R, p[1], c)
    if self.kind == 1 then local a = F("CURSOR_MASTER"); if a then setY(a, c) end; local b = F("TYPEGroup"); if b then setY(b, c) end end
    if self.kind == 3 then for _, n in ipairs({ "LEFT_ARROW", "RIGHT_ARROW", "ACTIVE_REGION_AMOUNT" }) do for _ in next, NOJIT do end local a = F(n); if a then setY(a, c) end end end
    local ba = F("BOTTOM_ARROW")
    if ba then local q = topLeft(ba); setPos(ba, q[1], f32(q[2] + d10)) end
    local xm = F("X_OF_X_MASTER")
    if xm then local q = topLeft(xm); setY(xm, f32(q[2] + d10)) end
    local bg = F("SCROLLER_BACKGROUND")
    if bg then local q = topLeft(bg); setPos(bg, q[1], c) end
    self.fD0 = f32(dc + self.fD0)
end
-- 0x5B1E00(tex): visible/2 leading spacers
function SC:addFront(tex) for _ in next, NOJIT do end
    for i = 0, half(self.visible) - 1 do for _ in next, NOJIT do end self:add(S.Spacer.new(tex, self.kind, 1, i + 1)) end
    self.frontEnd = self.list[#self.list]
end
-- 0x5B1EC0(tex): visible/2 trailing spacers
function SC:addBack(tex) for _ in next, NOJIT do end
    local last = self.list[#self.list]
    for i = 0, half(self.visible) - 1 do for _ in next, NOJIT do end self:add(S.Spacer.new(tex, self.kind, 2, i + 1)) end
    if last then self.backStart = self.list[idx(self.list, last) + 2] else self.backStart = nil end
end
function SC:firstReal() for _ in next, NOJIT do end local i = self.frontEnd and idx(self.list, self.frontEnd) + 1 or 0; return self.list[i + 1] end
function SC:lastReal() for _ in next, NOJIT do end
    local i = self.backStart and idx(self.list, self.backStart) - 1 or #self.list - 1
    if i >= 0 then return self.list[i + 1] end
    return nil
end
-- 0x5A2240: bind (0x5762B0), link, first real option becomes current
function SC:add(op) for _ in next, NOJIT do end
    if not op then return nil end
    op.host = self.host
    if self:bindOp(op) == 0 then return nil end
    self.list[#self.list + 1] = op
    if not self.cur and self.visible <= self.count then
        local f = self.list[idx(self.list, self.frontEnd) + 2]
        self.cur = f
        self.pkg:setFocus(f.obj, true, 1)
    end
    self.count = self.count + 1
    return op
end
-- 0x5762B0
function SC:bindOp(op) for _ in next, NOJIT do end
    if op.kind == 4 then
        if op:bind(self.host, self.pkg, self.prefix, self.spacers + 1) == 0 then self.visible = self.visible - 2; return 0 end
        self.spacers = self.spacers + 1
    else
        if op:bind(self.host, self.pkg, self.prefix, (self.count - half(self.visible)) + 1, self.flags) == 0 then return 0 end
    end
    local vert = self:vert()
    local hf = f32((vert and op.h or op.w) * HALF)
    if self.count > 0 then self.cursor = f32(hf + self.cursor) end
    if vert then op.y = self.cursor else op.x = self.cursor end
    self.cursor = f32(hf + self.spacing + self.cursor)
    return 1
end
-- 0x5A3220
function SC:spaceOut() for _ in next, NOJIT do end
    local n = self.spacingN
    if n == 0 or self.count <= self.spacers then return end
    local op
    for _, o in ipairs(self.list) do for _ in next, NOJIT do end if o.kind ~= 4 then op = o; break end end
    self:setRegion(f32(n * (self:vert() and op.h or op.w) + (n - ONE) * self.spacing))
end
-- vf10 0x592230
function SC:clear() for _ in next, NOJIT do end
    for _, o in ipairs(self.list) do for _ in next, NOJIT do end o:vf2C() end
    clearList(self.list)
    self.count = 0; self.spacers = 0; self.curIndex = 0; self.cursor = 0; self.f10 = nil; self.cur = nil
end
-- 0x586E00(n)
function SC:optAt(n) for _ in next, NOJIT do end if n < 0 then return nil end return self.list[n + half(self.visible) + 1] end
-- 0x5C5DB0(list, &n, &index)
function SC:install(list, n, index) for _ in next, NOJIT do end
    self.list = list or self.own
    self.count = 0; self.spacers = 0
    local e = trunc((n - 1) / 2)
    self.frontEnd = nil; self.backStart = nil
    for _, o in ipairs(self.list) do for _ in next, NOJIT do end
        if o.kind ~= 4 then o:vf10()
        else
            if self.spacers == e - 1 then self.frontEnd = o end
            if self.spacers == e then self.backStart = o end
            self.spacers = self.spacers + 1
        end
        self.count = self.count + 1
    end
    if self.count == self.spacers then self.count = 0; self.spacers = 0 end
    self.f10 = nil
    if n ~= 0 and self.count ~= 0 then self.spacingN = n; self.visible = n - 1; self:spaceOut(); self:selectIndex(index) end
end
function SC:indexOf(op) for _ in next, NOJIT do end local i = idx(self.list, op); if i < 0 then return -1 end return i - half(self.visible) end   -- 0x586EA0
function SC:indexOfId(id) for _ in next, NOJIT do end                                  -- 0x586F00
    for i, o in ipairs(self.list) do for _ in next, NOJIT do end if o.id == id then return i - 1 - half(self.visible) end end
    return -1
end
-- vfC 0x5A22C0
function SC:setCurrent(op) for _ in next, NOJIT do end
    if not op then return 0 end
    local ix = self:indexOf(op)
    if ix < 0 or self.count < ix then return 0 end
    for _, o in ipairs(self.list) do for _ in next, NOJIT do end if o.obj then o.obj.flags = u32(bor(o.obj.flags, 0x4000000)) end end
    self.cur = op
    self.curIndex = self:indexOf(op)
    op.obj.flags = u32(band(op.obj.flags, bnot(0x4000000)))
    if not truthy(op:vf24()) then self.pkg:setFocus(op.obj, true, 0)
    else
        self.pkg:setFocus(op.obj, true, 1)
        self.host.root:active():vf70(op.id)
    end
    op:vfC()
    local total = #self.list - self.visible
    local n, t = tostring(ix + 1), tostring(total)
    if self.xOfText then setText(self.xOfText, n) end
    if self.xOfShadow then setText(self.xOfShadow, n) end
    if self.ofXText then setText(self.ofXText, t) end
    if self.ofXShadow then setText(self.ofXShadow, t) end
    return 1
end
-- 0x5C5CF0(n)
function SC:selectIndex(n) for _ in next, NOJIT do end
    local op = self.list[n + half(self.visible) + 1]
    if not op then return end
    if op.kind == 4 then op = self:lastReal() end
    self:setCurrent(op)
    if self.cur then
        local v = -(self:vert() and self.cur.y or self.cur.x)
        if v ~= self.sc.v then self.sc.st = 2 end
        self.sc.tv = v; self.sc.dv = self.sc.tdv; self.sc.v = v; self.sc.st = 0
        self:place()
    end
end
-- vf18 0x59A240(d)
function SC:vf18(d) for _ in next, NOJIT do end
    if #self.list == 0 then return end
    local c = self.cur
    local i = idx(self.list, c)
    local n = c
    if d == -1 then if c ~= self:firstReal() then n = self.list[i] end
    elseif d == 1 then if c ~= self:lastReal() then n = self.list[i + 2] end end
    if n == c then self.host.E:send(0x43B6310F, nil, self.pkg, FE.T_PKG, 0xFF)
    else self.f10 = c; self:setCurrent(n); self.fE4 = 1 end
    if band(self.flags, 0x20) ~= 0 then
        local sz = self:vert() and self.cur.h or self.cur.w
        if d == -1 then self.f120 = f32(-f32(sz * 0.25))
        elseif d == 1 then self.f120 = f32(sz * 0.25) end
    end
end
-- vf1C 0x586F70(d): wrapping step
function SC:vf1C(d) for _ in next, NOJIT do end
    if #self.list == 0 then return end
    local c = self.cur
    local n = c
    if d == -1 then
        local base = c == self:firstReal() and self.backStart or c
        n = self.list[idx(self.list, base)]                -- JS list[indexOf(base) - 1]
    elseif d == 1 then
        local base = c == self:lastReal() and self.frontEnd or c
        n = self.list[idx(self.list, base) + 2]
    end
    if n ~= c then self.f10 = c; self:setCurrent(n); self.fE4 = 1 end
end
function SC:step(d) for _ in next, NOJIT do end if self.fE3 ~= 0 then self:vf1C(d) else self:vf18(d) end end   -- 0x5717F0 / 0x571810
function SC:refresh() for _ in next, NOJIT do end for _, o in ipairs(self.list) do for _ in next, NOJIT do end o:vf10(); self:placeOne(o) end end   -- 0x5BC7F0
function SC:vf8(msg, obj, ctl, p4) for _ in next, NOJIT do end if self.cur then self.cur:vf8(self.pkg, msg, obj, ctl, p4) end end   -- 0x576280
-- 0x5BC770: place every option
function SC:place() for _ in next, NOJIT do end
    for _, o in ipairs(self.list) do for _ in next, NOJIT do end
        if o.kind == 2 and not self:vert() and truthy(o.dirty) then o:vf10(); o:vf18(); o.dirty = 0 end
        self:placeOne(o)
    end
end
-- 0x5B1F90(op)
function SC:placeOne(o) for _ in next, NOJIT do end
    if not o then return end
    local fl = self.flags
    local vert = band(fl, 2) ~= 0
    local s = 1.0
    local p = f32(f32(self.sc.v + (vert and o.y or o.x)) + (vert and self.fD0 or self.fCC))
    if band(fl, 4) ~= 0 then
        s = f32(dist(p, vert and self.fD0 or self.fCC, vert and self.fC8 or self.fC4, 1))
        local t = ONE - s
        local k = f32(t * t * t * (vert and o.h or o.w))
        if (vert and self.fD0 or self.fCC) <= p then p = f32(p - k) else p = f32(k + p) end
    end
    p = self:clip(o, p)
    if not vert then setPos(o.obj, p, self.fD0) else setPos(o.obj, self.fCC, p) end
    if band(fl, 4) ~= 0 then
        if self.fE1 ~= 0 or self.fE2 ~= 0 then s = f32((self.fD8 / self.fDC) * s) end
        if o.kind == 2 or o.kind == 3 then setSize(o.obj, s, s) else setSize(o.obj, f32(s * o.w), f32(s * o.h)) end
    end
    if self.fE0 ~= 0 then self:colour(o, p, s) end
end
-- 0x5A2470(op, &p)
function SC:clip(o, p) for _ in next, NOJIT do end
    local vis = o.obj and band(bnot(o.obj.flags), 1) or 0
    local fl = self.flags
    local function showIt() for _ in next, NOJIT do end if vis == 0 then o:vf28() end return p end
    local function hideIt() for _ in next, NOJIT do end if vis ~= 0 then o:vf2C() end return p end
    if o.kind == 2 and band(fl, 2) == 0 then
        local h, m = f32(self.fC4 * HALF), f32(self.spacing * HALF)
        local lo, hi = f32(f32(self.fCC - h) + m), f32(f32(h + self.fCC) - m)
        local a, b = f32(p - f32(o.w * HALF)), f32(f32(o.w * HALF) + p)
        if not (lo <= b and a <= hi) then return hideIt() end
        if lo <= a and b <= hi then return showIt() end
        local txt = FE.codes(o:vf1C() or "")
        if lo <= a then                                     -- past the high edge: drop characters from the end
            local n = #txt
            repeat for _ in next, NOJIT do end
                if n - 1 < 1 then break end
                txt[n] = nil; setText(o.obj, S.ustr(txt)); o:vf18(); n = n - 1
            until not (f32(a + o.w) > hi)
            b = f32(f32(o.w * HALF) + a)
        else                                                -- past the low edge: drop characters from the start
            for i = 1, #txt do for _ in next, NOJIT do end
                setText(o.obj, S.ustr(S.sliceFrom(txt, i))); o:vf18()
                if lo <= f32(b - o.w) then break end
            end
            b = f32(b - f32(o.w * HALF))
        end
        o.dirty = 1; p = b
        return showIt()
    end
    if band(fl, 2) == 0 then
        local h = f32(self.fC4 * HALF)
        local lo, hi = f32(self.fCC - h), f32(h + self.fCC)
        if o.kind ~= 4 or self.kind ~= 2 then if p < lo or hi < p then return hideIt() end return showIt() end
        local w = extent(o.obj)[1]
        local k = f32(w * HALF)
        if lo <= f32(p - k) and f32(k + p) <= hi then return showIt() end
        return hideIt()
    end
    local h = f32(self.fC8 * HALF)
    if f32(self.fD0 - h) <= p and p <= f32(h + self.fD0) then return showIt() end
    return hideIt()
end
-- 0x5A27B0(op, p, s): the option colour
function SC:colour(o, p, s) for _ in next, NOJIT do end
    if not o or not o.obj then return end
    local fl = self.flags
    local vert = band(fl, 2) ~= 0
    if band(fl, 4) == 0 then s = f32(dist(p, vert and self.fD0 or self.fCC, vert and self.fC8 or self.fC4, self.spacingN == 3 and 0 or 1)) end
    local r, g, b
    local done = false
    if self.kind == 2 then
        local en = truthy(o:vf24())
        if en and (o == self.cur or o == self.f10) then
            local t = 1.0
            if self.f10 then
                local other = o == self.cur and self.f10.obj or self.cur.obj
                local q = topLeft(other)[vert and 2 or 1]
                t = f32(dist(p, vert and self.fD0 or self.fCC, f32(abs(p - q)), 1))
            end
            r, g, b = lerpRGB(t, self.colMaster, self.colA); done = true
        elseif not en then r, g, b = lerpRGB(s, 0xFF969696, self.colB); done = true end
    end
    if not done then
        if band(fl, 0x10) == 0 then b = band(self.colA, 0xFF); r = band(rshift(self.colA, 16), 0xFF); g = band(rshift(self.colA, 8), 0xFF)
        elseif o == self.cur then r, g, b = lerpRGB(s, self.colA, self.colB)
        else r, g, b = 0xAF, 0xAF, 0xAF end
    end
    local a
    if not truthy(o.flag20) then
        if band(fl, 8) == 0 then
            if self.kind == 2 and truthy(o:vf24()) and o == self.cur then a = rshift(u32(self.colMaster), 24) else a = rshift(u32(self.colA), 24) end
        else a = lerpA(s, self.colA, self.colB) end
    else a = 0x96 end
    local col = u32(bor(lshift(a, 24), lshift(r, 16), lshift(g, 8), b))
    if o.kind == 2 and band(fl, 0x40) ~= 0 then
        setColourARGB(o.obj, band(fl, 2) ~= 0 and u32(lshift(a, 24) + 0xFFFFFF) or 0xFFFFFFFF)
        if band(fl, 2) ~= 0 then
            if o.obj.type == 5 then colourStrings(o.obj, col) end
            if o.f44 ~= 5 then return end
            if o == self.cur then setColourARGB(o.icon, o.iconColour); setColourARGB(o.check, o.checkColour); return end
            local a2 = lerpA(f32(dist(p, self.fD0, self.fC8, 1)), self.colA, self.colB)
            setColourARGB(o.icon, u32(bor(lshift(a2, 24), band(o.iconColour, 0xFFFFFF))))
            setColourARGB(o.check, u32(bor(lshift(a2, 24), band(o.checkColour, 0xFFFFFF))))
            return
        end
        setColourARGB(o.text, col)
        if o.image and truthy(o.b2) then
            local a3 = band(fl, 8) ~= 0 and a or lerpA(s, self.colA, self.colB)
            setColourARGB(o.image, u32(bor(lshift(a3, 24), band(colourARGB(o.image), 0xFFFFFF))))
        end
        return
    end
    setColourARGB(o.obj, col)
end
-- vf4 0x5BC850 per frame (from the screen's 0xC98356BA)
function SC:vf4() for _ in next, NOJIT do end
    if #self.list == 0 or not self.cur then return end
    local H = self.host
    local function now() for _ in next, NOJIT do end return f32(H.ticks) * TICK end
    local lim = 0.30000001192092896
    if self.fE1 == 0 then
        if self.fE2 ~= 0 then self.fD8 = f32(self.fD8 - ONE); if self.fD8 <= 0 then self.fD8 = 0 end end
    else
        self.fD8 = f32(self.fD8 + ONE)
        if self.fDC <= self.fD8 then self.fE1 = 0; self.fD8 = self.fDC end
    end
    local vert = self:vert()
    if self.fE4 ~= 0 then
        local k = self.curIndex - self.visible
        self.stamp = f32(now())
        self.fE4 = 0
        self.scrollbar:update(1, self.count - self.visible, k, k)
        local v = vert and self.cur.y or self.cur.x
        if band(self.flags, 0x20) ~= 0 then v = f32(v + self.f120) end
        setTarget(self.sc, f32(-v))
        self.f124 = 0
    end
    if self.f124 == 0 and 0.30000001192092896 <= now() - self.stamp then
        self.f124 = 1
        if band(self.flags, 0x20) ~= 0 then
            lim = 0.5; self.sc.dur = 0.5; self.sc.st2 = 0
            self.stamp = f32(now())
            setTarget(self.sc, f32(-(vert and self.cur.y or self.cur.x)))
        end
    end
    if now() - self.stamp <= f32(lim) + ONE5 then self:place(); curveStep(self.sc, H.dt, 0, 0) end
end

-- ------------------------------------------------------------------ icon-scroller screen 0x5B21B0 (vtable 0x9D4920)
local IS = S.class(S.MenuScreen)
S.IconScrollerScreen = IS
function IS.init(self, host, a, kind, flags, spacing, visible) for _ in next, NOJIT do end
    S.MenuScreen.init(self, host, a)
    self.sc = SC.new(self, self.fpkg, "OPTION_MASTER", "OPTION_", "ICON_SCROLL_REGION", kind, flags, visible)
    self.b150 = 0; self.b151 = 0; self.f154 = 0
    local function Sx(h) for _ in next, NOJIT do end local o = findObj(self.fpkg, h); if o and o.type == 2 then return o end return nil end
    self.t158 = Sx(0x03C458C1); self.t15C = Sx(0xB5C74226); self.t160 = Sx(0)
    self.f4 = 0
    self.sc.spacing = spacing
    self.sc:setup()
    return self
end
local SILENT = { 0xAAD55216, 0x48122792, 0x480DF13F, 0x4AC5E165, 0x637F39CF, 0xB56D1ABC, 0xB205316C, 0xB568E469 }
-- vf8 0x576700 (the FE sound override of the icon-scroller screens)
function IS:vf8sound(msg, i) for _ in next, NOJIT do end
    msg = u32(msg)
    if self.sc.fE4 ~= 0 then return i end
    if msg == 0x0D3FB220 or msg == 0xB5A4BDB3 then return 0x10 end
    if has(SILENT, msg) then return -1 end
    return i
end
-- 0x5B2320
function IS:addOption(op) for _ in next, NOJIT do end
    if self.sc.spacers < self.sc.count then return self.sc:add(op) end
    self.sc:addFront(op.kind == 3 and 0 or 0x43B6310F)
    if not self.sc:add(op) then return nil end
    self.sc:spaceOut()
    return op
end
function IS:vfC(n) for _ in next, NOJIT do end self.sc:selectIndex(n); self:vf20() end          -- 0x5C5ED0
function IS:vf10(id) for _ in next, NOJIT do end self:vfC(self.sc:indexOfId(id)) end             -- 0x587140
-- vf1C 0x5C5EF0
function IS:vf1C() for _ in next, NOJIT do end
    self.sc.fE1 = 1; self.sc.fE2 = 0; self.sc.fD8 = 0
    self.sc:addBack(self.sc.kind == 3 and 0 or 0x43B6310F)
    if self.sc.spacers < self.sc.count then self.sc:selectIndex(0) end
    self:vf20()
end
-- vf20 0x5A32C0: arrows and the "more" markers
function IS:vf20() for _ in next, NOJIT do end
    local Sc, P = self.sc, self.fpkg
    local function set(h, id) for _ in next, NOJIT do end local o = findObj(P, h); if o then playScript(o, id) end end
    if Sc.count <= Sc.spacers then
        for _, h in ipairs({ 0xD1CDA594, 0x9345E4A7, 0x0DAEDBDC, 0xF53D4E1E }) do for _ in next, NOJIT do end set(h, 0xFB12D252) end
        return
    end
    if Sc.kind == 1 then notPorted("0x5A32C0 kind 1 (0x571080 texts)") end
    local vert = Sc:vert()
    local lo, hi = vert and 0x0DAEDBDC or 0xD1CDA594, vert and 0xF53D4E1E or 0x9345E4A7
    set(lo, 0x6EBBFB68); set(hi, 0x6EBBFB68)
    if Sc.cur and Sc.cur == Sc:firstReal() then set(lo, 0xFB12D252) end
    if Sc.cur and Sc.cur == Sc:lastReal() then set(hi, 0xFB12D252) end
    if Sc.cur then Sc.cur:vfC() end
    set(0x9C7D33FF, truthy(Sc.cur.b34) and 0x1CA7C0 or 0x16A259)
end
-- vf4 0x5CA050
function IS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    self:base(msg, obj, ctl)
    self.sc.scrollbar:mouse(msg, obj, p4)
    local Sc = self.sc
    local wraps, real = Sc:vert(), Sc.spacers < Sc.count
    local function moveSound() for _ in next, NOJIT do end self.host.E:send(0xC5DAD458, nil, self.fpkg, FE.T_PKG, 0xFF) end
    msg = u32(msg)
    if msg == 0x9120409E or msg == 0xB5971BF1 then
        local atEnd = Sc.cur ~= nil and (msg == 0x9120409E and Sc.cur == Sc:firstReal() or msg ~= 0x9120409E and Sc.cur == Sc:lastReal())
        if not real or (not wraps and atEnd) then return end
        if self.b151 == 0 and not wraps and Sc.fE5 ~= 0 then moveSound(); Sc:step(msg == 0x9120409E and -1 or 1); self:vf20()
        elseif not Sc.cur or Sc.cur.kind ~= 3 then return end
        Sc:vf8(msg, obj, ctl, p4)
    elseif msg == 0x72619778 or msg == 0x911C0A4B then
        local first
        if msg == 0x72619778 then first = Sc.cur == Sc:firstReal() else first = Sc.cur == Sc:lastReal() end
        if real and (not wraps or not first) and wraps and Sc.fE5 ~= 0 then Sc:step(msg == 0x72619778 and -1 or 1); Sc:vf8(msg, obj, ctl, p4); self:vf20() end
    elseif msg == 0x0C407210 then
        if Sc.fE5 ~= 0 and Sc.cur and obj == Sc.cur.obj then self.host.index:set(self.name, Sc:indexOf(Sc.cur)); Sc:vf8(0x0C407210, obj, ctl, p4) end
    elseif msg == 0x406415E3 then
        if Sc.fE5 ~= 0 and Sc.cur then self.host.index:set(self.name, Sc:indexOf(Sc.cur)); Sc:vf8(0x0C407210, Sc.cur.obj, ctl, p4) end
    elseif msg == 0x5B481ED5 then Sc.f108 = 1; if Sc.fE5 ~= 0 then Sc:vf8(msg, obj, ctl, p4) end
    elseif msg == 0x81017864 then notPorted("0x81017864 (help dialog 0x5C9DB0)")
    elseif msg == 0x911AB364 then if self.b151 ~= 0 then notPorted("0x5A0030 / 0x587160") end; self.host.index:set(self.name, 0)
    elseif msg == 0xC98356BA then Sc:vf4()
    elseif msg == 0xC3960EB9 then local o = findObj(self.fpkg, 0x99344537); if o then playScript(o, 0x1744B3) end
    elseif msg == 0xC519BFC0 then self.host.index:set(self.name, Sc:indexOf(Sc.cur))
    elseif msg == 0xC9D30688 or msg == 0xDA5B8712 then if self.b151 ~= 0 then notPorted("0x587160") end
    else Sc:vf8(msg, obj, ctl, p4) end
end

-- FeCustomizeMain 0x85A3F0
local FCM = S.class(IS)
S.FeCustomizeMain = FCM
function FCM.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FCM), host, a, 2, 0x20, 20.0, 4)
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then host.E:send(0x56C64BEC, nil, self.fpkg, FE.T_PKG, 0xFF) end
    self:title(0x5C99ABF8)
    if host.ctx.cars then self:addOption(S.IconOption.new(0x55D3BF99, 8, 1, 0)) end   -- PORT_EXCEPTIONS 24
    for _, e in ipairs({ { 0x92DB8868, 2 }, { 0x7E6BB08A, 1 }, { 0x5C4CDF80, 0 }, { 0x839BD37D, 3 }, { 0xA68FFC6D, 4 } }) do for _ in next, NOJIT do end
        local h, id = e[1], e[2]
        if id == 4 and host.ctx.radio then self:addOption(S.IconOption.new(0xAFF76EA3, 9, 1, 0)) end   -- PORT_EXCEPTIONS 25
        self:addOption(S.IconOption.new(h, id, 1, 0))
        if id == 0 and host.ec then host.ec:mainMenu(self, host.session:carType()) end
    end
    self:vf1C()
    self:vfC(host.index:get(self.name))
    self:vf20()
    return self
end
end
