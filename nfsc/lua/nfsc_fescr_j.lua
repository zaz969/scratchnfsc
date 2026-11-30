--@name NFSC FE screens (j: vinyl selection / colour / transform, FE camera, car view)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part j (JS lines 3988-4399): FeVinylSelection 0x85B820, the vinyl
-- colour chooser 0x8617B0, FeVinylTransform 0x85C100, the FE camera 0x488D70 (SPEC.md 25.26) and the FE car view
-- 0x86A870. The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, rshift, arshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift, bit.arshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local labelObj, playScript, vis = S.labelObj, S.playScript, S.vis
local abs = math.abs
local TICK = S.TICK
local DS, IS, IO, CCH, VP = S.DualScrollerScreen, S.IconScrollerScreen, S.IconOption, S.ColourChooser, S.VinylPart
local VINYL_LOCKED = { 0xB231A087, 0xBDF0E6D0 }

-- FeVinylSelection (ctor 0x85B820, vtable 0x9FAB5C): dual scroller 0x5BD320(param 1)
local FVS = S.class(DS)
S.FeVinylSelection = FVS
function FVS.new(host, a) for _ in next, NOJIT do end
    local self = DS.init(setmetatable({}, FVS), host, a, 1)
    self.groupLists = {}
    for g = 0, 0x18 do for _ in next, NOJIT do end self.groupLists[g] = {} end
    self.catGroup = {}
    self.b3A1 = 1
    host.vinylSel = self
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then local o = findObj(self.fpkg, 0xC35E41CF); if o then vis(o, 0) end end
    self.defColour = host.session.db:find(1, 0x63, bhash("VINYL_L1_COLOR01"))
    return self
end
-- 0x85B9A0(sel)
function FVS:setup(sel) for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    local db = Ss.db
    local cur, ix = nil, 0
    if sel.idx == -1 then ix = sel:newLayer()
    else
        cur = sel.p
        if cur ~= nil and has(VINYL_LOCKED, u32(db:attr(cur, "GROUPLANGUAGEHASH"))) then
            local e = sel:colourOf(0, { b1 = 0, b2 = 0, part = nil })
            if e.b2 == 0 and e.b1 == 0xE then self.b3A1 = 0 end
        end
    end
    self.sc:clear()
    self:title(0xA30ABF08)
    local car = U.key(db.vinylCars, string.format("%08x", u32(self.host.session.page.carKey())))
    if not car then notPorted("0x588AF0: no vinyl car hashes for this car key (fe_parts.json vinyl_car)") end
    local ct, generic, L = Ss:carType(), bhash("GENERIC"), {}
    local p = db:find(ct, 0x5F)
    while p ~= nil do for _ in next, NOJIT do end
        local brand, spec, g = u32(db:attr(p, "A_EBB03E66")), u32(db:attr(p, "SPECIFICCARNAME")), db:sub(p)
        local ok = true
        if brand ~= generic and brand ~= u32(car[1]) then ok = false
        elseif spec ~= 0xFFFFFFFF and spec ~= u32(car[2]) then ok = false
        elseif g == 0xE or g == 0xF or not S.onlineOK(db, p) then ok = false end
        if ok then L[#L + 1] = VP.new(H, ix, p) end
        p = db:find(ct, 0x5F, 0, p)
    end
    for _, vp in ipairs(L) do for _ in next, NOJIT do end local g = vp:group(); if g < 0x19 then local gl = self.groupLists[g]; gl[#gl + 1] = vp end end
    local k, selCat = 0, 0
    for g = 0, 0x18 do for _ in next, NOJIT do end
        local list = self.groupLists[g]
        if #list > 0 then
            self.catGroup[k] = g
            local first = list[1]
            self:addOption(IO.new(first:groupName(), first:group(), 1, 0))
            if cur ~= nil and first:groupName() == u32(db:attr(cur, "GROUPLANGUAGEHASH")) then selCat = k end
            k = k + 1
        end
    end
    self:vf1C()
    self:vfC(selCat)
    self:buildSub(self.sc.cur, self.catGroup[selCat], cur)
    self:showCat(self.sc.cur, 1)
    self:help()
    self:vf20()
end
-- 0x8516C0(category option, group, current part)
function FVS:buildSub(cat, g, cur) for _ in next, NOJIT do end
    local list = g ~= nil and self.groupLists[g] or nil
    if not list or #list == 0 then return end
    self:startList(cat, 3)
    local i, index = 0, 0
    while #list > 0 do for _ in next, NOJIT do end
        local vp = table.remove(list, 1)
        self:addSub(S.VinylSubOption.new(vp))
        if cur ~= nil and vp:vf74() == u32(self.host.session.db:attr(cur, "VINYLLANGUAGEHASH")) then index = i end
        i = i + 1
    end
    self:closeList()
    self:selectSub(index)
end
function FVS:hideCat(cat) for _ in next, NOJIT do end                                  -- 0x5934D0
    for _, r in ipairs(self.records) do for _ in next, NOJIT do end if r.cat == cat then for _, o in ipairs(r.list) do for _ in next, NOJIT do end o:vf2C() end; return end end
end
-- 0x8411B0
function FVS:help() for _ in next, NOJIT do end
    local H, c = self.host, self.sc.cur
    if c and has(VINYL_LOCKED, u32(c.nameHash)) then self:toggleLabel(self.b3A1); H.E:send(fhash("DECAL_HELP"), nil, self.fpkg, FE.T_PKG, 0xFF)
    else H.E:send(fhash("NORMAL_HELP"), nil, self.fpkg, FE.T_PKG, 0xFF) end
end
function FVS:toggleLabel(on) for _ in next, NOJIT do end labelObj(self.fpkg, 0x25E4706B, truthy(on) and 0x27885DA4 or 0x290252E8) end   -- 0x841170
-- vf04 0x85BDA0
function FVS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    msg = u32(msg)
    local M, Us = self.sc, self.sub
    local function axes() for _ in next, NOJIT do end return band(M.flags, 2) == 0 and M.fE5 ~= 0 and band(Us.flags, 2) ~= 0 and Us.fE5 ~= 0 end
    if msg == 0x9120409E or msg == 0xB5971BF1 then
        if axes() and ((msg == 0x9120409E and M.cur == M:firstReal()) or (msg ~= 0x9120409E and M.cur == M:lastReal())) then return end
        local old = M.cur
        IS.vf4(self, msg, obj, ctl, p4)                    -- the icon scroller's, not the dual one's
        if axes() then
            local c = M.cur
            local known = false
            for _, r in ipairs(self.records) do for _ in next, NOJIT do end if r.cat == c then known = true; break end end
            if not known then
                self:hideCat(old)
                self:buildSub(c, self.catGroup[M.cur and M:indexOf(M.cur) or 0], nil)
                self:showCat(c, 0)
            else self:showCat(c, 1) end
            Us:vf8(0x5B481ED5, obj, ctl, p4)
        end
    else DS.vf4(self, msg, obj, ctl, p4) end
    if msg == 0x9120409E or msg == 0xB5971BF1 then
        self.b3A1 = 1; self:help()
        if Us.cur then Us.cur:vf8(self.fpkg, 0x9C11442B, nil, 0, 1) end
        self:help()
    elseif msg == 0xC519BFC3 then
        local c = M.cur
        if not c or not has(VINYL_LOCKED, u32(c.nameHash)) then return end
        self.b3A1 = truthy(self.b3A1) and 0 or 1
        self:toggleLabel(self.b3A1)
        if Us.cur then Us.cur:vf8(self.fpkg, 0x9C11442B, nil, self.b3A1, 0); Us.cur:vf8(self.fpkg, 0x5B481ED5, nil, 0, 0) end
    end
end
function FVS:destroy() for _ in next, NOJIT do end self.host.vinylSel = nil; self.groupLists = nil; DS.destroy(self) end

-- vinyl colour chooser 0x8617B0(args) (vtable 0x9FAC20); [0xBBAAEC] = it
local VCC = S.class(CCH)
S.VinylColourChooser = VCC
function VCC.new(host, a) for _ in next, NOJIT do end
    local self = CCH.init(setmetatable({}, VCC), host, a, 0x63, 0x6A, fhash("VINYL"))
    self.f310 = 0; self.vp = nil
    host.vinylColour = self
    labelObj(self.fpkg, 0xB71B576D, 0x05DD10D6)
    local o = findObj(self.fpkg, 0xC35E41CF)
    if o then vis(o, 0) end
    return self
end
function VCC:setup(vp) for _ in next, NOJIT do end                                     -- 0x861880
    self.vp = vp
    local names = {}
    for i = 0, 3 do for _ in next, NOJIT do end local h = vp:colourName(i); if h == 0xFFFFFFFF then break end; names[#names + 1] = h end
    self.sel:setNames(names, #names)
    self:fromEntry(0)
end
function VCC:fromEntry(i) for _ in next, NOJIT do end
    local e = self.vp:colourOf(i, { b1 = 0, b2 = 0, part = nil })
    if e.part ~= nil then self:pick({ swatch = e.part, group = nil, b4 = e.b1, b5 = e.b2 }, -1.0, -1.0, -1.0); return end
    local c = self.vp:colourHSV(i, { h = -1.0, s = -1.0, v = -1.0 })
    self:pick(nil, c.h, c.s, c.v)
end
function VCC:vf20() for _ in next, NOJIT do end self:fromEntry(self.sel.idx) end       -- 0x8619F0
function VCC:vf1C() for _ in next, NOJIT do end                                        -- 0x841CD0
    local i = self.sel.idx
    local same = self.f310 == i
    self.f310 = i
    if not same then return end
    local c = self:vf18()
    self.vp:setColour(i, { b1 = c.b4, b2 = c.b5, part = c.swatch })
    self.vp:vf10(1)
end
function VCC:vf24() for _ in next, NOJIT do end end
function VCC:destroy() for _ in next, NOJIT do end self.host.vinylColour = nil; CCH.destroy(self) end

-- FeVinylTransform (ctor 0x85C100, vtable 0x9F7B58); [0xBBAAE4] = it
local FVT = S.class(S.MenuScreen)
S.FeVinylTransform = FVT
function FVT.new(host, a) for _ in next, NOJIT do end
    local self = S.MenuScreen.init(setmetatable({}, FVT), host, a)
    local F = host.session.db.vinylFE
    if not F then notPorted("FeVinylTransform without fe_parts.json vinyl_fe") end
    self.mode = 1; self.tool = 0; self.mirror = 0; self.vp = nil
    self.view = host.session.view; self.view.f69 = 0; self.view.f68 = 1
    self.rep = f32(F["repeat"])
    self.angles = {}
    for i, v in ipairs(F.angles) do for _ in next, NOJIT do end self.angles[i] = f32(v) end
    self.table = F.table
    self.f58 = 0; self.b5C = 0; self.tools = 4
    host.transform = self
    labelObj(self.fpkg, 0x911187D3, 0xEB1E6E98)
    self:viewMode()
    return self
end
-- 0x841520
function FVT:viewMode() for _ in next, NOJIT do end
    local V = self.host.session.view
    if not V.data then notPorted("0x841520: the FE camera (fe_camera.json not given to the session: page.feCamera)") end
    local x, A = f32(V:angle()), self.angles
    if x < A[1] then self.mode = 1 elseif x < A[2] then self.mode = 3 elseif x < A[3] then self.mode = 0 elseif x < A[4] then self.mode = 4 else self.mode = 1 end
end
-- 0x841420(part)
function FVT:setup(vp) for _ in next, NOJIT do end
    local H, P = self.host, self.fpkg
    local function send(h) for _ in next, NOJIT do end H.E:send(h, nil, P, FE.T_PKG, 0xFF) end
    self.vp = vp
    self.mirror = truthy(vp:recMirror()) and 1 or 0
    labelObj(P, 0xD6D7BD1B, self.mirror ~= 0 and 0xEB1E6E98 or 0x4EEC40D6)
    vp:setMirror(self.mirror); vp:vf10(0)
    if vp:mirrorAttr() == 1 then send(fhash("MIRROR_HELP_ON"))
    else
        self.mirror = 0; labelObj(P, 0xD6D7BD1B, 0x4EEC40D6)
        vp:setMirror(0); vp:vf10(0)
        send(fhash("MIRROR_HELP_OFF"))
    end
    if vp:locked() then self.tools = 3; send(0x472A1B35) end
end
-- 0x841590(tool)
function FVT:toolIcons() for _ in next, NOJIT do end
    local A, B, P = { 0x2A2EC63F, 0xD7640FD0, 0x928B0C37, 0x596ED6E2 }, { 0x00197C16, 0x03AEA527, 0x7811860E, 0x001CB339 }, self.fpkg
    local function play(o, id) for _ in next, NOJIT do end local x = findObj(P, o); if x then playScript(x, id) end end
    for i = 0, 3 do for _ in next, NOJIT do end
        if i == self.tool then play(A[i + 1], 0x4F90CF9B); play(0x0B30961B, B[i + 1])
        else play(A[i + 1], 0xFB12D252) end
    end
end
function FVT:elapsed() for _ in next, NOJIT do end local H = self.host; return f32(f32(f32(H.ticks) * TICK) - f32(f32(self.f58) * TICK)) end
local DIRS = { [0x72619778] = 0, [0x911C0A4B] = 1, [0x9120409E] = 2, [0xB5971BF1] = 3 }
-- vf04 0x851CE0
function FVT:vf4(msg, obj, ctl) for _ in next, NOJIT do end
    self:base(msg, obj, ctl)
    msg = u32(msg)
    local H, vp = self.host, self.vp
    local dir = DIRS[msg]
    if dir ~= nil then
        if self:elapsed() <= self.rep then H.session.working:setFlag46C(1); self.b5C = 1 else H.session.working:setFlag46C(0) end
        self.f58 = trunc(f32(f32(f32(f32(H.ticks) * TICK) * 4000.0) + 0.5))
        self:viewMode()
        local e = self.table[dir + (self.tool + self.mode * 4) * 4 + 1]
        vp:transform(arshift(lshift(e, 28), 28), arshift(lshift(e, 24), 28))
    elseif msg == 0x5073EF13 or msg == 0xD9FEEC59 then
        self.tool = self.tool + (msg == 0x5073EF13 and -1 or 1)
        if self.tool < 0 then self.tool = self.tools - 1 elseif self.tool == self.tools then self.tool = 0 end
        self:toolIcons()
    elseif msg == 0xC98356BA then
        if self.b5C ~= 0 and not (self:elapsed() <= self.rep) then self.b5C = 0; H.session.working:setFlag46C(0); vp:vf10(0) end
    elseif msg == 0xC519BFC3 then
        if not truthy(vp:mirrorAttr()) then return end
        self.mirror = self.mirror ~= 0 and 0 or 1
        labelObj(self.fpkg, 0xD6D7BD1B, self.mirror ~= 0 and 0xEB1E6E98 or 0x4EEC40D6)
        vp:setMirror(self.mirror); vp:vf10(0)
    end
end
function FVT:destroy() for _ in next, NOJIT do end self.view.f68 = 0; self.view.f69 = 1; self.view.f64 = 0; self.host.transform = nil; S.MenuScreen.destroy(self) end   -- 0x851BF0

-- ================================================================== FE camera (SPEC 25.26)
-- 0x47D850(a, b): b, b + 360 or b - 360, whichever is nearest to a
local function unwrap(a, b) for _ in next, NOJIT do end
    local d0 = f32(abs(f32(a - b)))
    local bp = f32(b + 360.0)
    local dp = f32(abs(f32(a - bp)))
    local bm = f32(b - 360.0)
    local dm = f32(abs(f32(a - bm)))
    if dp < d0 and dp < dm then return bp end
    if dm < d0 and dm < dp then return bm end
    return b
end
S.unwrap = unwrap
local function f3(v) for _ in next, NOJIT do end return { f32(v[1]), f32(v[2]), f32(v[3]) } end
local function copy3(v) for _ in next, NOJIT do end return { v[1], v[2], v[3] } end
-- the FE camera (0x488D70, base 0x482CB0 type 9, vtable 0x9C7AF8)
local FC = S.class()
S.FECamera = FC
function FC.new() for _ in next, NOJIT do end
    local function P() for _ in next, NOJIT do end return { a0 = 0, a4 = 0, a8 = 0, ac = 0, b0 = 40.0, c = { 0, 0, 0 }, d = { 0, 0, 0 } } end
    return setmetatable({ state = 1, p = P(), from = P(), to = P(), r160 = 0, r164 = 0, r168 = 0, t = 0, dur = 1.0, k = 7.0, n = 1, view = nil, fov16 = 0 }, FC)
end
function FC:set(A, ac, b0, C) for _ in next, NOJIT do end                              -- 0x47D7F0
    local p = self.p
    p.a0 = f32(A[1]); p.a4 = f32(A[2]); p.a8 = f32(A[3]); p.ac = f32(ac); p.b0 = f32(b0); p.c = f3(C)
end
function FC:freeze() for _ in next, NOJIT do end                                       -- 0x47D8F0
    if self.state == 1 then return end
    local f, t, p = self.from, self.to, self.p
    f.ac = p.ac; f.b0 = p.b0; t.b0 = 45.0; t.ac = 0
    f.c = copy3(p.c); t.c = { 0, 0, 0.75 }
    t.ac = unwrap(f.ac, t.ac)
    self.t = 0; self.dur = f32(0.5550000071525574)
    self.r160 = 0; self.r164 = 0; self.r168 = 0
end
-- 0x488FD0(&{a0, a4, a8}, ac, b0, &c, duration, damping, bounces)
function FC:move(A, ac, b0, C, dur, k, n) for _ in next, NOJIT do end
    self.state = 0
    local p, f, t = self.p, self.from, self.to
    f.a0 = p.a0; f.a4 = p.a4; f.a8 = p.a8; f.ac = p.ac; f.b0 = p.b0; f.c = copy3(p.c); f.d = copy3(p.d)
    t.a0 = f32(A[1]); t.a4 = f32(A[2]); t.a8 = f32(A[3]); t.ac = f32(ac); t.b0 = f32(b0); t.c = f3(C); t.d = copy3(p.d)
    self.k = f32(k); self.n = U.toi32(n)
    t.a0 = unwrap(f.a0, t.a0); t.a4 = unwrap(f.a4, t.a4); t.ac = unwrap(f.ac, t.ac)
    self.t = 0; self.dur = f32(dur)
end
function FC:rateDistance(v, fr) for _ in next, NOJIT do end if self.state == 0 then return end; if truthy(fr) then self:freeze() end; self.state = 1; self.r160 = f32(v) end   -- 0x488FA0
function FC:rateAngle(v, fr) for _ in next, NOJIT do end if self.state == 0 then return end; if truthy(fr) then self:freeze() end; self.state = 1; self.r168 = f32(v) end      -- 0x488F70
-- vf08 0x4938E0(dt)
function FC:update(dt) for _ in next, NOJIT do end
    local p, f, T = self.p, self.from, self.to
    local K = S.CAMM
    if self.state ~= 2 then
        local tt = f32(dt + self.t)
        self.t = tt
        local q = 1.0
        if self.dur > 0 and tt < self.dur then q = f32(tt / self.dur) end
        local q2 = q * q
        local s = 1.0 - math.cos((self.n + 0.5) * q2 * 3.141592502593994) * math.exp(-(q2 * self.k))
        local function lerp(a, b) for _ in next, NOJIT do end return f32((1.0 - s) * a + s * b) end
        local function wrap(v) for _ in next, NOJIT do end if v > 360.0 then v = f32(v - 360.0) end; if v < 0 then v = f32(v + 360.0) end; return v end
        local function tgt() for _ in next, NOJIT do end p.c = { f32((T.c[1] - f.c[1]) * s + f.c[1]), f32((T.c[2] - f.c[2]) * s + f.c[2]), f32((T.c[3] - f.c[3]) * s + f.c[3]) } end
        if self.state == 1 then
            local r = dt * 60.0
            p.a4 = f32(r * self.r168 + p.a4)
            local e = r * self.r164 + p.a0
            if e > 125.0 then e = 125.0 elseif e < 94.5 then e = 94.5 end
            p.a0 = f32(e)
            local d = r * self.r160 * 0.125 + p.a8
            if d > 6.25 then d = 6.25 elseif d < 4.650000095367432 then d = 4.650000095367432 end
            p.a8 = f32(d)
            p.ac = lerp(f.ac, T.ac); p.b0 = lerp(f.b0, T.b0); tgt()
            p.a4 = wrap(p.a4)
        else
            p.a0 = lerp(f.a0, T.a0); p.a4 = lerp(f.a4, T.a4); p.a8 = lerp(f.a8, T.a8); p.ac = lerp(f.ac, T.ac); p.b0 = lerp(f.b0, T.b0); tgt()
            p.a4 = wrap(p.a4); p.ac = wrap(p.ac)
            if not (q < 1.0) then self.state = 2 end
        end
    end
    -- 0x48F3D0
    local Mx = K.mmul(K.ident(), K.rotZ(K.deg16(p.a4)))
    Mx = K.mmul(Mx, K.rotX(K.deg16(p.a0)))
    Mx = K.mmul(Mx, K.translate({ 0, 0, p.a8 }))
    local iv = K.invRigid(Mx)
    local eye = { f32(iv[13] + p.d[1]), f32(iv[14] + p.d[2]), f32(iv[15] + p.d[3]) }
    local at = { f32(p.c[1] + p.d[1]), f32(p.c[2] + p.d[2]), f32(p.c[3] + p.d[3]) }
    local fw = K.norm({ at[1] - eye[1], at[2] - eye[2], at[3] - eye[3] })
    local r16 = K.deg16(p.ac)
    local c, sn = K.cos16(r16), K.sin16(r16)
    local t1 = 1.0 - c
    local up = { fw[1] * fw[3] * t1 - fw[2] * sn, fw[2] * fw[3] * t1 + fw[1] * sn, fw[3] * fw[3] * t1 + c }
    local V = K.lookAt(eye, at, up)
    V = K.groundClampTo(V, p.d, K.consts().GROUND_UP)
    self.fov16 = band(K.deg16(p.b0), 0xFFFF)
    self.view = K.fm(V)
    return self.view
end

-- the FE car view [0xBBAA8C] (ctor 0x86A870)
local CV = S.class()
S.CarView = CV
function CV.new(page) for _ in next, NOJIT do end
    local self = setmetatable({ page = page, host = nil, f5C = 0, f60 = 0, f64 = 0, f68 = 0, f69 = 1, f6A = 0, f70 = 0, f74 = 0, f78 = 0, a0 = 0, a4 = 0, turn = 0 }, CV)
    self.cam = FC.new()
    self.data = page.feCamera or nil
    if self.data then
        local P = self:pose(self:refKey(0x1B12CAD8))
        self.cam:set({ P[2], P[5], P[11] }, P[8], P[10], { P[6], P[7], P[1] })
    end
    self.cam:update(0)
    return self
end
function CV:coll(k) for _ in next, NOJIT do end if not self.data then return nil end return U.key(self.data.collections, string.format("%08x", u32(k))) end
function CV:refKey(k) for _ in next, NOJIT do end local c = self:coll(k); if c then return u32(c.ref[2]) end return 0xF907E767 end   -- 0x84EE20 / 0x84ED70
function CV:pose(k) for _ in next, NOJIT do end                                        -- 0x84EA30 (1-based 11 values)
    local c = self:coll(k)
    if c then return c.pose end
    local z = {}
    for i = 1, 11 do for _ in next, NOJIT do end z[i] = 0 end
    return z
end
-- 0x84EAA0(package): the preset key of a package
function CV:presetKey(pkg) for _ in next, NOJIT do end
    local H = self.host
    local E = H.E
    if not pkg then return 0 end
    local name
    if H.carSelectScreen and H.carSelectScreen.fpkg == pkg then return 0x12C11346 end
    if H.radioScreen and H.radioScreen.fpkg == pkg then name = "FeCustomizeMain.fng"
    elseif truthy(H:g5792A0(5)) then name = H.parts and H.parts:cameraName() or pkg.name
    else notPorted("0x84EAA0 outside the customize flow (modes career / quickrace / online / options / carlot / statistics / crew / main)") end
    if #name < 4 then return 0 end
    local key = S.FP.vltHash(string.lower("customize_0_" .. string.sub(name, 1, #name - 4)))
    if self:coll(key) then return key end
    local nxt
    for _, x in ipairs(E.packages) do for _ in next, NOJIT do end if x.priority < 100 then nxt = x; break end end
    if nxt == pkg then return 0 end
    return self:presetKey(nxt)
end
-- 0x83EEF0(v, which)
function CV:orbit(v, which) for _ in next, NOJIT do end
    if not truthy(self.f69) then return end
    if truthy(which) then self.a4 = f32(v) else self.a0 = f32(-v) end
    local A, B = abs(self.a0), abs(self.a4)
    if A > B then self.f74 = self.a0
    elseif B > A then self.f74 = self.a4
    elseif self.a4 == 0 and self.a0 == 0 then self.f74 = 0 end
    self.cam:rateDistance(self.f74, 1)
end
-- the camera part of the frame update 0x869EC0
function CV:frame(dt) for _ in next, NOJIT do end
    if not self.data or not self.host then return end
    local top = self.host.E:topWithMask()
    self.f5C = self:presetKey(top)
    if self.f5C ~= 0 then
        self.f60 = self:refKey(self.f5C)
        if self.f5C ~= self.f64 then
            local C = self:coll(self.f5C)
            self.f64 = self.f5C
            self.f68 = C.b10c; self.f6A = 0; self.f70 = f32(C.orbit); self.f78 = f32(C.turn)
            local P, c = self:pose(self.f60), self:coll(self.f60)
            self.cam:move({ P[2], P[5], P[11] }, P[8], P[10], { P[6], P[7], P[1] }, P[9], P[4], c and c.e8i or 0)
        end
    end
    if self.f70 ~= 0 and not truthy(self.f68) then self.cam:rateAngle(self.f70, 0) end
    if self.f78 ~= 0 then self.turn = band(self.turn + trunc(f32(f32(f32(dt) * self.f78) * 65535.0)), 0xFFFF)
    else self.turn = 0 end
    self.cam:update(dt)
end
function CV:angle() for _ in next, NOJIT do end return self.cam.p.a4 end              -- camera +0xA4 (0x841520)
end
