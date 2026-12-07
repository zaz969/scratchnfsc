--@name NFSC FE screens (h: widget menu screen, performance slider, paint helpers)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part h (JS lines 3288-3628): the widget-menu screen 0x5B25F0, the
-- performance tune widget / list / FePerformanceSlider 0x85A9D0, the colour bar 0x5B07C0, the paint type selector
-- 0x587CA0, the paint part, 0x842CE0 / 0x8531A0 / 0x842FB0 and HSV 0x46E440 / 0x46E580. The JS's comments cite every
-- rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, rshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local playScript, textObj, labelObj, setLabel, setText, setTexHash, setPos = S.playScript, S.textObj, S.labelObj, S.setLabel, S.setText, S.setTexHash, S.setPos
local extent, minCorner, topLeft, scriptTo, sprintf = S.extent, S.minCorner, S.topLeft, S.scriptTo, S.sprintf
local posToCode, codeToPos = S.posToCode, S.codeToPos
local WL, WD, SEL, SL = S.WidgetList, S.Widget, S.SelectablePart, S.Slider

-- widget-menu screen 0x5B25F0(a, cols, rows, focus, b) (vtable 0x9D49AC)
local WMS = S.class(S.MenuScreen)
S.WidgetMenuScreen = WMS
function WMS.init(self, host, a, cols, rows, focus, b) for _ in next, NOJIT do end
    S.MenuScreen.init(self, host, a)
    self.list = self:makeList(cols, rows, focus, b)
    return self
end
function WMS:makeList(cols, rows, focus, b) for _ in next, NOJIT do end return WL.new(self, cols, rows, focus, b, 1) end
function WMS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end self.list:vf04(msg, obj, ctl, p4); self:base(msg, obj, ctl) end   -- 0x5CA620
local WMS_A = { 0x9120409E, 0xB5971BF1, 0x48122792, 0x4AC5E165, 0xB56D1ABC, 0x637F39CF }
local WMS_B = { 0x911C0A4B, 0x72619778, 0x480DF13F, 0xB205316C, 0xB568E469, 0xAAD55216 }
-- vf08 0x576A60 (FE sound)
function WMS:vf8sound(msg, i) for _ in next, NOJIT do end
    msg = u32(msg)
    local L = self.list
    if has(WMS_A, msg) then
        local r = (L.dirty == 0 and i ~= -1) and 0x10 or i
        L.dirty = 0
        return r
    end
    if has(WMS_B, msg) then
        local r = (L.dirty == 0 and i ~= -1 and L.fA9 == 0) and 0x10 or i
        L.dirty = 0
        return r
    end
    return i
end

-- performance tune widget 0x850DA0(pkg, index, n, pos) (vtable 0x9F9B68)
local PTW = S.class(WD)
S.PerfTuneWidget = PTW
function PTW.new(host, pkg, index, n, pos) for _ in next, NOJIT do end
    local self = WD.init(setmetatable({}, PTW), host, 0, 0)
    self.index = index; self.pos = pos; self.n = n; self.pkg = pkg
    self.frames = {}
    for k = 0, n - 1 do for _ in next, NOJIT do end self.frames[k + 1] = findObj(pkg, bhash("FRAME_" .. (index * 3 + 1 + k))) or false end
    self:frameScripts()
    return self
end
function PTW:frameScripts() for _ in next, NOJIT do end                                -- 0x8405D0
    for k, f in ipairs(self.frames) do for _ in next, NOJIT do end if f then playScript(f, fhash((k - 1) == self.pos and "SELECTED" or "NORMAL")) end end
end
function PTW:vf08(msg, obj, ctl, p4) for _ in next, NOJIT do end                       -- 0x850E80
    msg = u32(msg)
    if msg == 0x911C0A4B or msg == 0x5B481ED5 or msg == 0x72619778 then self:frameScripts(); return end
    if msg == 0xB5971BF1 then if self.pos < self.n - 1 then self.pos = self.pos + 1; self:frameScripts() end; return end
    if msg == 0x9120409E then if self.pos > 0 then self.pos = self.pos - 1; self:frameScripts() end; return end
    WD.vf08(self, msg, obj, ctl, p4)
end
-- FePerformanceSlider's list (vtable 0x9FA9F0): vf08 0x85AB80
local PSL = S.class(WL)
S.PerfSliderList = PSL
function PSL.new(...) for _ in next, NOJIT do end return WL.init(setmetatable({}, PSL), ...) end
function PSL:vf08() for _ in next, NOJIT do end
    WL.vf08(self)
    local Sc = self.screen
    local part, W = Sc.part, Sc.widgets
    Sc:cursorUpdate()
    local c0 = posToCode(W[1].pos)
    local code = bor(band(part.code, bnot(3)), c0)
    if truthy(Sc.tires) then code = bor(band(code, bnot(0xC), bnot(0x30)), lshift(c0, 2), lshift(c0, 4))
    else code = bor(band(code, bnot(0xC), bnot(0x30)), lshift(posToCode(W[2].pos), 2), lshift(posToCode(W[3].pos), 4)) end
    part.code = code
    part:vf10(0)
    local B = Sc.bar
    local t = Sc:tuneValue(code)
    local x = t > B.min and t or B.min
    B.v2 = x < B.max and x or B.max
    B:draw()
end
-- FePerformanceSlider (ctor 0x85A9D0, vtable 0x9FA9FC): widget menu (1 column, 3 rows, focus mode); [0xBBAACC] = it
local FPS = S.class(WMS)
S.FePerformanceSlider = FPS
function FPS.new(host, a) for _ in next, NOJIT do end
    local self = WMS.init(setmetatable({}, FPS), host, a, 1, 3, 1, 0)
    self.widgets = { false, false, false }
    self.bar = S.PerfBar.new()
    self.part = nil; self.tires = 0
    self.v7020 = host.session:var7020() ~= 0 and 1 or 0
    host.perfSlider = self
    self.cursorObj = findObj(self.fpkg, fhash("CURSOR_POSITION"))
    self.logos = {}
    return self
end
function FPS:makeList(cols, rows, focus, b) for _ in next, NOJIT do end return PSL.new(self, cols, rows, focus, b, 1) end
-- 0x6C2320 on the part's code
local TRITS = { [0] = 0, -1, 1, 0 }
function FPS:tuneValue(code) for _ in next, NOJIT do end
    local up = self.host.session.page.upgrades()
    local s = 0
    for k = 0, 2 do for _ in next, NOJIT do end
        local c = band(rshift(code, 2 * k), 3)
        local tr = up.tune_trits and up.tune_trits[c + 1] or TRITS[c]
        s = f32(f32(f32(tr) * f32(up.tune_weights[k + 1])) + s)
    end
    return s
end
function FPS:count() for _ in next, NOJIT do end return truthy(self.tires) and 1 or 3 end
local TYPE_STR = { [0] = "TIRES", "BRAKES", "SUSPENSION", "TRANSMISSION", "ENGINE", "TURBO", "NITROUS" }
-- 0x860040(part)
function FPS:setup(part) for _ in next, NOJIT do end
    local H, P, L = self.host, self.fpkg, self.list
    self.part = part
    L:clear()
    local ty, level = part.type, part.level
    self.tires = ty == 0 and 1 or 0
    for i = 0, self:count() - 1 do for _ in next, NOJIT do end L:addGroup(S.WidgetGroup.new(findObj(P, bhash("BAR_GROUP_" .. (i + 1))))) end
    if truthy(self.tires) then H.E:send(0x2ACD6127, nil, P, FE.T_PKG, 0xFF) end
    textObj(P, fhash("TITLE_GROUP"), sprintf(H:str(0x603C5200), H:str(self:typeLabel(ty))))
    self:labels(ty, level)
    local ts = TYPE_STR[ty] or ""
    self.bar:setup(P, "SLIDER_1", -1.0, 1.0, 0, 0, 0, -16.0)
    labelObj(P, fhash("ATTRIBUTE_1"), bhash("PART_PERF_" .. ts .. "_TUNE_01"))
    labelObj(P, fhash("ATTRIBUTE_2"), bhash("PART_PERF_" .. ts .. "_TUNE_02"))
    for i = 0, self:count() - 1 do for _ in next, NOJIT do end
        local w = PTW.new(H, P, i, 3, codeToPos(band(rshift(part.code, 2 * i), 3)))
        self.widgets[i + 1] = w; L:addWidget(w)
    end
    L:select(0, -1)
    L:vf08()
end
local TYPE_LABEL = { [0] = 0x14B2C044, 0x81A78F95, 0xE2E0B9D4, 0x151F9327, 0x8861EA53, false, 0x3EB1C0F1 }
function FPS:typeLabel(ty) for _ in next, NOJIT do end                                 -- 0x840960
    if ty == 5 then return self.v7020 ~= 0 and 0xA6DD3128 or 0x14B95469 end
    return TYPE_LABEL[ty] or 0
end
-- 0x85AD10(type, level)
function FPS:labels(ty, level) for _ in next, NOJIT do end
    local H = self.host
    local Ss, P = H.session, self.fpkg
    local tab = Ss.page.perfTable
    local grp = findObj(P, fhash("GROUP_ICON_SELECTIONS"))
    if grp then playScript(grp, 0x16A259) end
    local pv = U.key(tab.pvehicle, Ss:perfKey()) or { a247 = 0, s24 = nil }
    local lid = Ss:tier() * 3 - 4 + level
    if pv.a247 == 2 then lid = lid + 9 elseif pv.a247 == 3 then lid = lid + 0x12 end
    local recs = U.key(tab.perfsliders, tostring(ty + 5)) or {}
    local rec
    for _, r in ipairs(recs) do for _ in next, NOJIT do end if r[1] == lid then rec = r; break end end
    do for _ in next, NOJIT do end local kt = {}; for k in pairs(tab.perfsliders or {}) do for _ in next, NOJIT do end kt[#kt + 1] = type(k) .. ":" .. tostring(k) end   -- NFSCDBG (temporary)
        print(string.format("NFSCDBG perf ty %s level %s tier %s lid %s key %s pv %s a247 %s recs %d rec %s keys %s", tostring(ty), tostring(level),
            tostring(Ss:tier()), tostring(lid), Ss:perfKey(), tostring(U.key(tab.pvehicle, Ss:perfKey()) ~= nil), tostring(pv.a247), #recs,
            rec and tostring(rec[2]) .. "/" .. tostring(rec[5]) or "none", table.concat(kt, ","))) end
    if not rec then return end
    local v7020 = self.v7020
    local function map(h) for _ in next, NOJIT do end
        h = u32(h)
        if v7020 ~= 0 and h >= 0x5FECF29D and h <= 0x5FECF2A5 then return u32(h - 0x5FECF29D + 0xA9615E9C) end
        return h
    end
    local n1 = rec[2]
    if ty == 4 and (pv.s24 == "rx7" or pv.s24 == "rx8") then n1 = 0x87508C9A end
    labelObj(P, fhash("PART1"), map(n1))
    if not truthy(self.tires) then labelObj(P, fhash("PART2"), map(rec[3])); labelObj(P, fhash("PART3"), map(rec[4])) end
    self.logos = {}
    for k = 5, truthy(self.tires) and 7 or 13 do for _ in next, NOJIT do end if rec[k] ~= nil then self.logos[#self.logos + 1] = rec[k] end end
    for i, h in ipairs(self.logos) do for _ in next, NOJIT do end
        local o = findObj(P, bhash("MANUFACTURER_LOGO_" .. i))
        if o and o.type == 1 then setTexHash(o, h) end
    end
    if grp then playScript(grp, 0x6EBBFB68) end
end
-- 0x850EF0
function FPS:cursorUpdate() for _ in next, NOJIT do end
    local H = self.host
    local i = self.list:curIdx()
    local w = self.widgets[i + 1]
    if self.cursorObj then playScript(self.cursorObj, bhash("POS" .. (3 * i + w.pos + 1))) end
    H.E:send(bhash("HIGHLIGHT_CURSOR_" .. (i + 1)), nil, self.fpkg, FE.T_PKG, 0xFF)
    w:frameScripts()
end
-- vf04 0x840810
function FPS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    WMS.vf4(self, msg, obj, ctl, p4)
    msg = u32(msg)
    for i = 1, self:count() do for _ in next, NOJIT do end
        local w = self.widgets[i]
        if msg == 0xF459B307 and w then
            local k = idx(w.frames, obj)
            if k >= 0 then w.pos = k; w:frameScripts(); self.list:setCur(w, self.list.scroll) end
        end
    end
    if msg == 0xB5971BF1 or msg == 0x5B481ED5 or msg == 0x9120409E or msg == 0xF459B307 then self.list:vf08() end
end
function FPS:destroy() for _ in next, NOJIT do end self.host.perfSlider = nil; WMS.destroy(self) end

-- ================================================================== FeColourChooser (SPEC 25.21)
-- colour bar 0x5B07C0(pkg, name, min, max, step, v, wrap, inset)
local CB = S.class()
S.ColourBar = CB
function CB.new(screen, pkg, name, mn, mx, step, v, wrap, inset) for _ in next, NOJIT do end
    local self = setmetatable({ screen = screen, base = nil, sel = nil, value = nil, max = 0, min = 0, v = 0, v0 = 0, step = 0, width = 0 }, CB)
    self.wrap = truthy(wrap) and 1 or 0; self.inset = f32(inset)
    self:bind(pkg, name); self:set(mn, mx, step, v); self:draw()
    return self
end
function CB:bind(pkg, name) for _ in next, NOJIT do end                                -- 0x5A1610
    if not pkg or not name then return end
    local function F(f) for _ in next, NOJIT do end return findObj(pkg, bhash(f .. name)) end
    self.base = F("BASE_"); self.sel = F("SELECTOR_")
    local v = F("VALUE_")
    self.value = (v and v.type == 2) and v or nil
    if self.base then local e = extent(self.base); self.width = f32(e[1] - f32(self.inset + self.inset)) end
end
function CB:set(mn, mx, step, v) for _ in next, NOJIT do end                           -- 0x573750
    self.max = f32(mx); self.min = f32(mn)
    local x = self.min
    if self.min < f32(v) then x = f32(v) end
    if self.max <= x then x = self.max end
    self.v = x; self.v0 = x; self.step = f32(step)
    local r = f32(self.max - self.min)
    if not (r > 0) then self.max = 1.0; self.min = 0 end
end
function CB:draw() for _ in next, NOJIT do end                                         -- 0x5A1700
    local range = f32(self.max - self.min)
    local mc = minCorner(self.base) or { 0, 0 }
    local x0 = f32(mc[1] + self.inset)
    local t = f32(f32(f32(self.v - self.min) / range) * self.width)
    local p = topLeft(self.base) or { 0, 0 }
    setPos(self.sel, f32(t + x0), p[2])
    if self.value then setText(self.value, S.istr(trunc(self.v))) end
    self:vf04()
end
function CB:vf04() for _ in next, NOJIT do end self.screen:recolour(trunc(self.v), nil, -1.0, -1.0) end   -- 0x85C240
function CB:input(msg) for _ in next, NOJIT do end                                     -- 0x5B0860
    msg = u32(msg)
    if msg == 0xB5971BF1 then
        local f = f32(self.step + self.v)
        if self.wrap ~= 0 then self.v = f; if self.max < f then self.v = self.min end
        else self.v = (self.max < f) and self.max or f end
    elseif msg == 0x9120409E then
        local f = f32(self.v - self.step)
        if self.wrap ~= 0 then self.v = f; if f < self.min then self.v = self.max end
        else self.v = (self.min > f) and self.min or f end
    else return end
    self:draw()
end
function CB:on() for _ in next, NOJIT do end if self.sel then scriptTo(self.sel, 0x1CA7C0) end end    -- 0x5737F0
function CB:off() for _ in next, NOJIT do end if self.sel then scriptTo(self.sel, 0x16A259) end end   -- 0x5737C0

-- the paint type selector 0x587CA0(&name, enabled, id) at the chooser +0xD8 (vtable 0x9F997C)
local TS = S.class(SL)
S.TypeSelector = TS
function TS.new(host, name, enabled, id) for _ in next, NOJIT do end
    local self = SL.init(setmetatable({}, TS), host, name, enabled, id)
    self.names = nil; self.n = 0; self.special = 0; self.idx = 0
    return self
end
function TS:setNames(names, n) for _ in next, NOJIT do end                             -- 0x8416A0
    if n == 0 then return end
    self.host:sendNamed(bhash(n < 2 and "HIDE_CATEGORY" or "SHOW_CATEGORY"), self.pkgName, FE.T_PKG, 0)
    self.names = {}
    for i = 1, n do for _ in next, NOJIT do end self.names[i] = names[i] end
    self.n = n
    self:vf08(); self:vf04()
end
function TS:vf08() for _ in next, NOJIT do end self:groups(6, 1); self:groups(0x30, 0); if self.label and self.name ~= 0 then setText(self.label, self.host:str(self.name)) end end   -- 0x592CD0
function TS:vf04() for _ in next, NOJIT do end setLabel(self.textGroup, self.names[self.idx + 1]) end   -- 0x8417D0
function TS:vf10(pkg, msg) for _ in next, NOJIT do end                                 -- 0x841720
    if not (self.n > 1) then return end
    msg = u32(msg)
    if self.special == 0 then
        if msg == 0x5073EF13 then self.idx = self.idx - 1; if self.idx < 0 then self.idx = self.n - 1 end
        elseif msg == 0xD9FEEC59 then self.idx = self.idx + 1; if self.idx >= self.n then self.idx = 0 end end
    elseif msg == self.special then self.idx = (self.idx + 1) % self.n end
    self:vf04()
end
function TS:select(h) for _ in next, NOJIT do end                                      -- 0x8417F0
    if not self.names then return 0 end
    local i = idx(self.names, u32(h))
    if i < 0 then return 0 end
    self.idx = i; self:vf04()
    return 1
end

-- paint part (0x28 bytes, vtable 0x9F9E20)
local PAINT_SLOT_NAME = { [0x5B] = "BODY_PAINT_GROUP", [0x5C] = "BODY_PAINT_SWATCH", [0x61] = "WHEEL_PAINT_GROUP", [0x62] = "WHEEL_PAINT_SWATCH", [0x63] = "VINYL_COLOUR" }
local PNT = S.class(SEL)
S.PaintPart = PNT
function PNT.new(host, part, slot) for _ in next, NOJIT do end
    local self = SEL.init(setmetatable({}, PNT), host, part, slot)
    self.b4 = 0; self.b5 = 0; self.group = nil
    return self
end
function PNT:vf08() for _ in next, NOJIT do end local c = PNT.new(self.host, self:vf50(), self:vf54()); c.name = self.name; c.b4 = self.b4; c.b5 = self.b5; c.group = self.group; return c end   -- 0x8530F0
function PNT:vf0C(rec, flag) for _ in next, NOJIT do end                               -- 0x853080
    if not rec then return 0 end
    local n = self.slot == 0x5C and 0 or self.slot == 0x62 and 1 or -1
    if n < 0 then return 0 end
    rec:setPaint(n, { swatch = self:vf50(), group = self.group, b4 = band(self.b4, 0xFF), b5 = band(self.b5, 0xFF) })
    return 1
end
function PNT:vf10(b) for _ in next, NOJIT do end self.host.session:previewSlot2(self, b) end   -- 0x866A60 -> 0x865930
function PNT:vf18() for _ in next, NOJIT do end return bhash("CART_ITEM_NAME_" .. PAINT_SLOT_NAME[self.slot]) end   -- 0x842DA0
function PNT:vf24() for _ in next, NOJIT do end return self:vf18() end
function PNT:vf28() for _ in next, NOJIT do end if self.group == nil then return 0x92CC1ECA end return u32(self:db():attr(self.group, "LANGUAGEHASH")) end   -- 0x842DD0
function PNT:vf2C() for _ in next, NOJIT do end local H = self.host; if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then return 0 end; notPorted("0x853160 career price (0x4B1320)") end
function PNT:vf5C() for _ in next, NOJIT do end return bhash("PAINT_" .. S.paintType(self) .. "_" .. self.b4 .. "_" .. self.b5) end   -- 0x842E30
-- 0x842CE0
local PT = { [0x24C03398] = 0x16, [0x23D2F913] = 0x1B, [0x2421696C] = 0x17, [0x2488099F] = 0x18, [0x9EB32602] = 0x1A, [0x6F64DE4F] = 0x15, [0x667F0EEE] = 0x19 }
function S.paintType(pp) for _ in next, NOJIT do end
    local h = u32(pp:vf28())
    local w = pp.slot == 0x62 and 7 or 0
    if PT[h] ~= nil then return PT[h] + w end
    return 0x17
end
-- 0x8531A0(slot, list, brand)
function S.paintList(H, slot, brand) for _ in next, NOJIT do end
    local Ss = H.session
    local db, ct, out = Ss.db, Ss:carType(), {}
    local p = db:find(ct, slot)
    while p ~= nil do for _ in next, NOJIT do end
        if brand == 0 or u32(db:attr(p, "A_EBB03E66")) == u32(brand) then out[#out + 1] = PNT.new(H, p, slot) end
        p = db:find(ct, slot, 0, p)
    end
    return out
end
S.PAINT_CODE = { { 1, 0x2421696C }, { 2, 0x6F64DE4F }, { 4, 0x2488099F }, { 3, 0x24C03398 }, { 5, 0x9EB32602 }, { 7, 0x23D2F913 }, { 6, 0x667F0EEE } }
-- 0x842FB0(name, slot)
function S.groupByName(H, name, slot) for _ in next, NOJIT do end
    if not truthy(name) or not truthy(slot) then return nil end
    local Ss = H.session
    local db, ct = Ss.db, Ss:carType()
    local p = db:find(ct, slot)
    while p ~= nil do for _ in next, NOJIT do end
        if u32(db:attr(p, "LANGUAGEHASH")) == u32(name) then return p end
        p = db:find(ct, slot, 0, p)
    end
    return nil
end
-- 0x46E440 / 0x46E580
function S.hsvFromRgb(rv, gv, bv) for _ in next, NOJIT do end
    local mx = rv > gv and rv or gv
    mx = mx > bv and mx or bv
    local mn = rv < gv and rv or gv
    mn = mn < bv and mn or bv
    local d = f32(mx - mn)
    local v = mx
    local s = mx > 0 and f32(d / mx) or 0.0
    if not (d > 0) then return { 0.0, s, v } end
    local K6 = 0.1666666716337204
    local h
    if rv == mx then h = f32(f32(f32(gv - bv) / d) * K6); if h < 0 then h = f32(h + 1.0) end
    elseif gv == mx then h = f32(f32(f32(f32(bv - rv) / d) + 2.0) * K6)
    else h = f32(f32(f32(f32(rv - gv) / d) + 4.0) * K6) end
    return { h, s, v }
end
function S.rgbFromHsv(h, s, v, keep) for _ in next, NOJIT do end
    local x = f32(h * 6.0)
    local i = trunc(x)
    local f = f32(x - i)
    local p = f32(f32(1.0 - s) * v)
    local q = f32(f32(1.0 - f32(s * f)) * v)
    local t = f32(f32(1.0 - f32(f32(1.0 - f) * s)) * v)
    if not (i >= 0 and i <= 5) then return keep end
    local T = { [0] = { v, t, p }, { q, v, p }, { p, v, t }, { p, q, v }, { t, p, v }, { v, p, q } }
    return T[i]
end
function S.swatchRGB(db, p) for _ in next, NOJIT do end return { band(db:attr(p, "RED"), 0xFF), band(db:attr(p, "GREEN"), 0xFF), band(db:attr(p, "BLUE"), 0xFF) } end
S.K255 = 0.003921568859368563
function S.swatchHue(db, p) for _ in next, NOJIT do end
    if p == nil then return 0 end
    local c = S.swatchRGB(db, p)
    return S.hsvFromRgb(f32(c[1] * S.K255), f32(c[2] * S.K255), f32(c[3] * S.K255))[1]
end
end
