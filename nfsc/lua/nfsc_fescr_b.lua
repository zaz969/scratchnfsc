--@name NFSC FE screens (b: customize manager, menu screen, options)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part b (JS lines 481-1060): FECustomizeStateManager 0x8630D0, the
-- MenuScreen base 0x5B0E50, buttonIndex 0x579AB0, the icon options 0x5869C0, spacers, part options 0x5871B0 and
-- StandardSelectablePart. The JS's comments cite every rule; the notes here are short.
-- Lists are 1-based Lua lists; S.idx(list, x) is the JS's indexOf (0-based, -1 when missing), so the JS's list[k] is
-- list[k + 1].

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, tobit = bit.band, bit.bor, bit.bnot, bit.tobit
local notPorted, fhash, bhash, findObj = S.notPorted, S.fhash, S.bhash, S.findObj
local setText, setTexHash, setColourARGB, colourARGB, playScript, show, hide = S.setText, S.setTexHash, S.setColourARGB, S.colourARGB, S.playScript, S.show, S.hide
local labelObj, textObj, fmtGrouped, extent = S.labelObj, S.textObj, S.fmtGrouped, S.extent

function S.idx(list, x) for _ in next, NOJIT do end if x == nil then return -1 end for i = 1, #list do for _ in next, NOJIT do end if list[i] == x then return i - 1 end end return -1 end
function S.has(list, v) for _ in next, NOJIT do end for i = 1, #list do for _ in next, NOJIT do end if list[i] == v then return true end end return false end
local has = S.has
-- the JS's truthiness for game values (0 / nil / false are false)
local function truthy(v) for _ in next, NOJIT do end return v ~= nil and v ~= false and v ~= 0 end
S.truthy = truthy

-- ================================================================== FECustomizeStateManager 0x8630D0 (vtable 0x9FAD58)
local CM = S.class(S.Manager)
S.CustomizeManager = CM
function CM.new(host, parent, entry) for _ in next, NOJIT do end
    local self = S.Manager.init(setmetatable({}, CM), host, parent, entry)
    self.f31 = false; self.f32 = false; self.f34 = 0; self.f33 = 0
    host.customize = self                                  -- [0xBBAB00]
    if entry ~= 0 then notPorted("FECustomizeStateManager entry mode " .. entry) end
    host.session:begin(host.vars:get(7000))
    self.f32 = host.carView or false
    return self
end
function CM:vf1C() for _ in next, NOJIT do end self:showScreen("FeCustomizeMain.fng", 9) end      -- 0x846280
function CM:vf20(screen) for _ in next, NOJIT do end if has({ 9, 0xB, 0x10, 0x15, 0x23 }, self.state) then return end; S.Manager.vf20(self, screen) end   -- 0x846810
local QUIET74 = { 0xA, 0xC, 0xE, 0xF, 0x11, 0x12, 0x13, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B, 0x1C, 0x1D, 0x1E, 0x1F, 0x20, 0x21, 0x22 }
-- 0x868390 (options of the shown screen)
function CM:vf74(id, fl) for _ in next, NOJIT do end
    local st, H = self.state, self.host
    if st == 9 then
        if id == 8 and H.ctx.cars then H.carSelect = true; self:pushScreen("FeCustomizeParts.fng", 0x30, 1); return end   -- PORT_EXCEPTIONS 24
        if id == 9 and H.ctx.radio then H.radioSelect = true; self:pushScreen("FeCustomizeParts.fng", 0x31, 1); return end  -- PORT_EXCEPTIONS 25
        if H.ec then H.ec.mode = id; if id >= 5 then id = 0 end end                   -- ExtendedCustomization 0x8683C9
        if id == 0 then self:pushScreen("FeCustomizeParts.fng", 0xB, 1)
        elseif id == 1 then self:pushChild(S.AutosculptManager.new(H, self), 0xC, 1)
        elseif id == 2 then self:pushScreen("FeCustomizePerformance.fng", 0xD, 1)
        elseif id == 3 then self:pushScreen("FeCustomizeVisuals.fng", 0x10, 1)
        elseif id == 4 then H:exitMenu() end                                         -- PORT_EXCEPTIONS 17
        return
    elseif st == 0x10 then
        local Ss = H.session
        if id == 0 then self:pushScreen("FeColourChooser.fng", 0x20, 1)
        elseif id == 1 then
            if not (H.ec and H.ec.general.AllowStockRimsPaint) and Ss:wheelPaintBlocked() then self:setState(0x22)
            else self:pushScreen("FeColourChooser.fng", 0x21, 1) end
        elseif id == 2 then                                -- 0x868536: vinyls
            self.f33 = H:clock()
            H:setVar(0x4319, 1)
            if Ss:vinylCount() ~= 0 then self:pushScreen("FeLayerManagement.fng", 0x14, 1); return end
            self:newLayer()
        elseif id == 3 then self:pushScreen("FeVisualWindowTint.fng", 0x23, 1)
        elseif id == 4 then self:pushScreen("FeVisualRideHeight.fng", 0x24, 1) end
        return
    elseif st == 0xB then
        local P, Ss = H.parts, H.session
        local sel = Ss:firstSel()
        if sel and truthy(sel:vf30()) and not truthy(P.sub.cur.flag20) then Ss:addToCart(); P:remember() end
        return
    elseif st == 0xD then
        local P, Ss = H.perf, H.session
        local part = P.sub.cur.part
        if not truthy(part:vf30()) then return end
        if truthy(part:vf34()) then Ss:addToCart(); P:vf20(); return end
        Ss:pinAndFlush()
        self.f31 = part:vf08()
        self:pushScreen("FePerformanceSlider.fng", 0xE, 1)
        return
    elseif st == 0x14 then
        local Ss = H.session
        if Ss:vinylCount() == 0 then return end
        local t = S.VinylPart.new(H, id, Ss.working:vinylPart(id)); t.f20 = 1
        t:vf10(1)
        Ss:pinAndFlush()
        if not truthy(t:deletable()) then self:setState(0x1C)
        elseif truthy(t:hasColours()) then self:pushScreen("FeColourChooser.fng", 0x16, 1)
        elseif truthy(t:hasTransform()) then self:pushScreen("FeVinylTransform.fng", 0x1A, 1) end
        return
    elseif st == 0x15 then
        local Ss, V = H.session, H.vinylSel
        if truthy(V.sub.cur.flag20) then return end
        if not truthy(Ss.sel[4]:vf30()) then return end
        Ss:pinAndFlush()
        local vp = Ss.sel[4]
        if truthy(vp:hasColours()) then self:pushScreen("FeColourChooser.fng", 0x17, 1)
        elseif truthy(vp:hasTransform()) then self:pushScreen("FeVinylTransform.fng", 0x1B, 1)
        else Ss:addToCart(); self:pushScreen("FeLayerManagement.fng", 0x14, 1) end
        return
    elseif st == 0x23 then
        local T = H.tint
        if T and not truthy(T.sc.cur:vf30()) then H.session:addToCart(); self:pushScreen("FeCustomizeVisuals.fng", 0x10, 1) end
        return
    elseif has(QUIET74, st) then return end
    notPorted(string.format("FECustomizeStateManager vf74 in state 0x%x", st))
end
-- 0x868830 (accept)
function CM:vf78() for _ in next, NOJIT do end
    local Ss, st = self.host.session, self.state
    if st == 0xE then Ss:addToCart(); self:pushScreen("FeCustomizePerformance.fng", 0xD, 1); return end
    if st == 0x16 or st == 0x17 then
        if truthy(Ss.sel[4]:hasTransform()) then self:pushScreen("FeVinylTransform.fng", st == 0x16 and 0x18 or 0x19, 1); return end
        Ss:addToCart(); self:pushScreen("FeLayerManagement.fng", 0x14, 1); return
    end
    if st >= 0x18 and st <= 0x1B then Ss:addToCart(); self:pushScreen("FeLayerManagement.fng", 0x14, 1); return end
    if st == 0x20 and Ss:vinylCount() ~= 0 and Ss.page.vinylCompositorReset then Ss.page.vinylCompositorReset() end
    if st == 0x20 or st == 0x21 then Ss:addToCart(); Ss:clearSelection(); self:pushScreen("FeCustomizeVisuals.fng", 0x10, 1); return end
    if st == 0x24 then Ss:addToCart(); self:pushScreen("FeCustomizeVisuals.fng", 0x10, 1); return end
end
-- 0x8680C0 (back)
function CM:vf7C() for _ in next, NOJIT do end
    local st, H = self.state, self.host
    if st == 9 then
        local Ss = H.session
        if Ss:cartItems() ~= 0 then if Ss:cartCount() ~= 0 then self:setState(10); return end; Ss:refresh() end
        self:popToParent()
    elseif st == 0xA then self:returnBack(9)
    elseif st == 0xB or st == 0xD or st == 0x10 then self:backScreen("FeCustomizeMain.fng", 9, 1)
    elseif st == 0x30 then H.carSelect = false; self:backScreen("FeCustomizeMain.fng", 9, 1)
    elseif st == 0x31 then H.radioSelect = false; self:backScreen("FeCustomizeMain.fng", 9, 1)
    elseif st == 0xE then self:backScreen("FeCustomizePerformance.fng", 0xD, 1)
    elseif st == 0xF then self:returnBack(0xE)
    elseif has({ 0x14, 0x20, 0x21, 0x23, 0x24 }, st) then self:backScreen("FeCustomizeVisuals.fng", 0x10, 1)
    elseif st == 0x15 then
        local Ss = H.session
        H:setVar(0x4367, trunc(H:clockSeconds(self.f33)))
        Ss.sel[4]:removeLayer()
        if Ss:vinylCount() == 0 then self:backScreen("FeCustomizeVisuals.fng", 0x10, 1) else self:backScreen("FeLayerManagement.fng", 0x14, 1) end
    elseif st == 0x16 then H.session.sel[4]:clearColours(); self:backScreen("FeLayerManagement.fng", 0x14, 1)
    elseif st == 0x17 then H.session.sel[4]:clearColours(); self:backScreen("FeVinylSelection.fng", 0x15, 1)
    elseif st == 0x18 or st == 0x19 or st == 0x1B then
        local vp = H.session.sel[4]
        if vp then vp:resetTransform(); vp:setMirror(vp:mirrorAttr()) end
        if st == 0x18 then self:backScreen("FeColourChooser.fng", 0x16, 1)
        elseif st == 0x19 then self:backScreen("FeColourChooser.fng", 0x17, 1)
        else self:backScreen("FeVinylSelection.fng", 0x15, 1) end
    elseif st == 0x1A then H.session:refresh(); self:backScreen("FeLayerManagement.fng", 0x14, 1)
    elseif st == 0x1C or st == 0x1D then self:returnBack(0x14)
    elseif st == 0x1E or st == 0x1F then self:returnBack(self.prev)
    elseif st == 0x22 then self:returnBack(0x10) end
end
-- vf28 0x8463F0 (object accept: the dialogs' buttons)
function CM:vf28(h) for _ in next, NOJIT do end
    local H, st = self.host, self.state
    local function b1() for _ in next, NOJIT do end return H.dialogScreen and H.dialogScreen.table[2] or nil end   -- the JS's table[1]
    if st == 0xA then if h == b1() then self:popToParent() else self:returnBack(9) end
    elseif st == 0xF then self:returnTo(0xE)
    elseif st == 0x1C then self:returnTo(0x14)
    elseif st == 0x1D then
        if h ~= b1() then self:returnBack(0x14); return end
        if H.layers then local W = H.session.working; W:clear0(W.cartype, 0x5D); W:clear0(W.cartype, 0x5E); H.layers:deleteCurrent() end
        self:returnTo(0x14)
    elseif st == 0x1E or st == 0x1F then self:returnTo(self.prev)
    elseif st == 0x22 then self:returnTo(0x10) end
end
-- vf34 0x863260 (a child manager returned with n)
function CM:vf34(n) for _ in next, NOJIT do end
    local s = self.state
    if s == 0xC then if n ~= 2 then self:showScreen("FeCustomizeMain.fng", 9); return end; self:popToParent(); return end
    if s >= 0x11 and s <= 0x13 then
        if n == 0 then self:popToParent(); return end
        if n < 1 or n > 2 then return end
        if s == 0x11 then self:showScreen("FeCustomizeMain.fng", 9)
        elseif s == 0x12 then self:showScreen("FeCustomizeVisuals.fng", 0x10)
        else self:showScreen("FeCustomizeParts.fng", 0xB) end
        return
    end
    if s == 0x2E then
        if self.screenName == "FeCustomizeParts.fng" then self.host.session:refresh() end
        self:showScreen(self.screenName, self.prev)
    end
end
function CM:vfE8() for _ in next, NOJIT do end if self.state == 9 or self.state == 0xB or self.state == 0x10 then self.host:exitMenu() end end   -- 0x846350
-- 0x863370 (a screen registered)
function CM:vfFC() for _ in next, NOJIT do end
    local st, H = self.state, self.host
    if st == 9 or st == 0x10 then H.session:refresh()
    elseif st == 0xB then local P = H.parts; P.autosculpt = 0; P.allowed = 1; P:title(0xA30ABF08)
    elseif st == 0xE then H.perfSlider:setup(self.f31)
    elseif st == 0x14 then H.session:refresh(); H.layers:vf18(-1)
    elseif st == 0x15 then H.vinylSel:setup(H.session.sel[4])
    elseif st == 0x16 or st == 0x17 then H.vinylColour:setup(H.session.sel[4])
    elseif st >= 0x18 and st <= 0x1B then H.transform:setup(H.session.sel[4]) end
end
function CM:vf100() for _ in next, NOJIT do end self.f34 = 0 end                       -- 0x846290
-- 0x846520 (tick): the vinyl list states toggle 0x293B0977 / 0xF27CC04B with the FE car view's readiness
function CM:vf104() for _ in next, NOJIT do end
    if self.state < 0x14 or self.state > 0x15 then return end
    local H = self.host
    local ready = H.session.viewReady
    local function toTop(m) for _ in next, NOJIT do end local t = H.E:topWithMask(); H:sendNamed(m, t and t.name or nil, FE.T_PKG, 0xFF) end
    if not truthy(ready) then if self.f34 == 0 then self.f34 = 1; toTop(0x293B0977) end; return end
    if self.f34 ~= 0 then self.f34 = 0; toTop(0xF27CC04B) end
end
-- a new layer: a temporary "NULL" part (index -1) previewed (0x577740(1)), 0x85F220, FeVinylSelection (0x15)
function CM:newLayer() for _ in next, NOJIT do end
    local Ss = self.host.session
    local t = S.VinylPart.new(self.host, -1, nil)
    t:vf10(1)
    Ss:pinAndFlush()
    self:pushScreen("FeVinylSelection.fng", 0x15, 1)
end
-- 0x8465B0
function CM:vf50(n) for _ in next, NOJIT do end
    if n == 5 then return true end
    local st = self.state
    if st == 0x16 or st == 0x17 then return n == 0xE end
    if st == 0x20 then return n == 0xF end
    if st == 0x21 then return n == 0x10 end
    if st == 0x23 then return n == 0x11 end
    return false
end
local PERF_SND = { [0] = 0x141, 0x13D, 0x13D, 0x140, 0x13D, 0x13E, 0x13F }
-- vf68 0x846860 (FE sound override)
function CM:vf68(msg, idx) for _ in next, NOJIT do end
    msg = u32(msg)
    local H = self.host
    local Ss = H.session
    if msg == 0x610FB236 then return -1 end
    if msg == 0x8F74A8C4 then
        if self.state ~= 0xB then return idx end
        local P = H.parts
        if not truthy(P.built) then return -1 end
        if truthy(P.sub.cur.part:vf34()) then return -1 end
        local c = P.sc.cur.nameHash
        local h = H.ec and H.ec:catHash(c) or u32(c)
        if h == 0xB46F75DB then return -1 end
        if h == 0x0B47AB2E and truthy(P.autosculpt) then return -1 end
        return idx
    end
    if msg ~= 0x0C407210 and msg ~= 0x7B6B89D7 then return idx end
    local st = self.state
    if st == 0xB then
        local P = H.parts
        if not truthy(P.built) then return -1 end
        local sel = Ss:firstSel()
        if not sel then return -1 end
        if not truthy(sel:vf30()) or truthy(P.sub.cur.flag20) then return 7 end
        return 0x13D
    elseif st == 0xD then
        local o = H.perf.sub.cur
        if not truthy(o.part:vf30()) then return 7 end
        return PERF_SND[o.id] or 0x13D
    elseif st == 0x10 then return 4
    elseif st == 0x14 then return Ss:vinylCount() ~= 0 and 0x13D or 7
    elseif st == 0x15 then return (not truthy(H.vinylSel.sub.cur:vf30())) and 0x137 or 7
    elseif st == 0x16 or st == 0x17 or st == 0x20 or st == 0x21 then return 0x137 end
    return idx
end
-- vf10C 0x846630 (a state entered with 0x579C10): the help / notice dialogs
function CM:vf10C() for _ in next, NOJIT do end
    local H = self.host
    local function one(t) for _ in next, NOJIT do end H:dialog(H:str(t), H:str(0x417B2601), nil, nil) end
    local function two(t) for _ in next, NOJIT do end H:dialog(H:str(t), H:str(0x417B25E4), H:str(0x70E01038), nil) end
    local st = self.state
    if st == 0xA then two(0xCD52E358)
    elseif st == 0xF then
        local T = { [0] = 0xC042333A, 0x9F25614B, 0x49BC768A, 0xA1DD555D, 0xA5DFBC09, false, 0x0BE9C967 }
        local k = self.f31 and self.f31.type or -1
        if k == 5 then one(H.session:var7020() ~= 0 and 0x339AF35E or 0xC048C75F); return end
        one((k >= 0 and k <= 6) and (T[k] or 0) or 0)
    elseif st == 0x1C then one(0x3905B6E6)
    elseif st == 0x1D then two(0x1E69B3F6)
    elseif st == 0x1E then one(0x61104EE3)
    elseif st == 0x1F then one(0x21F8BC91)
    elseif st == 0x22 then one(0x19E24300) end
end
-- 0x85A220 (session): per part type, the highest unlocked level installed at once into the saved record (PORT_EXCEPTIONS 17)
function CM:maxAll() for _ in next, NOJIT do end
    local P, Ss = self.host.perf, self.host.session
    for t = 0, 6 do for _ in next, NOJIT do end
        local best
        for _, p in ipairs(P:partList(t)) do for _ in next, NOJIT do end if truthy(p:vf30()) and (best == nil or p.level > best.level) then best = p end end
        if best and best.level > 0 then best:vf0C(Ss.saved, 0) end
    end
end
-- buttons: 1 vf88 0x863460, 4 vf94 0x8634F0, 5 vf98 0x8462B0
function CM:btnPress(n) for _ in next, NOJIT do end
    local st = self.state
    if n == 1 then notPorted("FECustomizeStateManager vf88 0x863460 (showcase child 0x59BBA0, state 0x2E)")
    elseif n == 4 then
        if st == 0xD then self:maxAll(); self:pushScreen("FeCustomizeMain.fng", 9, 1)
        elseif st == 0xE then self:setState(0xF)
        elseif st == 0x14 then if self.host.session:vinylCount() < 0x14 then self:newLayer() else self:setState(0x1F) end end
    elseif n == 5 and st == 0x14 then
        local H = self.host
        local L = H.layers
        if not L or not L.sc.cur then return end
        local i = L.sc.cur.id
        if i < 0 then return end
        local t = S.VinylPart.new(H, i, H.session.working:vinylPart(i))
        if truthy(t:deletable()) then L:deleteCurrent() else self:setState(0x1D) end
    end
end

-- ================================================================== screens
-- 0x579AB0: button message -> index
local BTN = { [0xC519BFC6] = 7, [0xC12E9E27] = 12, [0x5073EF13] = 10, [0x91DCD57] = 10, [0x406415E3] = 12, [0x0C407210] = 14, [0x7A39195D] = 11,
    [0x936A6A7F] = 14, [0xB5AF2461] = 13, [0xE4916407] = 4, [0xD871B0A4] = 1, [0xD4671F83] = 0, [0xD9FEEC59] = 11, [0xDC7C41C5] = 2,
    [0xE086D2E6] = 3, [0xF0B1176A] = 7, [0xE89BF528] = 5, [0xEBFCDA65] = 13, [0xECA68649] = 6, [0xF4BBA88B] = 8, [0xF8C639AC] = 9 }
local function buttonIndex(m) for _ in next, NOJIT do end
    m = u32(m)
    if m >= 0xC519BFBF and m <= 0xC519BFC8 then return m - 0xC519BFBF end
    return BTN[m] or 0xF
end
S.buttonIndex = buttonIndex
local PRESS = { 0x5073EF13, 0xD9FEEC59, 0x91DCD57, 0x7A39195D }
local RELEASE = { 0xD4671F83, 0xDC7C41C5, 0xE086D2E6, 0xE4916407, 0xE89BF528, 0xECA68649, 0xF0B1176A, 0xF4BBA88B, 0xF8C639AC, 0xD871B0A4 }
local GLYPHS = { { "L1_SCALER", 0 }, { "L1_CENTER", 0 }, { "R1_SCALER", 2 }, { "R1_CENTER", 2 }, { "LEFT_TOGGLE", 0 }, { "RIGHT_TOGGLE", 2 },
    { "RIGHT_ANALOG", 0x11 }, { "LEFT_ANALOG", 1 }, { "RIGHT_ANALOGPRESS", 0x18 }, { "RIGHT_ANALOGPRESS_SCALER", 0x18 }, { "PC_SPC", 0x17 },
    { "PC_ESC", 0x16 }, { "PC_BUTTONM", 0x19 } }

-- MenuScreen base 0x5B0E50(args {name, pkg, param}) (vtable 0x9D481C)
local MS = S.class()
S.MenuScreen = MS
function MS.init(self, host, a) for _ in next, NOJIT do end
    self.host = host
    self.f8 = 0
    self.isMovie = string.lower(a.name) == "feanymovie.fng"   -- 0x471280: case-insensitive
    self.name = a.name; self.fpkg = a.pkg; self.param = a.param
    self.f1C = 0; self.f4 = 1
    local P = self.fpkg
    local o = findObj(P, 0x1BB3C514)
    if o and o.type == 1 then setTexHash(o, 0x1BB3C514) end
    if truthy(host:onlineState()) then self.randomizer = nil else self.randomizer = S.Randomizer.new(host, self.fpkg) end
    self.soundDone = self.isMovie
    for _, g in ipairs(GLYPHS) do for _ in next, NOJIT do end
        local x = findObj(P, bhash(g[1]))
        if x and x.type == 1 then setTexHash(x, host:glyph(g[2])) end
    end
    return self
end
function MS:vf14() for _ in next, NOJIT do end return 1 end                            -- 0x56D7A0
function MS:vfC(n) for _ in next, NOJIT do end end                                     -- 0x5B13B0
function MS:vf10(id) for _ in next, NOJIT do end end                                   -- 0x5B13C0
function MS:title(h) for _ in next, NOJIT do end labelObj(self.fpkg, 0x03C458C1, h); labelObj(self.fpkg, 0xB5C74226, h) end   -- 0x5A3710
-- 0x5A1B10: pad index, then the manager forwards
local BASE_FWD = {
    [0xB5971BF1] = function(A, oh) for _ in next, NOJIT do end A:vfE4(oh) end, [0x912342F6] = function(A) for _ in next, NOJIT do end A:vfEC() end, [0x9120409E] = function(A, oh) for _ in next, NOJIT do end A:vfDC(oh) end,
    [0x911C0A4B] = function(A) for _ in next, NOJIT do end A:vf80() end, [0x911AB364] = function(A) for _ in next, NOJIT do end A:vf7C() end, [0x9803F6E2] = function(A) for _ in next, NOJIT do end A:vf54() end,
    [0x5B481ED5] = function(A) for _ in next, NOJIT do end A:vf3C() end, [0x72619778] = function(A) for _ in next, NOJIT do end A:vfE0() end, [0x406415E3] = function(A) for _ in next, NOJIT do end A:vf78() end,
    [0x1301F220] = function(A) for _ in next, NOJIT do end A:vf5C() end, [0xB5AF2461] = function(A) for _ in next, NOJIT do end A:vfE8() end, [0xC3960EB9] = function(A) for _ in next, NOJIT do end A:vf60() end,
    [0xDB3DAEF3] = function(A) for _ in next, NOJIT do end A:vf58() end,
}
function MS:base(msg, obj, ctl) for _ in next, NOJIT do end
    local H = self.host
    local R = H.root
    ctl = ctl or 0
    if ctl ~= 0 and u32(ctl) < 0xFF then
        local ix = band(ctl, 1) ~= 0 and 0 or band(ctl, 2) ~= 0 and 1 or band(ctl, 4) ~= 0 and 2 or band(ctl, 8) ~= 0 and 3 or 4
        H.padIndex = ix
    end
    local oh = obj and u32(obj.hash) or 0
    msg = u32(msg)
    local f = BASE_FWD[msg]
    if f then f(R:active(), oh); return end
    if msg == 0x84378BEF then H:sendNamed(0x84378BEF, "FeGarageMain.fng", FE.T_CLIENT, 0xFF); return end   -- 0x5984B0
    if msg == 0x93E8A57C or msg == 0x2E76EDFB then self:randomizerDone(); return end
    if msg == 0xABC08912 then if obj then R:active():vf2C(oh) end; return end
    if msg == 0x0C407210 then if obj then R:active():vf28(oh) end; return end
    if msg == 0xC98356BA then R:active():vf104(); return end
    if msg == 0xE1FDE1D1 then R:active():vf48(); H:popScreens(1); return end
    local press = has(PRESS, msg) or (msg >= 0xC519BFBF and msg <= 0xC519BFC8)
    if press then R:active():btnPress(buttonIndex(msg))
    elseif has(RELEASE, msg) then R:active():btnRelease(buttonIndex(msg)) end
end
-- 0x59A1A0: an unfinished randomizer with strings sends SOUND_STRING_RANDOMIZE_DONE to the package
function MS:randomizerDone() for _ in next, NOJIT do end
    local r = self.randomizer
    if r and r.count > 0 and r.done == 0 and r.step < r.steps then self.host.E:send(fhash("SOUND_STRING_RANDOMIZE_DONE"), nil, self.fpkg, FE.T_CLIENT2, 0) end
end
-- 0x5A19D0 (client vf18 on this screen's package): 0x59A100 (pause-menu hook), globals, then vf4
function MS:message(msg, obj, ctl) for _ in next, NOJIT do end
    if truthy(self.host:pauseHook()) then notPorted("0x59A100 pause-menu hook") end
    msg = u32(msg)
    if msg == 0xBE34E004 then self.host.g_a99560 = 1
    elseif msg == 0x62799A4C then notPorted("0x5760B0")
    elseif msg == 0x9803F6E2 and self.host:onlineState() == 0 then return
    elseif msg == 0xC98356BA and self.randomizer and truthy(self:vf14()) then
        local r = self.randomizer
        r:tick()
        if not truthy(self.soundDone) and r.count > 0 then self.soundDone = 1; self.host.E:send(fhash("SOUND_TEXT_DRAW"), nil, self.fpkg, FE.T_CLIENT2, 0) end
        if r:finished() then
            if r.count > 0 then self.host.E:send(fhash("SOUND_STRING_RANDOMIZE_DONE"), nil, self.fpkg, FE.T_CLIENT2, 0) end
            self.randomizer = nil
        end
    end
    self:vf4(msg, obj, ctl)
end
function MS:vf4(msg, obj, ctl) for _ in next, NOJIT do end self:base(msg, obj, ctl) end
function MS:destroy() for _ in next, NOJIT do end self.host:unregister(self) end      -- 0x5B13D0 -> 0x5798E0

-- ------------------------------------------------------------------ icon options (0x5869C0)
local IO = S.class()
S.IconOption = IO
function IO.init(self, nameHash, id, enabled, b2) for _ in next, NOJIT do end
    self.obj = nil; self.x = 0; self.y = 0; self.colour = 0; self.w = 0; self.h = 0
    self.nameHash = u32(nameHash or 0); self.id = id; self.kind = 2; self.enabled = truthy(enabled) and 1 or 0
    self.text = nil; self.image = nil; self.flags50 = 0; self.b2 = truthy(b2) and 1 or 0; self.fade = 0; self.dirty = 0
    self.label = ""; self.b34 = 0; self.flag20 = 0; self.f44 = 0
    return self
end
function IO.new(...) for _ in next, NOJIT do end return IO.init(setmetatable({}, IO), ...) end
function IO:caption() for _ in next, NOJIT do end if self.nameHash ~= 0 then return self.host:str(self.nameHash) end return self.label end
-- vf4 0x5A1ED0(pkg, prefix, &n, &flags)
function IO:bind(host, pkg, prefix, n, flags) for _ in next, NOJIT do end
    self.obj = findObj(pkg, fhash(prefix .. n))
    if not self.obj then return 0 end
    setText(self.obj, self.nameHash ~= 0 and host:str(self.nameHash) or self.label)
    self.flags50 = flags
    local t = findObj(pkg, fhash(prefix .. n .. "_text"))
    if not t or t.type ~= 2 then t = findObj(pkg, fhash(prefix .. "text_" .. n)); if t and t.type ~= 2 then t = nil end end
    self.text = t
    local im = findObj(pkg, fhash(prefix .. n .. "_image"))
    if not im or im.type ~= 1 then im = findObj(pkg, fhash(prefix .. "image_" .. n)); if im and im.type ~= 1 then im = nil end end
    self.image = im
    self:vf18()
    self.colour = colourARGB(self.obj)
    self:vf2C()
    self:vf20(self.enabled)
    return 1
end
function IO:vf8(pkg, msg, obj) for _ in next, NOJIT do end if self.enabled ~= 0 and u32(msg) == 0x0C407210 then self.host.root:optionSelected(self.id, 0xE) end end   -- 0x5921A0
function IO:vfC() for _ in next, NOJIT do end self:vf20(self.enabled) end              -- 0x576200
function IO:vf10() for _ in next, NOJIT do end setText(self.obj, self:caption()); self:vf2C() end   -- 0x5921D0
function IO:vf14() for _ in next, NOJIT do end if self.b2 ~= 0 and self.image then playScript(self.image, 0x5079C8F8) end end   -- 0x5761C0
function IO:vf18() for _ in next, NOJIT do end local e = extent(self.obj); self.w = e[1]; self.h = e[2] end   -- 0x59A220
function IO:vf1C() for _ in next, NOJIT do end return self:caption() end               -- 0x586B50
function IO:vf20(en) for _ in next, NOJIT do end self.enabled = truthy(en) and 1 or 0; if self.obj then playScript(self.obj, truthy(en) and 0x1744B3 or 0x163C76) end end   -- 0x576180
function IO:vf24() for _ in next, NOJIT do end return self.enabled end                 -- 0x583E10
function IO:vf28() for _ in next, NOJIT do end show(self.obj) end
function IO:vf2C() for _ in next, NOJIT do end hide(self.obj) end

-- spacer (bookend) options, vtable 0x9D1668, kind 4
local SP = S.class()
S.Spacer = SP
function SP.new(tex, kind, en, n) for _ in next, NOJIT do end
    return setmetatable({ tex = u32(tex or 0), kind = 4, skind = kind, ["end"] = en, n = n, obj = nil, x = 0, y = 0, w = 0, h = 0,
        enabled = 1, id = -1, nameHash = 0, fade = 0, dirty = 0 }, SP)
end
-- vf4 0x5A2100
function SP:bind(host, pkg, prefix, n) for _ in next, NOJIT do end
    local e = self["end"]
    local fmt = e == 1 and prefix .. "bookend_top_" .. self.n or e == 2 and prefix .. "bookend_bottom_" .. self.n or prefix .. "bookend_" .. n
    self.obj = findObj(pkg, fhash(fmt))
    if not self.obj and e ~= 0 then self.obj = findObj(pkg, fhash(prefix .. "bookend_" .. n)) end
    if not self.obj then return 0 end
    if self.tex ~= 0 then setTexHash(self.obj, self.tex) end
    local x = extent(self.obj); self.w = x[1]; self.h = x[2]
    self.colour = colourARGB(self.obj)
    self:vf2C()
    return 1
end
function SP:vf8() for _ in next, NOJIT do end end
function SP:vfC() for _ in next, NOJIT do end end
function SP:vf10() for _ in next, NOJIT do end self:vf2C() end
function SP:vf14() for _ in next, NOJIT do end end
function SP:vf18() for _ in next, NOJIT do end if self.obj then local x = extent(self.obj); self.w = x[1]; self.h = x[2] end end
function SP:vf1C() for _ in next, NOJIT do end return self.host:str(self.nameHash) end
function SP:vf20(en) for _ in next, NOJIT do end self.enabled = truthy(en) and 1 or 0 end
function SP:vf24() for _ in next, NOJIT do end return self.enabled end
function SP:vf28() for _ in next, NOJIT do end show(self.obj) end
function SP:vf2C() for _ in next, NOJIT do end hide(self.obj) end

-- part option (ctor 0x5871B0, vtable 0x9D1698)
local PO = S.class(IO)
S.PartOption = PO
function PO.new(nameHash, id, part, enabled, b2, b) for _ in next, NOJIT do end
    local self = IO.init(setmetatable({}, PO), nameHash, id, enabled, b2)
    self.part = part; self.bAC = truthy(b) and 1 or 0; self.f44 = 5
    self.icon = nil; self.check = nil; self.iconColour = 0; self.checkColour = 0
    return self
end
-- vf4 0x5B2380
function PO:bind(host, pkg, prefix, n, flags) for _ in next, NOJIT do end
    local function im(s) for _ in next, NOJIT do end local o = findObj(pkg, fhash(s)); if o and o.type == 1 then return o end return nil end
    self.icon = im("Locked_Fabricator_New_Icon_" .. n)
    self.check = im("Check_Mark_" .. n)
    return IO.bind(self, host, pkg, prefix, n, flags)
end
-- vf8 0x592350(pkg, msg)
function PO:vf8(pkg, msg) for _ in next, NOJIT do end
    msg = u32(msg)
    if self.enabled ~= 0 and msg == 0x0C407210 then self.host.root:optionSelected(self.id, 0xE); self:vf10(); self:vf28(); self:vf34(pkg); return end
    if msg == 0x0C407210 or msg == 0x406415E3 then self:vf10(); self:vf28(); self:vf34(pkg); return end
    if msg == 0x72619778 or msg == 0x5B481ED5 or msg == 0x911C0A4B or msg == 0x9120409E or msg == 0xB5971BF1 then
        if self.bAC ~= 0 then self.part:vf10(1) end
        self.part:vf3C()
        self:vf34(pkg); self:vf38(pkg)
    end
end
local function showIf(o) for _ in next, NOJIT do end if o and band(o.flags, 1) ~= 0 then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) end end
local function hideIf(o) for _ in next, NOJIT do end if o and band(o.flags, 1) == 0 then o.flags = u32(bor(o.flags, 0x2400001)) end end
S.showIf, S.hideIf = showIf, hideIf
-- vf10 0x592410: text, hidden, then the lock / new / fabricator icon and the check mark
function PO:vf10() for _ in next, NOJIT do end
    local H, P = self.host, self.part
    local Ss = H.session
    setText(self.obj, self:caption())
    self:vf2C()
    local ic = self.icon
    if ic then
        if not truthy(P:vf30()) then setTexHash(ic, fhash("Locked_Icon_Small")); self.iconColour = 0xFFFFFFFF; setColourARGB(ic, 0xFFFFFFFF); showIf(ic)
        elseif truthy(P:vf38()) then setTexHash(ic, fhash("Generic_New_Item")); self.iconColour = 0xFF73D7CD; setColourARGB(ic, 0xFF73D7CD); showIf(ic)
        elseif not truthy(P:vf34()) and not truthy(P:vf40()) then setTexHash(ic, fhash("Fabricator_Icon")); self.iconColour = 0xFFFFFFFF; setColourARGB(ic, 0xFFFFFFFF); showIf(ic)
        else hideIf(ic) end
    end
    local ck = self.check
    if not ck then return end
    if truthy(Ss:installedSaved(P)) then setTexHash(ck, fhash("Check_Mark")); self.checkColour = 0xFF73D7CD; setColourARGB(ck, 0xFF73D7CD); showIf(ck)
    elseif truthy(Ss:inCart(P)) then setTexHash(ck, fhash("ShoppingCart_Icon")); self.checkColour = 0xFFFFFFFF; setColourARGB(ck, 0xFFFFFFFF); showIf(ck)
    elseif truthy(Ss:ownsSaved(P)) then setTexHash(ck, fhash("Check_Mark")); self.checkColour = 0xFFFFFFFF; setColourARGB(ck, 0xFFFFFFFF); showIf(ck)
    else hideIf(ck) end
end
function PO:vf30() for _ in next, NOJIT do end return not truthy(self.part:vf30()) end -- 0x5767E0 (locked)
-- vf34 0x5A3740(pkg): 0x3A0F4BE4 = "in cart" / "owned" / the price (no cash text: PORT_EXCEPTIONS 18)
function PO:vf34(pkg) for _ in next, NOJIT do end
    local H, P = self.host, self.part
    local Ss = H.session
    local s
    if truthy(Ss:inCart(P)) then s = H:str(0x8AF7E664)
    elseif truthy(Ss:ownsSaved(P)) then s = H:str(0x7DDC0C32)
    else s = fmtGrouped(P:vf2C()) end
    textObj(pkg, 0x3A0F4BE4, s)
end
function PO:vf38(pkg) for _ in next, NOJIT do end labelObj(pkg, 0x666D40DF, self.part:vf20()) end   -- 0x5A37F0

-- StandardSelectablePart (0x1C bytes, vtable 0x9F9CF0): +0xC name 0x881F8EFA, +0x10 part, +0x18 slot
local SEL = S.class()
S.SelectablePart = SEL
function SEL.init(self, host, part, slot, name) for _ in next, NOJIT do end self.host = host; self.p = part; self.slot = slot; self.name = u32(name or 0x881F8EFA); return self end
function SEL.new(...) for _ in next, NOJIT do end return SEL.init(setmetatable({}, SEL), ...) end
function SEL:db() for _ in next, NOJIT do end return self.host.session.db end
function SEL:vf04() for _ in next, NOJIT do end return self.slot end
function SEL:vf08() for _ in next, NOJIT do end return SEL.new(self.host, self:vf50(), self:vf54(), self.name) end   -- 0x852810 / 0x8528E0 clone
-- vf0C 0x8420F0(record, flag): the body-kit coupling, then 0x4BAC50(slot, part, car type, flag) (EC: 0x10017DD0)
function SEL:vf0C(rec, flag) for _ in next, NOJIT do end
    if self.host.ec then self.host.ec:vf0C(self, rec, flag); return end
    local Ss, db = self.host.session, self:db()
    rec = rec or Ss.working
    local ct, p = rec.cartype, self:vf50()
    local function kit(slot, fmt) for _ in next, NOJIT do end rec:set(slot, db:byName(ct, slot, fmt), ct, 0) end
    local s = self.slot
    if s == 0x17 then
        if p ~= nil then
            if db:attr(p, "A_796C0CB0") ~= 0 then rec:clear0(ct, 0x48); rec:clear0(ct, 0x4A); rec:clear0(ct, 0x4F)
            else
                local a, b, c = rec:installed(0x48), rec:installed(0x4A), rec:installed(0x4F)
                if a == nil then kit(0x48, "%s_KIT00_FRONT_BUMPER") end
                if b == nil then kit(0x4A, "%s_KIT00_REAR_BUMPER") end
                if c == nil then kit(0x4F, "%s_KIT00_SKIRT") end
            end
        end
    elseif s == 0x48 or s == 0x4A or s == 0x4F then
        local body = rec:installed(0x17)
        if body ~= nil and db:attr(body, "A_796C0CB0") ~= 0 then
            rec:clear0(ct, 0x17)
            kit(0x17, "%s_KIT00_BODY")
            local a, b, c = rec:installed(0x48), rec:installed(0x4A), rec:installed(0x4F)
            if s ~= 0x48 and a == nil then kit(0x48, "%s_KIT00_FRONT_BUMPER") end
            if s ~= 0x4A and b == nil then kit(0x4A, "%s_KIT00_REAR_BUMPER") end
            if s ~= 0x4F and c == nil then kit(0x4F, "%s_KIT00_SKIRT") end
        end
    end
    rec:set(s, p, Ss:carType(), flag)
end
function SEL:vf10(b) for _ in next, NOJIT do end self.host.session:preview(self, b) end            -- 0x866A40 -> 0x8658B0
function SEL:vf18() for _ in next, NOJIT do end                                                      -- 0x842600
    if self.p == nil then return 0 end
    if self.name ~= 0x881F8EFA then return self.name end
    return self:db():feName(self.p)
end
function SEL:vf1C() for _ in next, NOJIT do end return self:db():nameHash(self:vf50()) end          -- 0x842660
function SEL:vf20() for _ in next, NOJIT do end return 0xCF2CF131 end                                -- 0x582980
function SEL:vf28() for _ in next, NOJIT do end return self:vf18() end                               -- 0x842690
function SEL:vf2C() for _ in next, NOJIT do end                                                      -- 0x8426A0 (PORT_EXCEPTIONS "everything free")
    local H = self.host
    if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then return 0 end
    notPorted("0x8426A0 career price (0x4B13E0)")
end
function SEL:vf30() for _ in next, NOJIT do end return 1 end                                         -- 0x842730 (unlock-all)
function SEL:vf34() for _ in next, NOJIT do end return self:db():attr(self:vf50(), "A_03B83203") == 1 and 1 or 0 end   -- 0x842750
function SEL:vf38() for _ in next, NOJIT do end return 0 end                                         -- 0x8427C0
function SEL:vf3C() for _ in next, NOJIT do end end                                                  -- 0x8427E0
function SEL:vf40() for _ in next, NOJIT do end return 1 end                                         -- 0x582990
function SEL:vf44(rec) for _ in next, NOJIT do end return rec:owns(self:vf50()) end                  -- 0x842800
function SEL:vf48(rec) for _ in next, NOJIT do end                                                   -- 0x842770
    local i = rec:installed(self:vf54())
    return i ~= nil and self:db():nameHash(i) == self:db():nameHash(self:vf50())
end
function SEL:vf50() for _ in next, NOJIT do end return self.p end
function SEL:vf54() for _ in next, NOJIT do end return self.slot end
function SEL:vf58(o) for _ in next, NOJIT do end return o:vf5C() == self:vf5C() end                  -- 0x5829C0
function SEL:vf5C() for _ in next, NOJIT do end return self:db():nameHash(self:vf50()) end           -- 0x852880
end
