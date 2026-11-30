--@name NFSC FE screens (g: performance, widget list)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part g (JS lines 2958-3288): the performance package item 0x852CB0,
-- FeCustomizePerformance 0x866640 and the widget menu's row group 0x587280 / widget 0x587340 / option list 0x5B2460
-- (SPEC.md 25.18-25.19). The JS's comments cite every rule.
-- Widget lists are 1-based Lua lists; indices passed around (current, first shown, targets) are the JS's 0-based ones.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, rshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.rshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local hide, textObj, labelObj, topLeft, setPos, scriptTo = S.hide, S.textObj, S.labelObj, S.topLeft, S.setPos, S.scriptTo
local DS, IO, PO = S.DualScrollerScreen, S.IconOption, S.PartOption

local function posToCode(p) for _ in next, NOJIT do end if p == 0 then return 1 elseif p == 1 then return 0 end return 2 end
local function codeToPos(c) for _ in next, NOJIT do end if c == 0 then return 1 elseif c == 1 then return 0 end return 2 end   -- 0x842C60 / 0x852B80
S.posToCode, S.codeToPos = posToCode, codeToPos
local function decode(c) for _ in next, NOJIT do end return { codeToPos(band(c, 3)), codeToPos(band(rshift(c, 2), 3)), codeToPos(band(rshift(c, 4), 3)) } end
-- performance package item (ctor 0x852CB0(level, type, p0, p1, p2), vtable 0x9F9D90)
local PP = S.class()
S.PerfPart = PP
function PP.new(host, level, ty, p0, p1, p2) for _ in next, NOJIT do end
    local self = setmetatable({ host = host, name = 0x881F8EFA, level = U.toi32(level), type = U.toi32(ty) }, PP)
    self.code = bor(posToCode(p0), lshift(posToCode(p1), 2), lshift(posToCode(p2), 4))
    return self
end
function PP:positions() for _ in next, NOJIT do end return decode(self.code) end
function PP:vf04() for _ in next, NOJIT do end return self.type + 0x198 end            -- 0x8428E0
function PP:vf08() for _ in next, NOJIT do end local p = self:positions(); return PP.new(self.host, self.level, self.type, p[1], p[2], p[3]) end   -- 0x852D70
function PP:vf0C(rec) for _ in next, NOJIT do end if rec then rec:setPerf(self.type, { self.level, self.code }) end return 1 end   -- 0x8428F0 -> 0x4C4760
function PP:vf10(b) for _ in next, NOJIT do end self.host.session:previewPerf(self, b) end   -- 0x842930 -> 0x83F410
function PP:vf14() for _ in next, NOJIT do end end
function PP:vf18() for _ in next, NOJIT do end local k = self:stage(); if k == 0 then return 0xD9D6B954 end return bhash("CUST_PERF_STAGE_" .. k) end   -- 0x852D90
function PP:stage() for _ in next, NOJIT do end                                        -- 0x842960
    local Ss, L = self.host.session, self.level
    if L == 0 then return 0 end
    local mx = Ss:perfMax(self.type)
    if mx == 1 then if Ss:tier() == 3 then return L + 2 end return L end
    if mx == 2 and Ss:tier() == 3 then return L + 1 end
    return L
end
function PP:vf1C() for _ in next, NOJIT do end return 0 end
function PP:vf20() for _ in next, NOJIT do end return truthy(self:vf34()) and 0xCF2CF131 or 0xB2C0C972 end   -- 0x852C90
function PP:vf24() for _ in next, NOJIT do end notPorted("0x842A10 (var 0xFAC: cart item description)") end
function PP:vf28() for _ in next, NOJIT do end return self:vf18() end
function PP:vf2C() for _ in next, NOJIT do end local H = self.host; if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then return 0 end; notPorted("0x842A50 career price (0x4B1360)") end
function PP:vf30() for _ in next, NOJIT do end return 1 end
function PP:vf34() for _ in next, NOJIT do end return self.level == 0 and 1 or 0 end   -- 0x842B40
function PP:vf38() for _ in next, NOJIT do end return 0 end
function PP:vf3C() for _ in next, NOJIT do end end
function PP:vf40() for _ in next, NOJIT do end return 1 end
function PP:vf44(rec) for _ in next, NOJIT do end return rec:ownsPerf(self.type, self.level) end
function PP:vf48(rec) for _ in next, NOJIT do end return rec:perfPair(self.type)[1] == self.level end
function PP:vf50() for _ in next, NOJIT do end return nil end
function PP:vf54() for _ in next, NOJIT do end return 0x6A end
function PP:vf5C() for _ in next, NOJIT do end notPorted("0x842C40 -> 0x49EDE0") end

-- FeCustomizePerformance (ctor 0x866640, vtable 0x9FB6F4); [0xBBAAC8] = it; bars ACCELERATION / TOPSPEED / HANDLING
local FCPf = S.class(DS)
S.FeCustomizePerformance = FCPf
function FCPf.new(host, a) for _ in next, NOJIT do end
    local self = DS.init(setmetatable({}, FCPf), host, a, 0)
    self.bars = { S.PerfBar.new(), S.PerfBar.new(), S.PerfBar.new() }
    host.perf = self
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then local o = findObj(self.fpkg, 0xC35E41CF); if o then hide(o) end end
    textObj(self.fpkg, fhash("TIER_NUM_GROUP"), S.istr(host.session:tier()))
    self.bars[1]:setup(self.fpkg, "ACCELERATION", 0, 1.0, 0, 0, 0, -5.0)
    self.bars[2]:setup(self.fpkg, "TOPSPEED", 0, 1.0, 0, 0, 0, -5.0)
    self.bars[3]:setup(self.fpkg, "HANDLING", 0, 1.0, 0, 0, 0, -5.0)
    self:buildCategories()
    local r = host.session:ratings() or { 0, 0, 0 }      -- {top speed, handling, acceleration}
    self.bars[1]:clampV2(r[3]); self.bars[2]:clampV2(r[1]); self.bars[3]:clampV2(r[2])
    self:vf20()
    return self
end
-- 0x85FF10
function FCPf:buildCategories() for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    self:title(0x24BDCB89)
    for _, e in ipairs({ { 0x8861EA53, 4 }, { 0x151F9327, 3 }, { 0xE2E0B9D4, 2 }, { 0x3EB1C0F1, 6 }, { 0x14B2C044, 0 }, { 0x81A78F95, 1 } }) do for _ in next, NOJIT do end self:category(e[1], e[2]) end
    self:category(Ss:var7020() ~= 0 and 0xA6DD3128 or 0x14B95469, 5)
    self:vf1C()
    self:vfC(H.index:get(self.name))
    self:vf20()
end
-- 0x85A8F0(name, type)
function FCPf:category(name, ty) for _ in next, NOJIT do end
    local cat = self:addOption(IO.new(name, ty, 1, 0))
    local Ss = self.host.session
    self:startList(cat, 3)
    local anyNew = 0
    for _, p in ipairs(self:partList(ty)) do for _ in next, NOJIT do end
        self:addSub(PO.new(p:vf18(), p.type, p, 1, 0, 1))
        if not truthy(anyNew) then anyNew = p:vf38() end
    end
    if truthy(anyNew) and cat then cat.newFlag = 1 end
    self:closeList()
    self:selectSub(Ss.working:perfPair(ty)[1])
end
-- 0x852DB0(type, &list)
function FCPf:partList(ty) for _ in next, NOJIT do end
    local H = self.host
    local Ss, out = H.session, {}
    local n = Ss:perfMax(ty) * 1
    local w, s = Ss.working:perfPair(ty), Ss.saved:perfPair(ty)
    for L = 0, n do for _ in next, NOJIT do end
        local p
        if w[1] == L then p = decode(w[2]) elseif s[1] == L then p = decode(s[2]) else p = { 1, 1, 1 } end
        out[#out + 1] = PP.new(H, L, ty, p[1], p[2], p[3])
    end
    return out
end
-- vf20 0x850D00
function FCPf:vf20() for _ in next, NOJIT do end
    DS.vf20(self)
    local r = self.host.session:ratings()
    if not r then return end
    self.bars[1]:setValue(r[3]); self.bars[1]:draw()
    self.bars[2]:setValue(r[1]); self.bars[2]:draw()
    self.bars[3]:setValue(r[2]); self.bars[3]:draw()
end
function FCPf:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end DS.vf4(self, msg, obj, ctl, p4); if u32(msg) == 0x0C407210 then self.sub:refresh() end end   -- 0x840540
function FCPf:destroy() for _ in next, NOJIT do end self.host.perf = nil; DS.destroy(self) end

-- ================================================================== widget menu (SPEC 25.19)
-- row group 0x587280(obj) (vtable 0x9D13F8)
local WG = S.class()
S.WidgetGroup = WG
function WG.new(obj) for _ in next, NOJIT do end return setmetatable({ obj = obj, scripts = nil }, WG) end
-- vf04 0x59A360(widget, current, cursor)
function WG:draw(w, cur, cursor) for _ in next, NOJIT do end
    local o, Sc = self.obj, self.scripts
    if not w then if o then o.flags = u32(bor(o.flags, 0x2400001)) end; return end
    if o then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) end
    if truthy(w.b15) or not truthy(w.enabled) then if o then scriptTo(o, Sc.grey) end; return end
    if cur then
        if not cursor then if o then scriptTo(o, Sc.highlight) end; return end
        if o then local q = topLeft(o); if q then setPos(cursor, q[1], q[2]) end end
        return
    end
    if not o then return end
    if o.cur and o.cur == o:script(Sc.highlight) then scriptTo(o, Sc.unhighlight); if o.cur then o.cur.time = 0 end
    else scriptTo(o, Sc.init) end
end
-- widget 0x587340(a, id) (vtable 0x9D13E8)
local WD = S.class()
S.Widget = WD
function WD.init(self, host, a, id) for _ in next, NOJIT do end self.host = host; self.a = a; self.id = id; self.enabled = 1; self.b15 = 0; return self end
function WD.new(...) for _ in next, NOJIT do end return WD.init(setmetatable({}, WD), ...) end
function WD:vf04() for _ in next, NOJIT do end return 0 end
function WD:vf08(msg) for _ in next, NOJIT do end local i = S.buttonIndex(msg); if i ~= 0xF then self.host.root:optionSelected(self.id, i) end end   -- 0x5927A0
function WD:vf0C() for _ in next, NOJIT do end end

-- option list 0x5B2460(pkg, cols, rows, focus, b, wrap)
local WL = S.class()
S.WidgetList = WL
function WL.init(self, screen, cols, rows, focus, b, wrap) for _ in next, NOJIT do end
    self.screen = screen; self.host = screen.host
    local P = screen.fpkg
    self.pkg = P
    self.dirty = 0; self.groups = {}; self.widgets = {}; self.cur = nil; self.scroll = 0
    self.cols0 = cols; self.cols = cols; self.rows = rows; self.labelHash = 0
    self.sb = S.ScrollBar.new(self.host, P, "scrollbar", 1, 1, 0)
    self.focus = truthy(focus) and 1 or 0
    self.scripts = { grey = fhash("GREY"), init = fhash("INIT"), highlight = fhash("HIGHLIGHT"), unhighlight = fhash("UNHIGHLIGHT") }
    self.selMsg = 0x0C407210; self.fA8 = 1; self.fA9 = 0; self.fAA = truthy(b) and 1 or 0; self.wrap = truthy(wrap) and 1 or 0
    self.cursor = findObj(P, 0xB1142291) or findObj(P, 0xBB49AC5E)
    return self
end
function WL.new(...) for _ in next, NOJIT do end return WL.init(setmetatable({}, WL), ...) end
function WL:count() for _ in next, NOJIT do end return #self.widgets end
function WL:curIdx() for _ in next, NOJIT do end if self.cur then return idx(self.widgets, self.cur) end return #self.widgets - 1 end
function WL:at(i) for _ in next, NOJIT do end if i >= 0 and i < #self.widgets then return self.widgets[i + 1] end return nil end   -- 0x587410
function WL:clear() for _ in next, NOJIT do end self.widgets = {}; self.cur = nil; self.scroll = 0; self.cols0 = self.cols end    -- 0x592B50
function WL:addGroup(g) for _ in next, NOJIT do end g.scripts = self.scripts; self.groups[#self.groups + 1] = g end            -- 0x587370
function WL:addWidget(w) for _ in next, NOJIT do end if not w then notPorted("0x5873A0 with a null widget") end; self.widgets[#self.widgets + 1] = w end   -- 0x5873A0
-- 0x5A3850(w, first)
function WL:setCur(w, first) for _ in next, NOJIT do end
    if not truthy(w.enabled) then return end
    self.scroll = first
    local changed = self.cur ~= w
    self.cur = w
    if self.focus ~= 0 then
        local k = idx(self.widgets, w) - self.scroll
        local g = (k >= 0 and k < #self.groups) and self.groups[k + 1] or nil
        if g and g.obj then self.pkg:setFocus(g.obj, true, 1) end
    end
    if changed then self.host.root:active():vf70(w.id); self:vf08() end
end
-- 0x5927D0: each row shows the widget at first + row
function WL:refresh() for _ in next, NOJIT do end
    for i, g in ipairs(self.groups) do for _ in next, NOJIT do end
        local w = self:at(self.scroll + i - 1)
        g:draw(w, self.cur == w, self.fAA ~= 0 and self.cursor or nil)
    end
end
-- 0x5BCAE0
function WL:sbUpdate() for _ in next, NOJIT do end
    local c, n = self.cols, self:count()
    self.sb:update(self.rows, trunc((n - 1) / c) + 1, trunc(self.scroll / c) + 1, trunc(self:curIdx() / c) + 1)
end
function WL:vf08() for _ in next, NOJIT do end self:refresh(); if self.cur then labelObj(self.pkg, self.labelHash, self.cur.id) end end   -- 0x5A3A30
-- 0x5769C0(target, first)
function WL:scrollFor(t, s) for _ in next, NOJIT do end
    local c, r = self.cols, self.rows
    if self.fA9 == 0 then
        if t < s then return trunc(t / c) * c end
        if t >= r * c + s then return (trunc(t / c) - r + 1) * c end
        return s
    end
    if t < s and s > 0 then return t end
    if t >= c + s and t < self:count() then return t - c + 1 end
    return s
end
-- 0x5929A0(&t, &s, d): returns t, s or nil
function WL:vtarget(t, s, d) for _ in next, NOJIT do end
    local c, r, n = self.cols, self.rows, self:count()
    while true do for _ in next, NOJIT do end
        if d == -1 then
            if t < c then return nil end
            t = t - c
            if self.focus == 0 then if t >= (r - 1) * c and t < r * c then t = t - (r - 1) * c end; s = s - c
            elseif t < self.scroll then s = s - c end
        elseif d == 1 then
            if t >= n - c then return nil end
            t = t + c
            if self.focus == 0 then if t >= c and t < 2 * c then t = (r - 1) * c + t end; s = s + c
            else
                if t >= n then notPorted("0x5929A0 focus-mode clamp past the last widget") end
                if not (#self.groups + s > t) then s = s + c end
            end
        end
        if t < 0 or t >= n or t == self:curIdx() then return nil end
        local w = self:at(t)
        if not (self.focus ~= 0 and w and not truthy(w.enabled)) then return t, s end
    end
end
-- 0x5C60D0, the mouse part
function WL:mouseRows(msg, obj) for _ in next, NOJIT do end
    local P = self.pkg
    local recs = P.mouseRecs or {}
    local function sel() for _ in next, NOJIT do end self.host:sendNamed(self.selMsg, P.name, FE.T_CLIENT, 0xFF) end
    for i = 0, #self.groups - 1 do for _ in next, NOJIT do end
        local g, w = self.groups[i + 1], self:at(self.scroll + i)
        if w and g and g.obj then
            local r
            for _, x in ipairs(recs) do for _ in next, NOJIT do end if x.obj == g.obj then r = x; break end end
            if r and band(r.state, 1) ~= 0 then
                if self.fA8 == 0 then
                    if self.cur ~= w then self:setCur(w, self.scroll) end
                    if self.selMsg ~= 0 and msg == 0xF459B307 then sel() end
                elseif msg == 0xF459B307 then
                    if self.cur ~= w then self:setCur(w, self.scroll) elseif self.selMsg ~= 0 then sel() end
                end
            end
        end
    end
    self.sb:mouse(msg, obj)
    local n = self.sb.res
    if n == 0x2711 then return end
    if n == 10000 then n = self.rows elseif n == -10000 then n = -self.rows end
    local d = n >= 0 and 1 or -1
    for _ = math.abs(n), 1, -1 do for _ in next, NOJIT do end if self.focus ~= 0 then self:page(d) else self:vstep(d) end end
end
-- 0x5C5F50(d): up / down
function WL:vstep(d) for _ in next, NOJIT do end
    if self:count() == 0 or self.rows == 1 then return end
    local i = self:curIdx()
    local t, s = self:vtarget(i, self.scroll, d)
    if t == nil then return end
    local w = (t ~= i and t >= 0 and t < self:count()) and self.widgets[t + 1] or self.cur
    if w ~= self.cur then self:setCur(w, self:scrollFor(t, s)); self:sbUpdate(); self.dirty = 1; return end
    local ns = self:scrollFor(i, self.scroll)
    if ns ~= self.scroll then self:setCur(self.cur, ns); self:refresh(); self:sbUpdate() end
end
-- 0x592870(&t, d)
function WL:htarget(t, d) for _ in next, NOJIT do end
    local c, n = self.cols, self:count()
    while true do for _ in next, NOJIT do end
        if d == -1 then
            if self.wrap == 0 and t % c == 0 then return nil end
            t = t - 1
            if self.fA9 == 0 then if (t + 1) % c == 0 then t = t + c end; if t >= n then t = n - 1 end end
        elseif d == 1 then
            if self.wrap == 0 and (t + 1) % c == 0 then return nil end
            t = t + 1
            if self.fA9 == 0 then if t % c == 0 then t = t - c end; if t >= n then t = t - t % c end end
        end
        if t < 0 or t >= n or t == self:curIdx() then return nil end
        local w = self:at(t)
        if not (w and not truthy(w.enabled)) then return t end
    end
end
-- 0x5A3920(d): left / right
function WL:hstep(d) for _ in next, NOJIT do end
    if self:count() == 0 then return end
    local i = self:curIdx()
    local t = self:htarget(i, d)
    if t == nil then return end
    local w = self.widgets[t + 1]
    if w ~= self.cur then self:setCur(w, self:scrollFor(t, self.scroll)); self.dirty = 1; return end
    local ns = self:scrollFor(i, self.scroll)
    if ns ~= self.scroll then self:setCur(self.cur, ns); self:refresh() end
end
-- 0x5BCB50(d): a page (one row) up / down
function WL:page(d) for _ in next, NOJIT do end
    if #self.groups == 0 or self:count() == 0 then return end
    local c, n = self.cols, self:count()
    local t = self.scroll
    if d == -1 then if t > 0 then t = self.rows == 1 and t - 1 or t - c end
    elseif d == 1 then
        if self.rows == 1 then if c + t < n then t = t + 1 end
        elseif trunc(t / c) < (trunc((n - 1) / c) - self.rows) + 1 then t = t + c end
    end
    if t == self.scroll then return end
    self.scroll = t
    local i = self:curIdx()
    if t <= i and i < self.rows * c + t then self:setCur(self.cur, t)
    elseif self.cursor then local s = self.cursor:script(0x16A259); if s then scriptTo(self.cursor, 0x16A259); s.time = 0 end end
    self:sbUpdate(); self:refresh()
end
-- 0x5BCC50(i, first)
function WL:select(i, s) for _ in next, NOJIT do end
    if self:count() == 0 then self:sbUpdate() end
    if i >= self:count() then return end
    if s == -1 then s = self:scrollFor(i, 0) end
    self:setCur(self:at(i), s)
    self:sbUpdate()
end
-- vf04 0x5CA560(msg, obj, ctl, p4)
function WL:vf04(msg, obj, ctl, p4) for _ in next, NOJIT do end
    msg = u32(msg)
    if self.cur then self.cur:vf08(msg, obj, ctl, p4) end
    self:mouseRows(msg, obj)
    self:sbUpdate()
    if msg == 0x72619778 then self:vstep(-1)
    elseif msg == 0x911C0A4B then self:vstep(1)
    elseif msg == 0x1301F220 then self:page(-1)
    elseif msg == 0xDB3DAEF3 then self:page(1)
    elseif msg == 0x9120409E then self:hstep(-1)
    elseif msg == 0xB5971BF1 then self:hstep(1) end
end
end
