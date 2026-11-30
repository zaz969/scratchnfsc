--@name NFSC FE screens (f: Autosculpt, dialog, perf bar)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part f (JS lines 2536-2958): the Autosculpt part / list / slider /
-- screens / child manager (SPEC.md 25.20), FeDialog 0x5C9C10 and the rating bar 0x5732B0. The JS's comments cite every
-- rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, arshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.arshift
local notPorted, fhash, bhash, findObj, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.has, S.truthy
local setText, setSize, extent, minCorner, setByMin, fillUV, showObj = S.setText, S.setSize, S.extent, S.minCorner, S.setByMin, S.fillUV, S.showObj
local HALF, TICK = S.HALF, S.TICK
local IS, SEL, SL = S.IconScrollerScreen, S.SelectablePart, S.Slider
local function sbyte(v) for _ in next, NOJIT do end return arshift(lshift(v, 24), 24) end

local SLOT_NAME = { [0x2F] = "EXHAUST", [0x30] = "SPOILER", [0x48] = "FRONT_BUMPER", [0x4A] = "REAR_BUMPER", [0x4C] = "ROOF", [0x4D] = "ROOF_SCOOP",
    [0x4E] = "HOOD", [0x4F] = "SKIRT", [0x54] = "FRONT_WHEEL" }
-- Autosculpt selectable part (0x24 bytes, vtable 0x9F9F48): +0x1C region, +0x20 the part's own 11 values or nil
local ASP = S.class(SEL)
S.AutosculptPart = ASP
function ASP.new(host, part, slot, name) for _ in next, NOJIT do end
    local self = SEL.init(setmetatable({}, ASP), host, part, slot, name)
    self.region = S.asRegion(slot); self.vals = nil
    return self
end
function ASP:vf08() for _ in next, NOJIT do end                                        -- 0x853410
    local c = ASP.new(self.host, self:vf50(), self:vf54(), self.name)
    c.region = self.region; c.vals = self.host.session.working:sculptCopy(self.region)
    return c
end
function ASP:vf0C(rec, flag) for _ in next, NOJIT do end                               -- 0x843230
    rec = rec or self.host.session.working
    SEL.vf0C(self, rec, flag)
    if self.vals then rec:sculptRegion(self.region, self.vals) end
end
function ASP:vf10(b) for _ in next, NOJIT do end self.host.session:previewSlot5(self, b) end   -- 0x866AA0 -> 0x865B10
function ASP:vf20() for _ in next, NOJIT do end return truthy(self:vf34()) and 0xCF2CF131 or 0x663D2A11 end   -- 0x853380
function ASP:vf24() for _ in next, NOJIT do end return bhash("CART_ITEM_DESC_AS_" .. SLOT_NAME[self.slot]) end   -- 0x8432F0
function ASP:vf28() for _ in next, NOJIT do end return self:vf18() end
function ASP:vf40() for _ in next, NOJIT do end return 1 end
function ASP:vf4C() for _ in next, NOJIT do end self.host:setVar(0x4290, 1); self.host:setVar(0x4359, 1) end   -- 0x843470
function ASP:vf68() for _ in next, NOJIT do end                                        -- 0x8434A0: becomes selection slot 5
    local Ss = self.host.session
    if Ss.sel[5] == self then return end
    Ss.selObj = nil
    for i = 0, 4 do for _ in next, NOJIT do end Ss.sel[i] = nil end
    Ss.sel[5] = self
end
function ASP:vf6C() for _ in next, NOJIT do end return self.vals ~= nil and 1 or 0 end -- 0x8533A0

local LODB_SLOTS = { 0x17, 0x2F, 0x48, 0x4A, 0x4E, 0x4F, 0x54 }
-- 0x8534A0(slot, list, carbon, brand, size): the Autosculpt list
function S.autosculptList(H, slot, carbon, brand, sz) for _ in next, NOJIT do end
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
            if not (sbyte(db:attr(p, "A_2850A03B")) > 0) then ok = false
            elseif truthy(carbon) then if db:attr(p, "CARBONFIBRE") ~= 1 then ok = false end
            elseif db:attr(p, "CARBONFIBRE") == 1 then ok = false end
        end
        if ok and slot == 0x2F and db:attr(p, "CENTER") == 1 then ok = false end
        if ok and not S.onlineOK(db, p) then ok = false end
        if ok then
            local sp = ASP.new(H, p, slot)
            if Ss:itemOfSlot(slot) then notPorted("0x8534A0 with a cart item") end
            local inst = Ss.saved:installed(slot)
            if inst ~= nil and db:attr(inst, "A_03B83203") ~= 1 and db:nameHash(sp:vf50()) == db:nameHash(inst) then sp.vals = Ss.working:sculptCopy(sp.region) end
            out[#out + 1] = sp
        end
        p = db:find(ct, slot, 0, p)
    end
    return out
end

-- 0x570460(obj, on)
local function vis(o, on) for _ in next, NOJIT do end
    if not o then return end
    if truthy(on) then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) else o.flags = u32(bor(o.flags, 1, 0x2400000)) end
end
S.vis = vis
-- Autosculpt zone slider 0x85AF10(&name, part, zone, obj, enabled)
local ASL = S.class(SL)
S.AutosculptSlider = ASL
function ASL.new(host, name, part, zone, obj, enabled) for _ in next, NOJIT do end
    local self = SL.init(setmetatable({}, ASL), host, name, enabled, 0)
    self.part = part; self.zone = zone; self.obj = obj; self.fast = 0; self.slow = 0; self.last = 0
    vis(obj, 0)
    local v = host.session.working:sculptGet(part.region, zone)
    self:steps()
    self.range:set(0, 1.0, self.slow, v)
    self.last = 0
    return self
end
-- 0x8511B0
function ASL:steps() for _ in next, NOJIT do end
    local A = self.host.session:customizationAttrib()
    self.fast = f32(A.f2120C056 * 0.009999999776482582)
    self.slow = f32(A.f863A8D57 * 0.009999999776482582)
    self.range.step = self.slow
end
-- vf10 0x85B020(pkg, msg)
function ASL:vf10(pkg, msg) for _ in next, NOJIT do end
    local H = self.host
    local Ss, hl = H.session, H.highlight
    msg = u32(msg)
    if msg == 0x911C0A4B or msg == 0x5B481ED5 or msg == 0x72619778 then
        hl.b74db0 = 1; hl.a7a020 = self.part.region; hl.b74db4 = self.zone
        vis(self.obj, 0)
    elseif msg == 0x9120409E or msg == 0xB5971BF1 then
        local now = H.ticks
        local dt = f32(f32(now * TICK) - f32(self.last * TICK))
        if dt > 0.11999999731779099 or dt ~= dt then self.range.step = self.slow else self.range.step = self.fast end
        self.last = trunc(f32(f32(f32(now * TICK) * 4000.0) + HALF))
        self:stepMsg(msg)
        local v = self.range.v
        Ss.sculptLive = 1
        if self.part.vals then self.part.vals[self.zone] = v end
        Ss.working:sculptSet(self.part.region, self.zone, v)
        self.part:vf10(0)
        H:careerStat(0x27, 1)
    end
    self:update()
end
-- vf8 0x576790 (FE sound of FeAutosculpt<Region> / FeVisualRideHeight)
function S.sliderSound(screen, msg, i) for _ in next, NOJIT do end
    msg = u32(msg)
    if msg ~= 0x637F39CF and msg ~= 0xB56D1ABC then return IS.vf8sound(screen, msg, i) end
    local c = screen.sc.cur
    if c and c.kind == 3 and c.slider and not truthy(c.slider:vf30()) then return -1 end
    return i
end

-- FeAutosculpt<Region> (ctor 0x85B1D0, vtable 0x9FAA74): icon scroller kind 3, flags 0x3A, spacing 0, visible 6
local FAS = S.class(IS)
S.FeAutosculpt = FAS
function FAS.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FAS), host, a, 3, 0x3A, 0.0, 6)
    self.view = host.session; self.built = 0
    host.autosculpt = self
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then host.E:send(0x56C64BEC, nil, self.fpkg, FE.T_PKG, 0xFF) end
    return self
end
-- vf04 0x85B460
function FAS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    if truthy(Ss.viewReady) and self.built == 0 then
        local sp = Ss.sel[5]
        if not truthy(Ss:inCart(sp)) then Ss:resetRegion(sp.region); Ss:repreview() end
        self:build()
        self.built = 1
        return
    end
    if self.built ~= 1 then return end
    IS.vf4(self, msg, obj, ctl, p4)
    if not truthy(Ss.view.f68) then Ss.view.f68 = 1 end
    if u32(msg) == 0xC519BFC2 then Ss.view.f64 = 0 end
end
function FAS:vf8sound(msg, i) for _ in next, NOJIT do end return S.sliderSound(self, msg, i) end
-- 0x85B350: one slider per zone
function FAS:build() for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    local sp = Ss.sel[5]
    local o = findObj(self.fpkg, 0x44CEC5F5)
    local str = (o and o.type == 2) and o or nil
    local n = Ss:sculptState():zoneCount(sp.region)
    local en = sp:vf40()
    for i = 0, n - 1 do for _ in next, NOJIT do end
        local sl = ASL.new(H, bhash("CUST_AUTOSCULPT_ZONE" .. (i + 1)), sp, i, str, en)
        self:addOption(S.WidgetOption.new(bhash("OPTION_" .. (i + 1)), sl))
    end
    self:vf1C(); self:vf20()
end
function FAS:destroy() for _ in next, NOJIT do end local H = self.host; H.autosculpt = nil; H.session.sculptLive = 0; IS.destroy(self) end   -- 0x8602E0

-- Autosculpt child manager (0x846A60, vtable 0x9F8560; [0xBBAB04] = it)
local AS_STATE = { [0x48] = 4, [0x4A] = 5, [0x4F] = 6, [0x2F] = 7, [0x4E] = 8, [0x4D] = 9, [0x30] = 0xA, [0x54] = 0xB, [0x4C] = 0xC }
local AS_PKG = { [0x2F] = "FeAutosculptExhaust.fng", [0x30] = "FeAutosculptSpoiler.fng", [0x48] = "FeAutosculptFrontBumper.fng", [0x4A] = "FeAutosculptRearBumper.fng",
    [0x4C] = "FeAutosculptTop.fng", [0x4D] = "FeAutosculptRoof.fng", [0x4E] = "FeAutosculptHood.fng", [0x4F] = "FeAutosculptSkirt.fng", [0x54] = "FeAutosculptWheel.fng" }
local AS_STATE_REGION = { [4] = 0, [5] = 1, [6] = 2, [7] = 8, [8] = 4, [9] = 6, [0xA] = 5, [0xB] = 3, [0xC] = 7 }
local ASM = S.class(S.Manager)
S.AutosculptManager = ASM
function ASM.new(host, parent) for _ in next, NOJIT do end
    local self = S.Manager.init(setmetatable({}, ASM), host, parent, 0)
    self.f31 = -1; self.f32 = 0
    host.asManager = self
    return self
end
function ASM:vf120() for _ in next, NOJIT do end return "FeCustomizeParts.fng" end     -- 0x846AA0
function ASM:vf11C(slot) for _ in next, NOJIT do end return AS_PKG[slot] end            -- 0x846F20
function ASM:vf1C() for _ in next, NOJIT do end self.f32 = self.host:clock(); self.host:setVar(0x4318, 1); self:showScreen(self:vf120(), 0xE) end   -- 0x846AF0
function ASM:vf20(screen) for _ in next, NOJIT do end if self.state ~= 0xE then S.Manager.vf20(self, screen) end end   -- 0x8470A0
function ASM:vf28(h) for _ in next, NOJIT do end local s = self.state; if s == 0 then self:returnTo(0xE) elseif s == 1 or s == 2 then self:returnTo(self.f31) end end   -- 0x846E10
function ASM:vf34(n) for _ in next, NOJIT do end                                       -- 0x863600
    if self.state == 3 then
        if self.screenName == "FeCustomizeParts.fng" then self.host.session:refresh() end
        self:showScreen(self.screenName, self.prev); return
    end
    if self.state == 0xD then if n == 0 then self:popWith(2) elseif n > 0 and n < 3 then self:showScreen("FeCustomizeParts.fng", 0xE) end end
end
function ASM:vf3C() for _ in next, NOJIT do end                                        -- 0x846B30
    local s, H = self.state, self.host
    if s >= 4 and s <= 0xC then
        if truthy(H:g5792A0(0)) or truthy(H.g_bbaaa5) then notPorted("0x846B30 career help (0x62E860 / 0x62E8B0, 0x49D360)") end
        return
    end
    if s ~= 0xE then return end
    local k = (truthy(H:g5792A0(0)) or truthy(H.g_bbaaa5)) and "b29489" or "b29488"
    if not truthy(H.profile[k]) then H.profile[k] = 1; self:setState(0) end
end
function ASM:vf68(msg, i) for _ in next, NOJIT do end                                  -- 0x8470B0
    msg = u32(msg)
    if msg == 0x0C407210 then
        if self.state ~= 0xE then return i end
        local Ss, P = self.host.session, self.host.parts
        local sel = Ss:firstSel()
        if not sel or not truthy(P.built) then return -1 end
        if not truthy(sel:vf30()) or truthy(P.sub.cur.flag20) then return 7 end
        return i
    end
    return msg == 0x610FB236 and -1 or i
end
function ASM:vf74(id, fl) for _ in next, NOJIT do end                                  -- 0x868950
    if self.state ~= 0xE then return end
    local H = self.host
    local Ss, P = H.session, H.parts
    Ss.sculptLive = 0
    Ss:deferred(1)
    local sel = Ss:firstSel()
    if not sel or not truthy(sel:vf30()) or truthy(P.sub.cur.flag20) then return end
    P:remember()
    if truthy(P.sub.cur.part:vf34()) then Ss:addToCart(); return end
    Ss:pinAndFlush()
    self:pushScreen(self:vf11C(id), AS_STATE[id] or -1, 1)
end
function ASM:vf78() for _ in next, NOJIT do end                                        -- 0x868A80
    if self.state > 3 and self.state < 0xD then
        local Ss = self.host.session
        Ss:addToCart(); Ss.sculptLive = 0
        self:pushScreen(self:vf120(), 0xE, 1)
        Ss.view.f64 = 0
    end
end
function ASM:vf7C() for _ in next, NOJIT do end                                        -- 0x863700 (back)
    local s, H = self.state, self.host
    local Ss = H.session
    local r = AS_STATE_REGION[s]
    if r ~= nil then
        Ss:zeroRideRegion(r)
        Ss:refresh(); Ss.view.f64 = 0
        Ss.sculptLive = 0
        self:backScreen(self:vf120(), 0xE, 1)
        return
    end
    if s == 0xE then
        H:setVar(0x4366, trunc(H:clockSeconds(self.f32)))
        H.parts.region = 0x15
        Ss.sculptLive = 0
        self:popWith(1)
    end
end
function ASM:btnPress(n) for _ in next, NOJIT do end
    local Ss = self.host.session
    if n == 1 then
        if Ss.car ~= nil and Ss.car ~= -1 and self.state == 0xE then notPorted("0x846D00 showcase child 0x59BBA0 (state 3)") end
        return
    end
    if n == 10 and self.state ~= 0xE then Ss.view:orbit(1.0, 1) end
    if n == 11 and self.state ~= 0xE then Ss.view:orbit(1.0, 0) end
end
function ASM:btnRelease(n) for _ in next, NOJIT do end
    local Ss = self.host.session
    if n == 10 and self.state ~= 0xE then Ss.view:orbit(0, 1) end
    if n == 11 and self.state ~= 0xE then Ss.view:orbit(0, 0) end
end
function ASM:vfE8() for _ in next, NOJIT do end if self.state == 0xE then self.host:exitMenu() end end   -- 0x846EA0 (PORT_EXCEPTIONS 17)
function ASM:vfFC() for _ in next, NOJIT do end                                        -- 0x854740
    local s, H = self.state, self.host
    local Ss = H.session
    local r = AS_STATE_REGION[s]
    if r ~= nil then
        local sc = H.autosculpt.sc
        sc.spacingN = 3; sc.visible = 2
        Ss.sel[5].region = r
        Ss.view.f68 = 1
        return
    end
    if s ~= 0xE then return end
    Ss.view.f68 = 0
    local P = H.parts
    P.autosculpt = 1; P.allowed = 1
    P:title(truthy(P.autosculpt) and 0x6E4647F2 or 0xA30ABF08)
end
function ASM:vf100() for _ in next, NOJIT do end end
function ASM:vf10C() for _ in next, NOJIT do end                                       -- 0x846E50
    local H, s = self.host, self.state
    local t = s == 0 and 0x015D3C4B or s == 1 and 0x285B9DC0 or s == 2 and 0xDB6160FF or nil
    if t ~= nil then H:dialog(H:str(t), H:str(0x417B2601), nil, nil) end
end
function ASM:destroy() for _ in next, NOJIT do end self.host.asManager = nil end      -- 0x846AD0

-- ================================================================== FeDialog (ctor 0x5C9C10, vtable 0x9D4FE8)
local DLG_BTN_A, DLG_BTN_B = { 0xD93FE803, 0x263A24C4, 0x73346185 }, { 0xD8BAEF95, 0x25B52C56, 0x72AF6917 }
-- 0x583B10(obj, text): a String's raw text (flags 0x400002); a group's Strings
local function setTextAll(o, s) for _ in next, NOJIT do end
    if not o then return end
    local function one(x) for _ in next, NOJIT do end x.runtimeText = s; x.flags = u32(bor(x.flags, 0x400002)) end
    if o.type == 2 then one(o)
    elseif o.type == 5 then
        local function w(g) for _ in next, NOJIT do end for _, c in ipairs(g.children) do for _ in next, NOJIT do end if c.type == 2 then one(c) end; if c.type == 5 then w(c) end end end
        w(o)
    end
end
S.setTextAll = setTextAll
local function findBtn(P, h) for _ in next, NOJIT do end for _, x in ipairs(P.buttons) do for _ in next, NOJIT do end if u32(x.hash) == h then return x end end return nil end
local FD = S.class(S.MenuScreen)
S.FeDialog = FD
function FD.new(host, a) for _ in next, NOJIT do end
    local self = S.MenuScreen.init(setmetatable({}, FD), host, a)
    self.f28 = 0
    self.table = DLG_BTN_A
    host.dialogScreen = self
    self:setup()
    return self
end
-- vf08 0x598C10 (FE sound)
function FD:vf8sound(msg, i) for _ in next, NOJIT do end
    msg = u32(msg)
    if msg ~= 0x480DF13F and msg ~= 0xB205316C then return i end
    local f = self.fpkg and self.fpkg.focus or nil
    if not f then return -1 end
    if u32(f.hash) == u32(self.f28) then return -1 end
    self.f28 = u32(f.hash)
    return i
end
-- 0x5C5330
function FD:setup() for _ in next, NOJIT do end
    local H = self.host
    local R, P = H.dialogReq, self.fpkg
    local function F(h) for _ in next, NOJIT do end return findObj(P, h) end
    if not R then notPorted("0x5C5330 without a request") end
    if truthy(R.custom) then notPorted("0x5C51B0 (custom dialog)") end
    local msg = F(0xC49A35E6)
    if msg then showObj(msg) end
    if msg then setTextAll(msg, R.text) end
    local o8 = F(0x8F095FD5)
    if o8 then o8.flags = u32(bor(o8.flags, 0x2400001)) end
    local t = F(0x7EC0107A)
    local tx = (t and t.type == 2) and t or nil
    if not tx then notPorted("0x5C5330 without the String 0x7EC0107A") end
    local Rn = H.E.renderer
    local f = Rn:font(tx.tex_hash or 0)
    if not f then notPorted("0x591FA0 without a font") end
    local txt = FE.codes(tx.runtimeText ~= nil and tx.runtimeText or (tx.text or ""))
    local lines = trunc(f32(Rn:height(f, txt, U.toi32(tx.leading or 0), u32(tx.flags), u32(tx.max_width or 0), band(band(bit.rshift(u32(tx.justification or 0), 2), 0xFFFFFF01), 1)) / f.lineF))
    H:sendNamed(bhash("SET_" .. S.istr(lines)), self.name, FE.T_PKG, 0xFF)
    H:sendNamed(0x02B7A63D, self.name, FE.T_PKG, 0xFF)
    local bt = F(0xDA473D2F)
    local bs = (bt and bt.type == 2) and bt or nil
    if not bs then notPorted("0x5C5330 without the String 0xDA473D2F") end
    local bf = Rn:font(bs.tex_hash or 0)
    self.table = DLG_BTN_A
    local function shortBtns() for _ in next, NOJIT do end
        local o = F(0x794DE656); if o then showObj(o) end
        local q = F(0x86C5C568); if q then q.flags = u32(bor(q.flags, 0x2400001)) end
    end
    shortBtns()
    local maxW = f32(u32(bs.max_width or 0))
    for i = 1, #R.buttons do for _ in next, NOJIT do end
        local w = S.maxLineWidth(Rn, bf, FE.codes(R.buttons[i]))
        if f32(w + 10.0) > maxW then
            local o = F(0x794DE656); if o then o.flags = u32(bor(o.flags, 0x2400001)) end
            local q = F(0x86C5C568); if q then showObj(q) end
            self.table = DLG_BTN_B
            break
        end
    end
    for k = 1, 3 do for _ in next, NOJIT do end
        for _, h in ipairs({ DLG_BTN_A[k], DLG_BTN_B[k] }) do for _ in next, NOJIT do end
            local b = findBtn(P, h)
            if b then b.flags = u32(bor(b.flags, 0x4000000)) end
            local o = F(h)
            if o then o.flags = u32(bor(o.flags, 0x2400001)) end
        end
    end
    for i = 1, #R.buttons do for _ in next, NOJIT do end
        local h = self.table[i]
        setTextAll(F(h), R.buttons[i])
        local b = findBtn(P, h)
        if b then b.flags = u32(band(b.flags, bnot(0x4000000))) end
        local o = F(h)
        if o then showObj(o) end
    end
    local b0 = findBtn(P, self.table[1])
    if b0 then P:setFocus(b0, true, 1) end
    self.f28 = self.table[1]
    H.dialogReq = nil
end
function FD:destroy() for _ in next, NOJIT do end self.host.dialogScreen = nil; S.MenuScreen.destroy(self) end   -- 0x5C5310

-- ================================================================== performance (SPEC 25.18)
-- rating bar (ctor 0x5732B0, vtable 0x9D12F4)
local RO = S.RangeObj
local PB = S.class(RO)
S.PerfBar = PB
function PB.new() for _ in next, NOJIT do end
    local self = RO.init(setmetatable({}, PB))
    self.preview = nil; self.v2 = 0; self.off = 0
    return self
end
function PB:bind(pkg, name) for _ in next, NOJIT do end                                -- vfC 0x5A13F0
    RO.bind(self, pkg, name)
    if not pkg or not name or name == "" then return end
    local o = findObj(pkg, bhash("PREVIEWBAR_" .. name))
    self.preview = (o and o.type == 1) and o or nil
end
function PB:setup(pkg, name, mn, mx, step, v, v2, off) for _ in next, NOJIT do end self.off = f32(off); self:bind(pkg, name); self:set2(mn, mx, step, v, v2) end   -- vf24 0x573690
function PB:set2(mn, mx, step, v, v2) for _ in next, NOJIT do end                      -- vf28 0x5736D0
    self.max = f32(mx); self.min = f32(mn)
    local fv, f2 = f32(v), f32(v2)
    local x = fv > self.min and fv or self.min
    if not (x < self.max) then x = self.max end
    self.v = x; self.v0 = x; self.step = f32(step)
    local y = self.min > f2 and self.min or f2
    self.v2 = y < self.max and y or self.max
end
function PB:setValue(v) for _ in next, NOJIT do end self.prev = self.v; local f = f32(v); local x = f > self.min and f or self.min; self.v = x < self.max and x or self.max end   -- 0x5734B0
function PB:clampV2(v) for _ in next, NOJIT do end local f = f32(v); local x = f > self.min and f or self.min; self.v2 = x < self.max and x or self.max end
-- vf20 0x5A1450
function PB:draw() for _ in next, NOJIT do end
    local range = f32(self.max - self.min)
    if range == 0 then self.max = 1.0; self.min = 0; range = 1.0 end
    local inv = f32(1.0 / range)
    local w = f32(f32(f32(self.v - self.min) * inv) * self.baseW)
    local mb = minCorner(self.base)
    if self.fill then
        local ef = extent(self.fill)
        setSize(self.fill, w, ef[2])
        local mf = minCorner(self.fill)
        setByMin(self.fill, mb[1], mf[2])
        fillUV(self.fill, w)
    end
    local t2 = f32(f32(self.v2 - self.min) * inv)
    if self.handle then local mh = minCorner(self.handle); setByMin(self.handle, f32(f32(f32(t2 * self.baseW) + self.off) + mb[1]), mh[2]) end
    if self.fillEnd then local me = minCorner(self.fillEnd); setByMin(self.fillEnd, f32(mb[1] + w), me[2]) end
    if self.value then setText(self.value, S.istr(trunc(self.v))) end
    if self.preview then
        local w2 = f32(f32(t2 * self.baseW) + self.off)
        local ep = extent(self.preview)
        setSize(self.preview, w2, ep[2])
        fillUV(self.preview, w2)
        local mp = minCorner(self.preview)
        setByMin(self.preview, mb[1], mp[2])
    end
end
end
