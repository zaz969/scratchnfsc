--@name NFSC FE screens (i: colour chooser, vinyl part, layer management)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part i (JS lines 3628-3988): the colour chooser 0x8614F0 and paint
-- chooser 0x861AA0, the FeColourChooser factory 0x585490, VinylSelectablePart 0x5889A0 (+ nfsc_vinyl.js transformOp /
-- tableOp), the layer option and FeLayerManagement 0x85BFC0, the vinyl list option. The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, rshift, arshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift, bit.arshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local labelObj, textObj, setColourARGB, scriptTo, fmtGrouped, vis = S.labelObj, S.textObj, S.setColourARGB, S.scriptTo, S.fmtGrouped, S.vis
local abs = math.abs
local K255 = S.K255
local WMS, IS, IO, PO = S.WidgetMenuScreen, S.IconScrollerScreen, S.IconOption, S.PartOption

-- nfsc_vinyl.js: 0x577A20 ops on a record node; the (op, amount) of table 0xA7B690
function S.transformOp(L, op, amt, lock) for _ in next, NOJIT do end
    local function xy(v) for _ in next, NOJIT do end v = v + amt; if v < -0x1FF then return -0x200 end; if 0x1FF < v then return 0x1FF end; return v end   -- 0x7B0F60 / 0x7B0F90
    local function wrap(v) for _ in next, NOJIT do end return band(v + amt, 0xFF) end                                                                         -- 0x7B0FC0 / 0x7B0FF0
    local function sc(v) for _ in next, NOJIT do end local q = band(v + 0x10, 0xFF) + amt; if q < 1 then return 0xF0 end; if 0xFF < q then q = 0xFF end; return band(q - 0x10, 0xFF) end   -- 0x7B1020 / 0x7B1050
    if op == 0 then L.x = xy(L.x)
    elseif op == 1 then L.y = xy(L.y)
    elseif op == 2 then L.a = wrap(L.a)
    elseif op == 3 then if not lock then L.b = wrap(L.b) end
    elseif op == 4 then if not lock then L.a = wrap(L.a); L.b = wrap(L.b) end
    elseif op == 5 then L.sx = sc(L.sx); if lock then L.sy = sc(L.sy) end
    elseif op == 6 then L.sy = sc(L.sy); if lock then L.sx = sc(L.sx) end end
end
function S.tableOp(tbl, mode, tool, dir) for _ in next, NOJIT do end
    local e = tbl[(dir + (tool + mode * 4) * 4) + 1]
    return arshift(lshift(e, 28), 28), arshift(lshift(e, 24), 28)
end

local CC_SND = { 0x9120409E, 0xB5971BF1, 0x911C0A4B, 0x72619778, 0x480DF13F, 0xB205316C, 0x48122792, 0x4AC5E165 }
local CC_REDO = { 0x911C0A4B, 0x5073EF13, 0x5B481ED5, 0x72619778, 0x9120409E, 0xB5971BF1, 0xD9FEEC59 }
-- colour chooser base 0x8614F0(args, swatch slot, group slot, brand) (vtable 0x9FABEC; [0xBBAAE8] = it)
local CCH = S.class(WMS)
S.ColourChooser = CCH
function CCH.init(self, host, a, swatchSlot, groupSlot, brand) for _ in next, NOJIT do end
    WMS.init(self, host, a, 0xF, 0xA, 1, 1)
    local H, P = host, self.fpkg
    self.sel = S.TypeSelector.new(H, 0x925160A8, 1, 0)
    self.sel.pkg = P; self.sel.pkgName = self.name
    self.groupSlot = groupSlot
    self.swatches = {}
    self.barActive = 1
    self.swatchSlot = swatchSlot; self.brand = brand
    self.bar = S.ColourBar.new(self, P, "COLOURBAR", 0, 89.0, 1.0, 1.0, 1, 38.0)
    for i = 1, 0x96 do for _ in next, NOJIT do end
        local o = findObj(P, bhash("EVENT_ICON_" .. i))
        self.list:addGroup(S.WidgetGroup.new(o))
        self.list:addWidget(S.Widget.new(H, 0, 0))
    end
    self.sel.textGroup = findObj(P, 0xA4A1139C)
    if self.list.cursor then scriptTo(self.list.cursor, 0x16A259) end
    self:fill(self.brand, nil, -1.0)
    H.colour = self
    return self
end
-- vf08 0x8418E0 (FE sound)
function CCH:vf8sound(msg, i) for _ in next, NOJIT do end
    if self.barActive ~= 0 then return i end
    msg = u32(msg)
    if not has(CC_SND, msg) then return i end
    local r = self.list.dirty ~= 0 and i or -1
    self.list.dirty = 0
    return r
end
-- 0x85C390(brand, record entry, hue): returns the 0-based index or -1
function CCH:fill(brand, ent, hue) for _ in next, NOJIT do end
    local db = self.host.session.db
    self.swatches = S.paintList(self.host, self.swatchSlot, brand)
    local best, k = 1.0, -1
    for i, sp in ipairs(self.swatches) do for _ in next, NOJIT do end
        if ent == nil then
            if hue ~= -1.0 then
                local d = abs(f32(hue - S.swatchHue(db, sp:vf50())))
                if d < best then best = f32(d); k = i - 1 end
            end
        elseif ent.swatch == sp:vf50() then k = i - 1 end
    end
    return k
end
-- 0x851ED0(index, entry, sat, val)
function CCH:recolour(index, ent, sat, val) for _ in next, NOJIT do end
    local db = self.host.session.db
    local sp = self.swatches[index + 1]
    local c = sp and S.swatchRGB(db, sp:vf50()) or { 0, 0, 0 }   -- the JS's swatchRGB(db, null): attr of null = 0
    local h = S.hsvFromRgb(f32(c[1] * K255), f32(c[2] * K255), f32(c[3] * K255))[1]
    if self.list:count() ~= 0x96 then return end
    local k, best, i = -1, 2.0, 0
    local row = 0
    while i < 0x96 do for _ in next, NOJIT do end
        local vv = f32(1.0 - f32(row * 0.10000000149011612))
        for col = 0, 0xE do for _ in next, NOJIT do end
            local ss = f32(1.0 - f32(col * 0.06666667014360428))
            local rgb = S.rgbFromHsv(h, ss, vv, { 0, 0, 0 })
            local R, G, B = band(trunc(f32(rgb[1] * 255.0)), 0xFF), band(trunc(f32(rgb[2] * 255.0)), 0xFF), band(trunc(f32(rgb[3] * 255.0)), 0xFF)
            if ent then if ent.b4 == col and ent.b5 == row then k = i end
            elseif sat ~= -1.0 and val ~= -1.0 then
                local d = f32(f32(abs(f32(val - vv))) + f32(abs(f32(sat - ss))))
                if d < best then best = d; k = i end
            end
            local g = self.list.groups[i + 1]
            if g and g.obj then setColourARGB(g.obj, u32(bor(0xFF000000, lshift(R, 16), lshift(G, 8), B))) end
            i = i + 1
        end
        row = row + 1
    end
    self.list:select(k >= 0 and k or 0, -1)
end
-- 0x861700(entry, hue, sat, val)
function CCH:pick(ent, hue, sat, val) for _ in next, NOJIT do end
    self.barActive = 0
    if self.list.cursor then scriptTo(self.list.cursor, 0x1CA7C0) end
    self.bar:off()
    if ent and ent.group ~= nil then self.sel:select(u32(self.host.session.db:attr(ent.group, "LANGUAGEHASH"))) end
    local k = self:fill(self.brand, ent, hue)
    self.bar.v = f32(k)
    self.bar:draw()
    self:vf24()
    self:recolour(k, ent, sat, val)
    self.list:vf08()
end
-- vf18 0x841B60: {column, row} of the current cell, the swatch part of the bar's index
function CCH:vf18() for _ in next, NOJIT do end
    local i = self.list.cur and idx(self.list.widgets, self.list.cur) + 1 or self.list:count()
    local sp = self.swatches[trunc(self.bar.v) + 1]
    return { b4 = band((i - 1) % 15, 0xFF), b5 = band(trunc((i - 1) / 15), 0xFF), swatch = sp and sp:vf50() or nil, group = nil }
end
function CCH:vf1C() for _ in next, NOJIT do end notPorted("colour chooser vf1C (pure in 0x9FABEC)") end
function CCH:vf20() for _ in next, NOJIT do end end
function CCH:vf24() for _ in next, NOJIT do end end
-- vf04 0x841950
function CCH:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    self:base(msg, obj, ctl)
    msg = u32(msg)
    local L = self.list
    if msg == 0x911C0A4B and self.barActive ~= 0 then
        self.barActive = 0
        if L.cursor then scriptTo(L.cursor, 0x1CA7C0) end
        self.bar:off()
        L:select(0, -1)
        return
    end
    if (msg == 0x5073EF13 or msg == 0xD9FEEC59) and self.sel.n > 1 then self.sel:vf10(nil, msg); self:vf20() end
    if msg == 0x72619778 and self.barActive == 0 then
        local k = L:curIdx()
        if k >= 0 and k < 0xF then self.barActive = 1; self.bar:on(); if L.cursor then scriptTo(L.cursor, 0x16A259) end end
    end
    if self.barActive ~= 0 then self.bar:input(msg) else L:vf04(msg, obj, ctl, p4) end
    if has(CC_REDO, msg) then self:vf1C(); self:vf24() end
end
function CCH:destroy() for _ in next, NOJIT do end self.swatches = {}; self.host.colour = nil; WMS.destroy(self) end   -- 0x8616E0 -> 0x85C270

-- paint chooser 0x861AA0(args, swatch slot, group slot)
local PCH = S.class(CCH)
S.PaintChooser = PCH
function PCH.new(host, a, swatchSlot, groupSlot) for _ in next, NOJIT do end
    local self = CCH.init(setmetatable({}, PCH), host, a, swatchSlot, groupSlot, 0)
    local H = host
    local Ss = H.session
    local db = Ss.db
    local names = {}
    for _, gp in ipairs(S.paintList(H, groupSlot, 0)) do for _ in next, NOJIT do end
        local p = gp:vf50()
        local nm = p == nil and 0x92CC1ECA or u32(db:attr(p, "LANGUAGEHASH"))
        if groupSlot == 0x61 or groupSlot == 0x5B then names[#names + 1] = nm end
    end
    self.sel:setNames(names, #names)
    labelObj(self.fpkg, 0xB71B576D, groupSlot == 0x61 and 0x48D5DFE7 or 0x6C195B13)
    if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then vis(findObj(self.fpkg, 0xC35E41CF), 0) end
    local n = swatchSlot == 0x5C and 0 or swatchSlot == 0x62 and 1 or -1
    local ent = n >= 0 and Ss.working:paint(n) or nil
    if ent and ent.swatch ~= nil then self:pick(ent, -1.0, -1.0, -1.0)
    else self.bar.v = 0; self.bar:draw(); self:vf24(); self.list:vf08() end
    return self
end
function PCH:curName() for _ in next, NOJIT do end return self.sel.names and self.sel.names[self.sel.idx + 1] or nil end
-- 0x8521B0
function PCH:current() for _ in next, NOJIT do end
    local sp = self.swatches[trunc(self.bar.v) + 1]
    local c = self:vf18()
    if not sp then return nil end
    sp.b4 = c.b4; sp.b5 = c.b5
    local nm = self:curName()
    if truthy(nm) then sp.group = S.groupByName(self.host, nm, self.groupSlot) end
    return sp
end
function PCH:vf18() for _ in next, NOJIT do end                                        -- 0x852150
    local c = CCH.vf18(self)
    c.group = S.groupByName(self.host, self:curName() or 0, self.groupSlot)
    return c
end
function PCH:vf1C() for _ in next, NOJIT do end local sp = self:current(); if sp then sp:vf10(1) end end   -- 0x85C520
function PCH:vf24() for _ in next, NOJIT do end local H = self.host; if truthy(H:g5792A0(0)) or truthy(H.g_bbaaa5) then notPorted("0x85C530 career price texts") end end
-- FeColourChooser factory 0x585490
function S.colourChooserFactory(h, a) for _ in next, NOJIT do end
    if truthy(h:g5792A0(0xE)) then return S.VinylColourChooser.new(h, a) end
    if truthy(h:g5792A0(0xF)) then return PCH.new(h, a, 0x5C, 0x5B) end
    if truthy(h:g5792A0(0x10)) then return PCH.new(h, a, 0x62, 0x61) end
    if truthy(h:g5792A0(0x11)) then return PCH.new(h, a, 0x5C, 0x5B) end
    return nil
end

-- ================================================================== vinyl screens (SPEC 25.24)
local VINYL_LOCKED, VINYL_NODELETE = { 0xB231A087, 0xBDF0E6D0 }, { 0x3691263B, 0x7DCF6851 }
-- VinylSelectablePart (0x24 bytes, vtable 0x9D18A8)
local VP = S.class()
S.VinylPart = VP
function VP.new(host, i, part) for _ in next, NOJIT do end return setmetatable({ host = host, idx = i, snap = nil, p = part, f20 = 0, f21 = 0 }, VP) end
function VP:db() for _ in next, NOJIT do end return self.host.session.db end
function VP:W() for _ in next, NOJIT do end return self.host.session.working end
function VP:attr(name, def) for _ in next, NOJIT do end if self.p == nil then return def or 0 end return self:db():attr(self.p, name, def or 0) end
function VP:gl() for _ in next, NOJIT do end return u32(self:attr("GROUPLANGUAGEHASH")) end
function VP:vf04() for _ in next, NOJIT do end return 0x63 end
function VP:vf08() for _ in next, NOJIT do end                                         -- 0x588A90
    local c = VP.new(self.host, self.idx, self.p)
    c.f21 = self.f21; c.f20 = 0
    c.snap = self:W():vinylCount() ~= 0 and self:W():vinylSnapshot() or nil
    return c
end
function VP:pinCopy() for _ in next, NOJIT do end local c = VP.new(self.host, self.idx, self.p); c.f20 = self.f20; c.f21 = self.f21; return c end   -- 0x588940
function VP:vf0C(rec) for _ in next, NOJIT do end                                      -- 0x5776E0
    if self.snap == nil then if self.f21 ~= 0 then rec:vinylClear() end; return 1 end
    if rec then rec:vinylCopyFrom(self.snap) end
    return 1
end
function VP:vf10(b) for _ in next, NOJIT do end self.host.session:previewSlot4(self, self.f20, b) end   -- 0x577740 -> 0x865A70
function VP:vf18() for _ in next, NOJIT do end return 0xAD73A35B end
function VP:vf20() for _ in next, NOJIT do end return 0xCF2CF131 end
function VP:vf24() for _ in next, NOJIT do end return self:vf18() end
function VP:vf28() for _ in next, NOJIT do end return 0x6A65CF99 end
function VP:vf2C() for _ in next, NOJIT do end local H = self.host; if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then return 0 end; notPorted("0x577D50 career price (0x4B1320)") end
function VP:vf30() for _ in next, NOJIT do end return 1 end
function VP:vf34() for _ in next, NOJIT do end return 0 end
function VP:vf38() for _ in next, NOJIT do end return 0 end
function VP:vf3C() for _ in next, NOJIT do end end
function VP:vf40() for _ in next, NOJIT do end return 1 end
function VP:vf44(rec) for _ in next, NOJIT do end return self.p ~= nil and rec:owns(self.p) end
function VP:vf48(rec) for _ in next, NOJIT do end                                      -- 0x577E80
    local n = rec:vinylCount()
    for i = 0, n - 1 do for _ in next, NOJIT do end
        local q = rec:vinylPart(i)
        if q ~= nil and self:db():nameHash(q) == self:db():nameHash(self.p) then return 1 end
    end
    return 0
end
function VP:vf4C() for _ in next, NOJIT do end self.host:setVar(0x4290, 1); self.host:setVar(0x4358, 1) end
function VP:vf50() for _ in next, NOJIT do end return nil end
function VP:vf54() for _ in next, NOJIT do end return 0x5F end
function VP:vf5C() for _ in next, NOJIT do end if self.p == nil then return 0xFFFFFFFF end return self:db():nameHash(self.p) end
function VP:vf74() for _ in next, NOJIT do end if self.p == nil then return 0x6F1C7FA4 end return u32(self:attr("VINYLLANGUAGEHASH")) end
function VP:group() for _ in next, NOJIT do end if self.p == nil then return 0 end return self:db():sub(self.p) end
function VP:groupName() for _ in next, NOJIT do end if self.p == nil then return 0x6F1C7FA4 end return self:gl() end
function VP:deletable() for _ in next, NOJIT do end return not has(VINYL_NODELETE, self:gl()) end
function VP:hasColours() for _ in next, NOJIT do end if has(VINYL_LOCKED, self:gl()) then return 0 end return self:colourCount() ~= 0 and 1 or 0 end
function VP:hasTransform() for _ in next, NOJIT do end return self:gl() ~= 0x37BC5DC1 end
function VP:locked() for _ in next, NOJIT do end return has(VINYL_LOCKED, self:gl()) end
function VP:mirrorAttr() for _ in next, NOJIT do end return self:attr("MIRROR") ~= 0 and 1 or 0 end
function VP:colourCount() for _ in next, NOJIT do end                                  -- 0x577CD0
    local i = 0
    while i < 4 do for _ in next, NOJIT do end
        local v = u32(self:attr("COLOR" .. i .. "LANGUAGEHASH"))
        if v == 0 or v == 0xFFFFFFFF then break end
        i = i + 1
    end
    return i
end
function VP:colourName(i) for _ in next, NOJIT do end if i < 0 or i > 4 then return nil end return u32(self:attr("COLOR" .. i .. "LANGUAGEHASH")) end
function VP:colourHSV(i, out) for _ in next, NOJIT do end                              -- 0x577930
    local v = u32(self:attr("COLOR" .. i .. "ID"))
    if v == 0 then return out end
    local hsv = S.hsvFromRgb(f32(band(v, 0xFF) * K255), f32(band(rshift(v, 8), 0xFF) * K255), f32(band(rshift(v, 16), 0xFF) * K255))
    out.h = hsv[1]; out.s = hsv[2]; out.v = hsv[3]
    return out
end
function VP:setPart(b) for _ in next, NOJIT do end self:W():vinylSetPart(self.idx, self.p); self:vf10(b) end   -- 0x577760
function VP:newLayer() for _ in next, NOJIT do end self.idx = 0; self:W():vinylInsert(self:db():find(5, 0x5F)); self.f21 = 0; self:vf10(0); return self.idx end   -- 0x577790
function VP:removeLayer() for _ in next, NOJIT do end self:W():vinylRemove(self.idx); self.host.session:refresh() end   -- 0x5777D0
function VP:deleteLayer() for _ in next, NOJIT do end                                  -- 0x5777F0
    local Ss = self.host.session
    self:W():vinylRemove(self.idx)
    if self:W():vinylCount() == 0 and Ss.saved:vinylCount() ~= 0 then self.f21 = 1 end
    Ss:addToCart(); Ss:refresh()
end
function VP:move(up) for _ in next, NOJIT do end local Ss = self.host.session; self:W():vinylSwap(truthy(up), self.idx); Ss:addToCart(); Ss:refresh() end   -- 0x577840
function VP:layerName(i) for _ in next, NOJIT do end local p = self:W():vinylPart(i); if p == nil then return 0x6F1C7FA4 end return u32(self:db():attr(p, "VINYLLANGUAGEHASH")) end
function VP:setColour(c, e) for _ in next, NOJIT do end self:W():vinylSetColour(self.idx, c, e.b1, e.b2, e.part) end   -- 0x5778D0
function VP:colourOf(c, out) for _ in next, NOJIT do end return self:W():vinylColour(self.idx, c, out) end             -- 0x577910
function VP:clearColours() for _ in next, NOJIT do end self:W():vinylClearColours(self.idx) end                       -- 0x5779B0
function VP:transform(op, amt) for _ in next, NOJIT do end                             -- 0x577A20
    local L = self:W():vinylNode(self.idx)
    if not L then notPorted("0x577A20 without a node (0x4AE5C0 returns 0)") end
    if op >= 0 and op <= 6 then S.transformOp(L, op, amt, self:locked()) end
    self:vf10(0)
end
function VP:setMirror(m) for _ in next, NOJIT do end self:W():vinylSetMirror(self.idx, m) end
function VP:resetTransform() for _ in next, NOJIT do end self:W():vinylResetTransform(self.idx); self:vf10(0) end
function VP:recMirror() for _ in next, NOJIT do end return self:W():vinylMirror(self.idx) end

local LO_MOVE = { 0x911C0A4B, 0x5B481ED5, 0x72619778, 0x9120409E, 0xB5971BF1 }
-- layer option (vtable 0x9F9C10)
local LO = S.class(IO)
S.LayerOption = LO
function LO.new(nameHash, id, part) for _ in next, NOJIT do end local self = IO.init(setmetatable({}, LO), nameHash, id, 1, 0); self.vp = part; return self end
function LO:vf8(pkg, msg, obj, ctl, p4) for _ in next, NOJIT do end                    -- 0x851890
    if has(LO_MOVE, u32(msg)) then self.vp.idx = self.id end
    IO.vf8(self, pkg, msg, obj)
end
-- FeLayerManagement (ctor 0x85BFC0): icon scroller (kind 2, flags 0x2A, spacing 5.0, visible 4); [0xBBAAE0] = it
local FLM = S.class(IS)
S.FeLayerManagement = FLM
function FLM.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FLM), host, a, 2, 0x2A, 5.0, 4)
    self.f164 = -1
    host.layers = self
    self.vp = VP.new(host, 0, nil)
    self.vp:vf10(1)
    return self
end
-- vf18 0x851930(index)
function FLM:vf18(index) for _ in next, NOJIT do end
    local H = self.host
    local W, sc = H.session.working, self.sc
    sc:clear()
    self:title(0x5C99ABF8)
    local n = W:vinylCount()
    local v = n > 3 and 5 or 3
    sc.spacingN = v; sc.visible = v - 1
    if W:vinylCount() ~= 0 then
        for i = 0, n - 1 do for _ in next, NOJIT do end self:addOption(LO.new(self.vp:layerName(i), i, self.vp)) end
        self:vf1C()
        H.E:send(fhash("SHOW_ALL_PROMPTS"), nil, self.fpkg, FE.T_PKG, 0xFF)
        if index ~= -1 then self:vfC(index >= n and index - 1 or index) end
    else
        self:addOption(IO.new(0x373EB53D, -1, 1, 0))
        self:vf1C()
        H.E:send(fhash("SHOW_SOME_PROMPTS"), nil, self.fpkg, FE.T_PKG, 0xFF)
    end
    self:vf20()
end
-- vf04 0x851B10
function FLM:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    IS.vf4(self, msg, obj, ctl, p4)
    local H, sc = self.host, self.sc
    if H.session.working:vinylCount() == 0 then return end
    msg = u32(msg)
    if msg == 0xD9FEEC59 then
        if not sc.cur then return end
        local k = sc:indexOf(sc.cur)
        if k > 0 then self.vp:move(1); self.vp.idx = k - 1; self:vf18(k - 1) end
    elseif msg == 0x5073EF13 then
        local k = sc.cur and sc:indexOf(sc.cur) or 0
        if k < #sc.list - sc.visible - 1 then self.vp:move(0); self.vp.idx = k + 1; self:vf18(k + 1) end
    end
end
-- 0x841270
function FLM:deleteCurrent() for _ in next, NOJIT do end
    self.vp:deleteLayer()
    self:vf18(self.sc.cur and self.sc:indexOf(self.sc.cur) or 0)
    if self.sc.cur then self.sc.cur:vf8(self.fpkg, 0x5B481ED5, nil, 0, 0) end
end
function FLM:vf24() for _ in next, NOJIT do end return 0 end
function FLM:vf28() for _ in next, NOJIT do end return 0 end
function FLM:vf2C() for _ in next, NOJIT do end end
function FLM:destroy() for _ in next, NOJIT do end self.host.layers = nil; self.vp = nil; IS.destroy(self) end

-- vinyl list option (vtable 0x9F7B0C)
local VSO = S.class(PO)
S.VinylSubOption = VSO
function VSO.new(part) for _ in next, NOJIT do end
    local self = PO.new(part:vf74(), 0, part, 1, 0, 0)
    setmetatable(self, VSO)
    self.vp = part; part.f20 = 1
    return self
end
-- vf8 0x8612F0(pkg, msg, obj, ctl, p4)
function VSO:vf8(pkg, msg, obj, ctl, p4) for _ in next, NOJIT do end
    PO.vf8(self, pkg, msg, obj, ctl, p4)
    local H = self.host
    local Ss, P = H.session, self.vp
    msg = u32(msg)
    if has(LO_MOVE, msg) then
        P:setMirror(P:mirrorAttr())
        if P.p ~= nil and truthy(Ss:vinylFits(Ss.db:nameHash(P.p))) then P:setPart(1); return end
        self.flag20 = 1
        if H.customize then H.customize:setState(0x1E) end
        return
    end
    if msg == 0x0C407210 then Ss:deferred(1); return end
    if msg == 0x9C11442B then
        if truthy(p4) then for i = 0, 3 do for _ in next, NOJIT do end P:setColour(i, { b1 = 0, b2 = 0, part = nil }) end; return end
        local scr = H.vinylSel
        if not scr or scr.defColour == nil then return end
        for i = 0, 3 do for _ in next, NOJIT do end P:setColour(i, { b1 = 0xE, b2 = truthy(ctl) and 9 or 0, part = scr.defColour }) end
    end
end
function VSO:vf34(pkg) for _ in next, NOJIT do end textObj(pkg, 0x3A0F4BE4, fmtGrouped(0)) end   -- 0x8410B0
end
