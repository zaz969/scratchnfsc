--@name NFSC FE screens (e: parts screen, sliders, ride height)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part e (JS lines 2045-2535): FeCustomizeParts 0x85A5A0, the slider
-- widget family (SPEC.md 25.17: range object 0x9D046C, slider 0x587E00, widget option 0x586B70), the ride-height part and
-- FeVisualRideHeight 0x860590. The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, arshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.arshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local playScript, hide, textObj, labelObj, setLabel, setText, setSize, fmtGrouped = S.playScript, S.hide, S.textObj, S.labelObj, S.setLabel, S.setText, S.setSize, S.fmtGrouped
local extent, minCorner, setByMin, colourARGB = S.extent, S.minCorner, S.setByMin, S.colourARGB
local HALF, TICK = S.HALF, S.TICK
local DS, IS, IO = S.DualScrollerScreen, S.IconScrollerScreen, S.IconOption
local function sbyte(v) for _ in next, NOJIT do end return arshift(lshift(v, 24), 24) end
local function istr(v) for _ in next, NOJIT do end return string.format("%d", v) end  -- the JS's String(int)

-- FeCustomizeParts (factory 0x5748A0, ctor 0x85A5A0, vtable 0x9F78C4); [0xBBAAC4] = it
local PARTS_CARBON_CATS = { 0xA234CD03, 0x2283A213, 0xCA4588D7 }
local FCP = S.class(DS)
S.FeCustomizeParts = FCP
function FCP.new(host, a) for _ in next, NOJIT do end
    local self = DS.init(setmetatable({}, FCP), host, a, 0)
    local Ss = host.session
    self.f2C4 = 0; self.group = nil; self.view = nil; self.f2D0 = 0
    self.autosculpt = 0; self.region = 0x15; self.built = 0; self.allowed = 0
    host.parts = self
    local it54 = Ss:itemOfSlot(0x54)
    self.rim = it54 and it54:vf64() or Ss:rimSize()
    self.c4E = self:carbonOf(0x4E); self.c30 = self:carbonOf(0x30); self.c4D = self:carbonOf(0x4D)
    local g = findObj(self.fpkg, 0x666D40DF)
    self.group = (g and g.type == 5) and g or nil
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then local o = findObj(self.fpkg, 0xC35E41CF); if o then hide(o) end end
    self.f2C4 = trunc(S.H_ticks(host) * TICK * 4000.0 + HALF)
    self.f2D0 = S.PARTS_ATTRIB.f1EBFB651
    self.view = Ss
    return self
end
function FCP:carbonOf(slot) for _ in next, NOJIT do end local it = self.host.session:itemOfSlot(slot); if it then return it:vf60() end return self.host.session:carbon(slot) end   -- 0x850CC0
local AS_CAM = { [0x17] = "FeAutosculptBodyKit.fng", [0x2F] = "FeAutosculptExhaust.fng", [0x30] = "FeAutosculptSpoiler.fng", [0x48] = "FeAutosculptFrontBumper.fng",
    [0x4A] = "FeAutosculptRearBumper.fng", [0x4C] = "FeAutosculptTop.fng", [0x4D] = "FeAutosculptRoof.fng", [0x4E] = "FeAutosculptHood.fng",
    [0x4F] = "FeAutosculptSkirt.fng", [0x54] = "FeAutosculptWheel.fng" }
-- 0x840040(dst, n): the FE camera preset name while this screen is up (0x84EAA0)
function FCP:cameraName() for _ in next, NOJIT do end
    if self.host.ec then return self.host.ec:cameraName(self) end
    if self.built == 0 or self.f2C4 > S.H_ticks(self.host) then return "" end
    local id = self.sc.cur and self.sc.cur.id or 0
    return AS_CAM[id] or ""
end
function FCP:rimOf() for _ in next, NOJIT do end local it = self.host.session:itemOfSlot(0x54); if it then return it:vf64() end return self.host.session:rimSize() end   -- 0x850C90
-- 0x866070
function FCP:buildCategories() for _ in next, NOJIT do end
    local H, a = self.host, self.autosculpt
    if H.ec then H.ec:categories(self)
    elseif a ~= 0 then
        setLabel(self.group, 0x663D2A11)
        for _, e in ipairs({ { 0x0B47AB2E, 0x54, 0x11 }, { 0xEBDE4CBA, 0x48, 0 }, { 0x1F655D3B, 0x4A, 0 }, { 0xA2F99153, 0x4F, 0 },
            { 0xA234CD03, 0x4E, 0 }, { 0x2283A213, 0x4D, 0 }, { 0xCA4588D7, 0x30, 0 }, { 0x302B9408, 0x2F, 0 } }) do for _ in next, NOJIT do end self:category(e[1], e[2], a, e[3]) end
        if H.session:a247() == 2 then self:category(0x301B0BF9, 0x4C, a, 0) end
    else
        setLabel(self.group, 0xAC258B54)
        for _, e in ipairs({ { 0xB46F75DB, 0x17 }, { 0xA234CD03, 0x4E }, { 0x2283A213, 0x4D }, { 0xCA4588D7, 0x30 } }) do for _ in next, NOJIT do end self:category(e[1], e[2], a, 0) end
        self:category(0x0B47AB2E, 0x54, a, self.rim)
    end
    self:vf1C()
    self:vfC(1)
    self:help()
    self:vf20()
    if self.sub.cur then self.sub.cur:vf8(self.fpkg, 0x5B481ED5, 0, 0, 0) end
end
-- 0x85FE30(name, slot, b, flags)
function FCP:category(name, slot, b, flags) for _ in next, NOJIT do end
    local op = self:addOption(IO.new(name, slot, 1, 0))
    self:subList(op, slot, self:carbonOf(slot), b, flags, -1)
end
-- 0x85F9B0(cat, slot, carbon, b, flags, index)
function FCP:subList(cat, slot, carbon, b, flags, index) for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    local db = Ss.db
    self:startList(cat, 3)
    local brand = (H.ec and H.ec.mode == 7 and cat) and u32(cat.nameHash) or 0
    local L
    if truthy(b) then L = S.autosculptList(H, slot, carbon, brand, flags)
    elseif H.ec then L = H.ec:partList(H, slot, carbon, brand, flags)
    else L = self:partList(slot, carbon, brand, flags) end
    local it = Ss:itemOfSlot(slot)
    local name
    if it then name = it:vf18() else name = Ss:installedName(Ss.saved, slot) end
    local ct = Ss.working.cartype
    local n, found, anyNew = 0, 0, 0
    for _, sp in ipairs(L) do for _ in next, NOJIT do end
        local skip = false
        if slot == 0x17 then sp.name = bhash(string.format("PART_BODYKIT_%02d", n))
        elseif slot == 0x4F and (ct == 7 or ct == 2) then
            local h = bhash(db:carName(ct) .. "_KIT00_SKIRT_CAPPED")
            if h ~= 0 and truthy(sp:vf34()) and sp:vf1C() == h then skip = true end
        end
        if not skip then
            self:addSub(S.PartsSubOption.new(sp:vf18(), slot, sp, b))
            if not truthy(anyNew) then anyNew = sp:vf38() end
            if slot == 0x17 and not it then
                local p = sp:vf50()
                if p ~= nil and u32(db:attr(p, "LANGUAGEHASH")) == u32(name) then found = n end
            elseif sp:vf18() == name then found = n end
            n = n + 1
        end
    end
    if truthy(anyNew) and cat then cat.newFlag = 1 end
    self:closeList()
    self:selectSub((index > -1 and index < n) and index or found)
end
local LODB_SLOTS = { 0x17, 0x2F, 0x48, 0x4A, 0x4E, 0x4F, 0x54 }
-- 0x852940(slot, list, carbon, brand, size)
function FCP:partList(slot, carbon, brand, sz) for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    local db, ct, out = Ss.db, Ss:carType(), {}
    local lodb, lodbUnlessEx = has(LODB_SLOTS, slot), slot == 0x30 or slot == 0x4D
    local p = db:find(ct, slot)
    while p ~= nil do for _ in next, NOJIT do end
        local ok = true
        local ex = db:attr(p, "A_03B83203") == 1
        if (lodb or (lodbUnlessEx and not ex)) and not db:resident(p) then ok = false end
        if ok and slot == 0x54 then
            if brand ~= 0 and u32(db:attr(p, "A_EBB03E66")) ~= u32(brand) then ok = false
            elseif sbyte(db:attr(p, "A_EB0101E2")) ~= band(sz, 0xFF) and not ex then ok = false end
        end
        if ok and not ex then
            if sbyte(db:attr(p, "A_2850A03B")) > 0 then ok = false
            elseif truthy(carbon) then if db:attr(p, "CARBONFIBRE") ~= 1 then ok = false end
            elseif db:attr(p, "CARBONFIBRE") == 1 then ok = false end
        end
        if ok and slot == 0x2F and db:attr(p, "CENTER") == 1 then ok = false end
        if ok and not S.onlineOK(db, p) then ok = false end
        if ok then out[#out + 1] = S.SelectablePart.new(H, p, slot) end
        p = db:find(ct, slot, 0, p)
    end
    return out
end
-- 0x8401F0: CARBON_HELP / NORMAL_HELP to the package
function FCP:help() for _ in next, NOJIT do end
    local P, c, sp = self.fpkg, self.sc.cur, self.sub.cur.part
    local carbonHelp = false
    if not truthy(sp:vf34()) then
        local h = self.host.ec and self.host.ec:catHash(c.nameHash) or c.nameHash
        if has(PARTS_CARBON_CATS, h) then carbonHelp = true
        elseif h == 0x0B47AB2E then carbonHelp = not truthy(self.autosculpt) end
    end
    self.host.E:send(bhash(carbonHelp and "CARBON_HELP" or "NORMAL_HELP"), nil, P, FE.T_PKG, 0xFF)
end
-- 0x840340: the toggle labels
function FCP:helpLabels() for _ in next, NOJIT do end
    local P = self.fpkg
    local h = self.host.ec and self.host.ec:catHash(self.sc.cur.nameHash) or self.sc.cur.nameHash
    if h == 0x0B47AB2E then textObj(P, 0xEFB07160, fmtGrouped(self.rim) .. '"'); labelObj(P, 0x25379D08, 0x9248AAFE); return end
    local v
    if h == 0x2283A213 then v = self.c4D elseif h == 0xA234CD03 then v = self.c4E elseif h == 0xCA4588D7 then v = self.c30 end
    if v == nil then return end
    labelObj(P, 0xEFB07160, truthy(v) and 0xDC28E79B or 0xF6CF2A8F)
    labelObj(P, 0x25379D08, 0xFA78312C)
end
-- 0x85F8F0(on, pkg): the exhaust notice; returns 0x5A02C0's result
function FCP:notice(on, pkg, msg) for _ in next, NOJIT do end
    local P, H = self.fpkg, self.host
    local function play(id) for _ in next, NOJIT do end
        local o = findObj(P, 0x57BEC6B6)
        local s = o and o:script(u32(id))
        if s then playScript(o, id) end
        return s and 1 or 0
    end
    if not truthy(on) then return play(0x16A259) end
    local t = findObj(P, 0xB008580C)
    if not t or t.type ~= 2 then notPorted("0x85F8F0 without the String 0xB008580C") end
    local s
    if H.ec then s = msg == nil and H:str(0x881F8EFA) or H:str(msg) else s = H:str(0x22105094) end
    t.runtimeText = s; t.flags = u32(bor(t.flags, 0x400000))
    local R = H.E.renderer
    local f = R:font(t.tex_hash or 0)
    if not f then notPorted("0x592140 without a font") end
    local lines = trunc(R:height(f, FE.codes(s), U.toi32(t.leading or 0), u32(t.flags), u32(t.max_width or 0), 1) / f.lineF)
    H.E:send(bhash("SET_" .. istr(lines)), nil, P, FE.T_PKG, 0xFF)
    return play(0x1CA7C0)
end
-- 0x85FCD0(cat, index): the toggle (button 4) and the rebuilt list
function FCP:toggle(h, index) for _ in next, NOJIT do end
    self:helpLabels()
    if self.host.ec then h = self.host.ec:catHash(h) end
    local Us = self.sub
    local slot, carbon, b, flags = nil, nil, self.autosculpt, 0
    if h == 0x2283A213 then self.c4D = truthy(self.c4D) and 0 or 1; slot = 0x4D; carbon = self.c4D
    elseif h == 0x0B47AB2E then self.rim = band(self.rim + 1, 0xFF); if self.rim > 0x15 then self.rim = 0x11 end; slot = 0x54; carbon = 0; b = 0; flags = self.rim
    elseif h == 0xA234CD03 then self.c4E = truthy(self.c4E) and 0 or 1; slot = 0x4E; carbon = self.c4E
    elseif h == 0xCA4588D7 then self.c30 = truthy(self.c30) and 0 or 1; slot = 0x30; carbon = self.c30
    else return end
    Us:clear()
    self:subList(self.sc.cur, slot, carbon, b, flags, index)
    self:showCat(self.sc.cur, 1)
    self:vf20()
end
function FCP:remember() for _ in next, NOJIT do end local Us = self.sub; self:selectSub(Us.cur and Us:indexOf(Us.cur) or 0) end   -- 0x8402F0
-- vf4 0x8662C0
function FCP:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    msg = u32(msg)
    local M, Us, H = self.sc, self.sub, self.host
    local Ss = H.session
    if msg == 0x9120409E and M.cur ~= nil and M.cur == M:firstReal() then return end
    if msg == 0xB5971BF1 and M.cur ~= nil and M.cur == M:lastReal() then return end
    if self.built == 0 then
        if self.allowed == 0 or not truthy(Ss.viewReady) then return end
        self:buildCategories(); self.built = 1
    end
    if self.region ~= 0x15 and (Ss.timer == 0 or Ss.timer == 0x7FFFFFFF) and truthy(Ss.viewReady) then
        Ss:resetRegion(self.region); Ss:repreview(); self.region = 0x15
    end
    if msg == 0x9120409E or msg == 0xB5971BF1 then
        local c = M.cur
        local slot = c.id
        Us:clear()
        if (H.ec and H.ec:catHash(c.nameHash) or c.nameHash) == 0x0B47AB2E and not truthy(self.autosculpt) then
            self.rim = band(self:rimOf(), 0xFF); self:subList(c, 0x54, 0, 0, self.rim, -1)
        else
            local cb = truthy(self:carbonOf(slot)) and 1 or 0
            if c.nameHash == 0x2283A213 then self.c4D = cb elseif c.nameHash == 0xA234CD03 then self.c4E = cb elseif c.nameHash == 0xCA4588D7 then self.c30 = cb end
            self:subList(c, slot, cb, self.autosculpt, 0x11, -1)
        end
        self:showCat(c, 1)
        self:vf20()
        if Us.cur then Us.cur:vf8(self.fpkg, 0x5B481ED5, 0, 0, 0) end
    end
    DS.vf4(self, msg, obj, ctl, p4)
    if msg == 0x72619778 or msg == 0x911C0A4B then self:help()
    elseif msg == 0x0C407210 then Us:refresh()
    elseif msg == 0x9120409E or msg == 0xB5971BF1 then
        self.f2C4 = trunc((S.H_ticks(H) * TICK + self.f2D0) * 4000.0 + HALF)
        self:help()
        local ecN = H.ec and H.ec:catNotice(self, M.cur.nameHash) or 0
        local cond
        if H.ec then cond = truthy(ecN) else cond = M.cur.nameHash == 0x302B9408 end
        if cond then
            local r = H.ec and 0 or Ss:slotName(0x4A, 1)
            if r == 0x28C09CCB or r == 0 then
                local k = #Us.list - Us.visible
                for i = 0, k - 1 do for _ in next, NOJIT do end Us:optAt(i).flag20 = 1 end
                Us:refresh()
            end
        end
    elseif msg == 0xC519BFC3 then
        if truthy(Us.cur.part:vf34()) then return end
        local h = H.ec and H.ec:catHash(M.cur.nameHash) or M.cur.nameHash
        local stop
        if h == 0x0B47AB2E then stop = self.autosculpt ~= 0 else stop = not has(PARTS_CARBON_CATS, h) end
        if stop then return end
        self:toggle(h, Us.cur and Us:indexOf(Us.cur) or 0)
        if Us.cur then Us.cur:vf8(self.fpkg, 0x5B481ED5, 0, 0, 0) end
    end
end
-- vf0 0x850BC0 -> 0x83FF50
function FCP:destroy() for _ in next, NOJIT do end
    local H = self.host
    H.parts = nil
    if self.view then H.highlight.b74db0 = 0; H.highlight.a7a020 = 4; H.highlight.b74db4 = 0; H.highlight.b74db1 = 0 end
    DS.destroy(self)
end

-- ================================================================== slider-widget family (SPEC 25.17)
-- 0x5F77C0(obj, id, 0): the script becomes current (rebased, time 0) unless it already is
local function scriptTo(o, id) for _ in next, NOJIT do end
    if not o then return end
    local s = o:script(u32(id))
    if not s or s == o.cur then return end
    o.cur = s; o.pkg:rebase(o, s); s.time = 0
end
-- bSPrintf for the formats these widgets use ('%s', '%d', '%%')
local function sprintf(fmt, ...) for _ in next, NOJIT do end
    local a = { ... }
    local i = 0
    return (string.gsub(fmt, "%%([%%sd])", function(c) for _ in next, NOJIT do end
        if c == "%" then return "%" end
        i = i + 1
        if c == "d" then return istr(U.toi32(tonumber(a[i]) or 0)) end
        return tostring(a[i])
    end))
end
local function showObj(o) for _ in next, NOJIT do end if o then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) end end
local function showIfHidden(o) for _ in next, NOJIT do end if o and band(o.flags, 1) ~= 0 then showObj(o) end end
local function hideIfShown(o) for _ in next, NOJIT do end if o and band(o.flags, 1) == 0 then o.flags = u32(bor(o.flags, 0x2400001)) end end
S.scriptTo, S.sprintf, S.showObj, S.showIfHidden, S.hideIfShown, S.istr = scriptTo, sprintf, showObj, showIfHidden, hideIfShown, istr

-- 0x5822F0(obj, w): the image's u1 (data +0x4C) = w / texture width, v1 (+0x50) re-normalised by the height
local function fillUV(o, w) for _ in next, NOJIT do end
    if not o then return end
    local R = o.pkg.engine.renderer
    local tx = R:tex(o.tex_hash or 0)
    local v1 = f32(f32(tx.height * FE.gF(o, 0x50)) / tx.height)
    FE.sF(o, 0x4C, f32(w / tx.width))
    FE.sF(o, 0x50, v1)
    o.flags = u32(bor(o.flags, 0x400000))
end
S.fillUV = fillUV

-- range object (vtable 0x9D046C) at slider +0x78
local RO = S.class()
S.RangeObj = RO
function RO.init(self) for _ in next, NOJIT do end
    self.base = nil; self.fill = nil; self.fillEnd = nil; self.handle = nil; self.lcap = nil; self.rcap = nil; self.value = nil
    self.max = 0; self.min = 0; self.prev = 0; self.v = 0; self.v0 = 0; self.step = 0; self.baseW = 0
    return self
end
function RO.new() for _ in next, NOJIT do end return RO.init(setmetatable({}, RO)) end
-- vfC 0x5A10D0(pkg, name)
function RO:bind(pkg, name) for _ in next, NOJIT do end
    if not pkg or not name or name == "" then return end
    local function F(fmt, ty) for _ in next, NOJIT do end
        local o = findObj(pkg, bhash((string.gsub(fmt, "%%s", name, 1))))
        if o and (ty == nil or o.type == ty) then return o end
        return nil
    end
    self.base = F("BASE_%s", 1)
    if self.base then self.baseW = extent(self.base)[1] end
    self.fill = F("FILLBAR_%s", 1); self.fillEnd = F("FILLBAREND_%s", 1); self.handle = F("HANDLE_%s")
    self.lcap = F("LEFT_CAP_%s", 1); self.rcap = F("RIGHT_CAP_%s", 1); self.value = F("VALUE_%s", 2)
end
-- vf10 0x5733E0(min, max, step, v)
function RO:set(mn, mx, step, v) for _ in next, NOJIT do end
    self.min = f32(mn); self.max = f32(mx)
    local x = f32(v)
    if not (x > self.min) then x = self.min end
    if not (x < self.max) then x = self.max end
    self.v = x; self.v0 = x; self.step = f32(step)
end
-- vf4 0x5732F0(msg): one step; 1 = moved
function RO:stepBy(msg) for _ in next, NOJIT do end
    msg = u32(msg)
    if msg ~= 0xB5971BF1 and msg ~= 0x9120409E then return 0 end
    local lim
    self.prev = self.v
    if msg == 0xB5971BF1 then local s = self.step + self.v; lim = self.max; if lim < s then self.v = lim else self.v = f32(s) end
    else local s = self.v - self.step; lim = self.min; if lim > s then self.v = lim else self.v = f32(s) end end
    if self.v == lim and self.prev == lim then self:draw(); return 0 end
    self:draw()
    return 1
end
-- vf14 0x584600(on)
function RO:show(on) for _ in next, NOJIT do end
    if truthy(on) then for _, o in ipairs({ self.base or false, self.fill or false, self.fillEnd or false, self.value or false, self.handle or false }) do for _ in next, NOJIT do end if o then showObj(o) end end
    else for _, o in ipairs({ self.value or false, self.base or false, self.fill or false, self.fillEnd or false, self.handle or false }) do for _ in next, NOJIT do end if o then o.flags = u32(bor(o.flags, 0x2400001)) end end end
end
function RO:play(id) for _ in next, NOJIT do end for _, o in ipairs({ self.base or false, self.fill or false, self.fillEnd or false, self.value or false, self.handle or false }) do for _ in next, NOJIT do end if o then playScript(o, id) end end end
-- vf20 0x5A1290: the fill bar's width, its end piece and the value text
function RO:draw() for _ in next, NOJIT do end
    local range = f32(self.max - self.min)
    if range == 0 then self.max = 1.0; self.min = 0; range = 1.0 end
    local m0 = minCorner(self.fill)
    local t = (self.v - self.min) / range
    local w = f32(self.fillEnd and (self.baseW - 6.0) * t or t * self.baseW)
    local e = extent(self.fill)
    setSize(self.fill, w, e[2])
    local m1 = minCorner(self.fill)
    setByMin(self.fill, m0[1], m1[2])
    if self.fillEnd then
        local me = minCorner(self.fillEnd)
        setByMin(self.fillEnd, self.v > 0 and f32(m0[1] + w) or m0[1], me[2])
    end
    fillUV(self.fill, w)
    if self.value then setText(self.value, istr(trunc(self.v))) end
end
-- 0x573430: ftol(ceil((value - min) / range x 100 - 0.5)), 0 for value <= 0
function RO:percent() for _ in next, NOJIT do end
    local range = f32(self.max - self.min)
    if range == 0 then self.max = 1.0; self.min = 0; range = 1.0 end
    local x = self.v > 0 and ((self.v - self.min) / range) * 100.0 - 0.5 or 0.0
    return trunc(math.ceil(x))
end

-- slider value object 0x587E00(&name, enabled, id) (vtable 0x9D181C)
local SL = S.class()
S.Slider = SL
function SL.init(self, host, name, enabled, id) for _ in next, NOJIT do end
    self.host = host; self.name = u32(name or 0)
    self.b10 = 1; self.pkg = nil
    self.label = nil; self.textGroup = nil; self.data = nil; self.under = nil; self.larrow = nil; self.rarrow = nil
    self.baseImg = nil; self.fillImg = nil; self.fillEndImg = nil; self.blinker = nil; self.amount = nil
    self.key = ""
    self.enabled = truthy(enabled) and 1 or 0; self.b65 = 0; self.id = id
    self.s6C = 0x7AB5521A; self.s70 = 0x36819D93; self.changed = 0
    self.range = RO.new()
    self.range:set(0, 1.0, 0.10000000149011612, 0)
    return self
end
-- vf04 0x592D40: the bar, the name and the percentage
function SL:update() for _ in next, NOJIT do end
    local H = self.host
    self.range:draw()
    if self.label and self.name ~= 0 then setText(self.label, sprintf(H:str(self.name))) end
    if self.amount then showIfHidden(self.amount); setText(self.amount, sprintf(H:str(0x5C9D9C7A), istr(self.range:percent()))) end
end
-- 0x587570(mask) / 0x587680(mask)
function SL:groups(mask, on) for _ in next, NOJIT do end
    local G = {}
    if band(mask, 2) ~= 0 then G[#G + 1] = self.label or false end
    if band(mask, 4) ~= 0 then G[#G + 1] = self.textGroup or false; G[#G + 1] = self.under or false end
    if band(mask, 0x10) ~= 0 then G[#G + 1] = self.baseImg or false; G[#G + 1] = self.fillImg or false; G[#G + 1] = self.fillEndImg or false; G[#G + 1] = self.amount or false end
    for _, o in ipairs(G) do for _ in next, NOJIT do end if o then if truthy(on) then showIfHidden(o) else hideIfShown(o) end end end
    if band(mask, 0x20) ~= 0 and self.blinker then
        if truthy(on) then if band(self.blinker.flags, 1) ~= 0 then showObj(self.blinker); scriptTo(self.blinker, 0x0280164F) end
        else hideIfShown(self.blinker) end
    end
end
function SL:vf08() for _ in next, NOJIT do end self.range:bind(self.pkg, self.key); self:groups(0x12, 1); self:groups(0x24, 0); self:update() end   -- 0x587F10
function SL:vf0C() for _ in next, NOJIT do end self:groups(0x12, 0); self.range:show(0) end    -- 0x587F60
function SL:vf10(pkg, msg) for _ in next, NOJIT do end notPorted("slider vf10 (pure in 0x9D181C)") end
-- 0x5A42E0(msg)
function SL:stepMsg(msg) for _ in next, NOJIT do end
    if self.range:stepBy(msg) ~= 0 then self.changed = 1 else self.changed = 0 end
    self:arrow(0, self.range.v ~= self.range.min); self:arrow(1, self.range.v ~= self.range.max)
end
-- 0x5A3A90 / 0x5A3B40
function SL:arrow(right, on) for _ in next, NOJIT do end
    local o = truthy(right) and self.rarrow or self.larrow
    local id = truthy(on) and 0x6EBBFB68 or 0xFB12D252
    if o then scriptTo(o, id); return end
    if not self.pkg then return end
    local p = findObj(self.pkg, truthy(right) and 0x9345E4A7 or 0xD1CDA594)
    if p then playScript(p, id) end
end
function SL:vf18(pkg) for _ in next, NOJIT do end if self.label then pkg:setFocus(self.label, true, 1); playScript(self.label, 0x249DB7B7) end; self.range:play(0x249DB7B7) end   -- 0x5A4280
function SL:vf1C() for _ in next, NOJIT do end if self.label then playScript(self.label, 0x7AB5521A) end; self.range:play(0x7AB5521A) end   -- 0x576F50
function SL:vf24(b) for _ in next, NOJIT do end self.enabled = truthy(b) and 1 or 0 end
function SL:vf28() for _ in next, NOJIT do end self.enabled = 0 end
function SL:vf34() for _ in next, NOJIT do end self.enabled = 1 end
function SL:vf30() for _ in next, NOJIT do end return self.changed end
-- vf2C 0x5A4380
function SL:vf2C() for _ in next, NOJIT do end
    self:scripts()
    if self.enabled ~= 0 then self:arrow(0, self.range.v ~= self.range.min); self:arrow(1, self.range.v ~= self.range.max)
    else self:arrow(0, 0); self:arrow(1, 0) end
end
-- 0x587720
function SL:scripts() for _ in next, NOJIT do end
    local en = self.enabled ~= 0
    local a = en and 0x249DB7B7 or 0x7AB5521A
    local b = en and 0x1744B3 or 0x163C76
    local function pick(o) for _ in next, NOJIT do end if not o then return end; playScript(o, o:script(u32(a)) and a or b) end
    pick(self.label)
    if self.textGroup and en then a = 0x1744B3 end
    pick(self.textGroup)
    if self.b10 == 0 then hideIfShown(self.amount) end
end
-- ride-height slider 0x8512B0(&name, part, min, max)
local RHS = S.class(SL)
S.RideHeightSlider = RHS
function RHS.new(host, name, part, mn, mx) for _ in next, NOJIT do end
    local self = SL.init(setmetatable({}, RHS), host, name, 1, 0)
    self.part = part
    self.range:set(mn, mx, 0.15000000596046448, part.value)
    return self
end
function RHS:vf10(pkg, msg) for _ in next, NOJIT do end self:stepMsg(msg); self.part.value = self.range.v; self.part:vf10(0); self:update() end   -- 0x851330

-- widget option 0x586B70(nameHash, slider) (vtable 0x9D1638, kind 3)
local WO = S.class()
S.WidgetOption = WO
function WO.new(h, slider) for _ in next, NOJIT do end
    local self = setmetatable({ h0C = u32(h), obj = nil, x = 0, y = 0, colour = 0, flag20 = 0, w = 0, h = 0,
        nameHash = slider.name, id = 0, b34 = 0, kind = 3, slider = slider, amount = nil, f44 = 0,
        enabled = slider.enabled, fade = 0, dirty = 0 }, WO)
    if truthy(slider.enabled) then slider:vf24(1) else slider:vf28() end
    return self
end
-- vf04 0x5B1930(pkg, prefix, &n, &flags)
function WO:bind(host, pkg, prefix, n, flags) for _ in next, NOJIT do end
    self.obj = findObj(pkg, fhash(prefix .. n))
    if not self.obj then return 0 end
    local e = extent(self.obj); self.w = e[1]; self.h = e[2]
    self.colour = colourARGB(self.obj)
    self:bindSlider(pkg, n)
    self:vf20(self.enabled)
    self:vf2C()
    return 1
end
-- 0x5B14F0(pkg, &n)
function WO:bindSlider(pkg, n) for _ in next, NOJIT do end
    local Sl = self.slider
    local function F(s, ty) for _ in next, NOJIT do end local o = findObj(pkg, fhash(s)); if o and (ty == nil or o.type == ty) then return o end return nil end
    Sl.pkg = pkg
    Sl.label = F("OPTION_NAME_" .. n, 5)
    local base, fill, en = F("BASE_SLIDER_" .. n, 1), F("FILLBAR_SLIDER_" .. n, 1), F("FILLBAREND_SLIDER_" .. n, 1)
    self.amount = F("OPTION_PERCENT_AMOUNT_" .. n) or F("ACTIVE_REGION_AMOUNT") or F("ACTIVE_REGION_AMOUNT", 2)
    Sl.baseImg = base; Sl.fillImg = fill; Sl.amount = self.amount; Sl.fillEndImg = en
    Sl.key = string.sub("SLIDER_" .. n, 1, 0x20)
    Sl.textGroup = F("TEXT_GROUP_" .. n); Sl.data = F("OPTION_DATA_" .. n, 2); Sl.under = F("TEXT_UNDER_" .. n, 1)
    Sl.blinker = F("BLINKER_" .. n, 1)
    Sl.larrow = F("LEFT_ARROW"); Sl.rarrow = F("RIGHT_ARROW")
end
local WO_FWD = { 0x9120409E, 0xB5971BF1, 0x72619778, 0x911C0A4B, 0x0C407210 }
-- vf08 0x586C80(pkg, msg)
function WO:vf8(pkg, msg) for _ in next, NOJIT do end
    if not truthy(self.enabled) or not self.slider then return end
    self.slider:vf10(pkg, msg)
    msg = u32(msg)
    if has(WO_FWD, msg) then self.host.root:active():vf118(self.slider.id, msg) end
end
function WO:vfC() for _ in next, NOJIT do end self.slider:vf2C() end                   -- 0x576210
function WO:vf10() for _ in next, NOJIT do end end
function WO:vf14() for _ in next, NOJIT do end end
function WO:vf18() for _ in next, NOJIT do end if self.obj then local e = extent(self.obj); self.w = e[1]; self.h = e[2] end end   -- 0x59A200
function WO:vf1C() for _ in next, NOJIT do end return self.host:str(self.nameHash) end -- 0x583E20
function WO:vf20(en) for _ in next, NOJIT do end                                       -- 0x576220
    self.enabled = truthy(en) and 1 or 0
    if self.slider then if truthy(en) then self.slider:vf24(1) else self.slider:vf28() end end
end
function WO:vf24() for _ in next, NOJIT do end if self.slider then return self.slider.enabled end return self.enabled end   -- 0x576250
function WO:vf28() for _ in next, NOJIT do end showObj(self.obj); if self.slider then self.slider:vf08(); self.slider:update() end end   -- 0x586D10
function WO:vf2C() for _ in next, NOJIT do end hide(self.obj) end

-- the ride-height part (0x14 bytes, vtable 0x9F9ED0): +0x10 the value (working record +0x468)
local RHP = S.class()
S.RideHeightPart = RHP
function RHP.new(host, value) for _ in next, NOJIT do end return setmetatable({ host = host, value = f32(value), name = 0x881F8EFA }, RHP) end
function RHP:vf04() for _ in next, NOJIT do end return 0x134 end
function RHP:vf08() for _ in next, NOJIT do end return RHP.new(self.host, self.value) end  -- 0x853320
function RHP:vf0C(rec) for _ in next, NOJIT do end if rec then rec.extra.h468 = self.value end return 1 end   -- 0x843090
function RHP:vf10(b) for _ in next, NOJIT do end self.host.session:previewSlot3(self, b) end   -- 0x866A80 -> 0x8659B0
function RHP:vf18() for _ in next, NOJIT do end return 0xB58BA9E8 end
function RHP:vf1C() for _ in next, NOJIT do end return 0 end
function RHP:vf20() for _ in next, NOJIT do end return 0xCF2CF131 end
function RHP:vf24() for _ in next, NOJIT do end return self:vf18() end
function RHP:vf28() for _ in next, NOJIT do end return 0x7CC43410 end
function RHP:vf2C() for _ in next, NOJIT do end local H = self.host; if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then return 0 end; notPorted("0x8430F0 career price (0x4B1320)") end
function RHP:vf30() for _ in next, NOJIT do end return 1 end
function RHP:vf34() for _ in next, NOJIT do end return 0 end
function RHP:vf38() for _ in next, NOJIT do end return 0 end
function RHP:vf3C() for _ in next, NOJIT do end end
function RHP:vf40() for _ in next, NOJIT do end return 1 end
function RHP:vf44() for _ in next, NOJIT do end return 0 end
function RHP:vf48() for _ in next, NOJIT do end return 0 end
function RHP:vf50() for _ in next, NOJIT do end return nil end
function RHP:vf54() for _ in next, NOJIT do end return 0x6A end
-- FeVisualRideHeight (factory 0x574D80, ctor 0x860590): icon scroller kind 3, flags 0x3A, spacing 0, visible 6
local FRH = S.class(IS)
S.FeVisualRideHeight = FRH
function FRH.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FRH), host, a, 3, 0x3A, 0.0, 6)
    self.part = nil
    self:build()
    return self
end
function FRH:vf8sound(msg, i) for _ in next, NOJIT do end return S.sliderSound(self, msg, i) end   -- vf08 0x576790
-- 0x85B5C0
function FRH:build() for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    self.part = RHP.new(H, Ss.working.extra.h468 or 0)
    if truthy(H:g5792A0(0)) or truthy(H.g_bbaaa5) then notPorted("0x85B5C0 career price texts") end
    local o = findObj(self.fpkg, 0xC35E41CF)
    if o then hide(o) end
    local lo, hi = Ss:rideRange()
    local sl = RHS.new(H, 0x0DE4672D, self.part, lo, hi)
    self:addOption(WO.new(fhash("OPTION_1"), sl))
    self:vf1C(); self:vfC(0); self:vf20()
end
function FRH:destroy() for _ in next, NOJIT do end self.part = nil; IS.destroy(self) end
end
