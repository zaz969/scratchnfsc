--@name NFSC FE screens (d: visuals, tint, dual scroller, car / radio lists)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part d (JS lines 1699-2044): FeCustomizeVisuals 0x85A4C0,
-- FeVisualWindowTint 0x8668A0, the dual icon-scroller screen 0x5BD100 / 0x5BD320, the page's car list (PORT_EXCEPTIONS
-- 24) and radio (PORT_EXCEPTIONS 25), the FeCustomizeParts sub option. The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, lshift, arshift = bit.band, bit.bor, bit.bnot, bit.lshift, bit.arshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local playScript, hide, textObj, labelObj = S.playScript, S.hide, S.textObj, S.labelObj
local HALF = S.HALF
local function half(n) for _ in next, NOJIT do end return trunc(n / 2) end
local IS, IO, PO = S.IconScrollerScreen, S.IconOption, S.PartOption

-- shared small rules (JS lines 2536-2537, 3451-3456)
local AS_REGION = { [0x48] = 0, [0x4A] = 1, [0x4F] = 2, [0x54] = 3, [0x4E] = 4, [0x30] = 5, [0x4D] = 6, [0x4C] = 7, [0x2F] = 8 }
function S.asRegion(slot) for _ in next, NOJIT do end return AS_REGION[slot] or 0x15 end
function S.H_ticks(h) for _ in next, NOJIT do end return h.ticks end                  -- [0xA99C60]
S.PARTS_ATTRIB = { f1EBFB651 = 1.0 }
function S.onlineOK(db, p) for _ in next, NOJIT do end return db:attr(p, "ONLINE") ~= 3 and u32(db:attr(p, "GROUPLANGUAGEHASH")) ~= 0xFE7FED72 end

-- FeCustomizeVisuals 0x85A4C0; [0xBBAAC0] = it
local FCV = S.class(IS)
S.FeCustomizeVisuals = FCV
function FCV.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FCV), host, a, 2, 0x20, 20.0, 4)
    host.visuals = self
    if not truthy(host:g5792A0(0)) and not truthy(host.g_bbaaa5) then host.E:send(0x56C64BEC, nil, self.fpkg, FE.T_PKG, 0xFF) end
    self:title(0x45D1525E)
    for _, e in ipairs({ { 0x5C4CB872, 0 }, { 0xB6F7A53A, 2 }, { 0x526C53B9, 1 }, { 0x2EF1F9AB, 3 }, { 0x1A72EC32, 4 } }) do for _ in next, NOJIT do end
        self:addOption(IO.new(e[1], e[2], 1, 0))
    end
    self:vf1C()
    self:vfC(host.index:get(self.name))
    self:vf20()
    return self
end

-- FeVisualWindowTint 0x8668A0; [0xBBAAD4] = it
local FWT = S.class(IS)
S.FeVisualWindowTint = FWT
function FWT.new(host, a) for _ in next, NOJIT do end
    local self = IS.init(setmetatable({}, FWT), host, a, 2, 0x6A, -8.0, 4)
    host.tint = self
    self:build()
    return self
end
local function sbyte(v) for _ in next, NOJIT do end return arshift(lshift(v, 24), 24) end
-- 0x860300
function FWT:build() for _ in next, NOJIT do end
    local H = self.host
    local Ss = H.session
    local db = Ss.db
    if not truthy(H:g5792A0(0)) and not truthy(H.g_bbaaa5) then local o = findObj(self.fpkg, 0xC35E41CF); if o then hide(o) end end
    local ct, L = Ss:carType(), {}
    local p = db:find(ct, 0x66)
    while p ~= nil do for _ in next, NOJIT do end
        local listed = db:attr(p, "A_03B83203") == 1 or (sbyte(db:attr(p, "A_2850A03B")) <= 0 and db:attr(p, "CARBONFIBRE") ~= 1)
        if listed and S.onlineOK(db, p) then L[#L + 1] = S.SelectablePart.new(H, p, 0x66) end
        p = db:find(ct, 0x66, 0, p)
    end
    local it = Ss:itemOfSlot(0x66)
    local cur
    if it then cur = it:vf18() else cur = Ss:installedName(Ss.working, 0x66) end
    local ix = -1
    for i, sp in ipairs(L) do for _ in next, NOJIT do end
        self:addOption(PO.new(sp:vf18(), 0, sp, 1, 0, 1))
        if ix == -1 and cur == sp:vf18() then ix = i - 1 end
    end
    if ix == -1 then ix = 0 end
    self:vf1C()
    self:vfC(ix)
    self.sc:refresh()
    self:vf20()
end
function FWT:destroy() for _ in next, NOJIT do end self.host.tint = nil; IS.destroy(self) end   -- 0x866930 -> 0x85B510

-- ------------------------------------------------------------------ dual icon-scroller screen 0x5BD100 / 0x5BD320
local DS = S.class(IS)
S.DualScrollerScreen = DS
function DS.init(self, host, a, param) for _ in next, NOJIT do end
    IS.init(self, host, a, 2, 0, 5.0, 0)
    self.sub = S.Scroller.new(self, self.fpkg, "SUB_OPTION_MASTER", "SUB_OPTION_", "SUB_ICON_SCROLL_REGION", 2, 0, 4)
    self.records = {}
    self.build = { cat = nil, list = nil, count = 0, index = -1 }
    self.bSp = 0; self.bCount = 0; self.bCursor = 0
    self.selected = nil
    self.param = band(param, 0xFF)
    self.sc.flags = 0x60; self.sc.spacing = 20.0; self.sc.visible = 4; self.sc:setup()
    self.sub.flags = 0x6A; self.sub.spacing = -8.0; self.sub:setup()
    return self
end
local DS_SND = { 0xAAD55216, 0x48122792, 0x0D3FB220, 0x480DF13F, 0x4AC5E165, 0x637F39CF, 0xB56D1ABC, 0xB205316C, 0xB568E469, 0xB5A4BDB3 }
-- vf8 0x577560 (FE sound)
function DS:vf8sound(msg, i) for _ in next, NOJIT do end
    msg = u32(msg)
    if not has(DS_SND, msg) then return i end
    if self.sc.fE4 ~= 0 then return i end
    if self.sub.fE4 ~= 0 then return i end
    return 0x10
end
-- 0x5774F0(cat, &n)
function DS:startList(cat, n) for _ in next, NOJIT do end
    if n == 0 then return end
    self.sub.visible = n - 1
    self.bSp = 0; self.bCount = 0; self.bCursor = 0
    self.build.list = {}; self.build.cat = cat; self.build.count = n
end
-- 0x588430(op)
function DS:addSub(op) for _ in next, NOJIT do end
    local Us, H = self.sub, self.host
    if not op then return nil end
    op.host = H
    if op.kind == 4 then
        if op:bind(H, self.fpkg, Us.prefix, self.bSp + 1) == 0 then Us.visible = Us.visible - 1; return nil end
        self.bSp = self.bSp + 1
    else
        if #self.build.list == 0 then for _ = 1, half(Us.visible) do for _ in next, NOJIT do end self:addSub(S.Spacer.new(0, 4, 0, 0)) end end
        Us.kind = op.kind
        if op:bind(H, self.fpkg, Us.prefix, self.bCount - half(Us.visible) + 1, Us.flags) == 0 then return nil end
    end
    local vert = band(Us.flags, 2) ~= 0
    local sz = vert and op.h or op.w
    if self.bCount > 0 then self.bCursor = f32(f32(sz * HALF) + self.bCursor) end
    if vert then op.y = self.bCursor else op.x = self.bCursor end
    self.bCursor = f32(sz * HALF + Us.spacing + self.bCursor)
    self.build.list[#self.build.list + 1] = op; self.bCount = self.bCount + 1
    return op
end
-- 0x5A4DF0
function DS:closeList() for _ in next, NOJIT do end
    for _ = 1, half(self.sub.visible) do for _ in next, NOJIT do end self:addSub(S.Spacer.new(0, 4, 0, 0)) end
    local B = self.build
    B.index = 0
    self.records[#self.records + 1] = { cat = B.cat, list = B.list, count = B.count, index = B.index }
end
-- 0x593490(&i)
function DS:selectSub(i) for _ in next, NOJIT do end
    local B = self.build
    B.index = i
    for _, r in ipairs(self.records) do for _ in next, NOJIT do end if r.cat == B.cat then r.index = i; break end end
end
-- 0x5C6400(cat, hide)
function DS:showCat(cat, hd) for _ in next, NOJIT do end
    if not cat then return end
    local Us, B = self.sub, self.build
    local old = B.cat
    local ix = (old ~= cat and Us.cur) and Us:indexOf(Us.cur) or B.index
    if truthy(hd) and B.list then for _, o in ipairs(B.list) do for _ in next, NOJIT do end o:vf2C() end end
    B.list = nil
    for _, r in ipairs(self.records) do for _ in next, NOJIT do end
        if r.cat == cat then B.cat = r.cat; B.list = r.list; B.count = r.count; B.index = r.index end
        if r.cat == old then r.index = ix end
    end
    if B.list then if old == cat then B.index = ix end; Us:install(B.list, B.count, B.index)
    else Us:install(nil, 0, 0) end
end
function DS:vfC(n) for _ in next, NOJIT do end self.sc:selectIndex(n); self:subReset() end     -- 0x5C6560
function DS:vf1C() for _ in next, NOJIT do end IS.vf1C(self); self:subReset() end                -- 0x5C65C0
function DS:subReset() for _ in next, NOJIT do end
    local Us, c = self.sub, self.sc.cur
    Us.fE1 = 1; Us.fE2 = 0; Us.fD8 = 0
    if c then for _, r in ipairs(self.records) do for _ in next, NOJIT do end if r.cat == c then self:showCat(c, 1); break end end end
end
-- vf20 0x5A4EE0
function DS:vf20() for _ in next, NOJIT do end
    IS.vf20(self)
    local Us, P = self.sub, self.fpkg
    local function set(h, id) for _ in next, NOJIT do end local o = findObj(P, h); if o then playScript(o, id) end end
    if Us.count <= Us.spacers then set(0x9D3062B4, 0x16A259); return end
    set(0x9D3062B4, 0x1CA7C0)
    local vert = band(Us.flags, 2) ~= 0
    local first = Us.cur ~= nil and Us.cur == Us:firstReal()
    local last = Us.cur ~= nil and Us.cur == Us:lastReal()
    set(vert and 0x0DAEDBDC or 0xD1CDA594, first and 0xFB12D252 or 0x6EBBFB68)
    set(vert and 0xF53D4E1E or 0x9345E4A7, last and 0xFB12D252 or 0x6EBBFB68)
end
-- vf4 0x5CA730: messages go to the main or the sub scroller by their axes
function DS:vf4(msg, obj, ctl, p4) for _ in next, NOJIT do end
    msg = u32(msg)
    local M, Us, H = self.sc, self.sub, self.host
    local mh, uv = band(M.flags, 2) == 0, band(Us.flags, 2) ~= 0
    local function both() for _ in next, NOJIT do end return mh and M.fE5 ~= 0 and uv and Us.fE5 ~= 0 end
    local function swap() for _ in next, NOJIT do end return not mh and M.fE5 ~= 0 and not uv and Us.fE5 ~= 0 end
    local function isFirst(X) for _ in next, NOJIT do end return X.cur ~= nil and X.cur == X:firstReal() end
    local function isLast(X) for _ in next, NOJIT do end return X.cur ~= nil and X.cur == X:lastReal() end
    local base = true
    if msg == 0x9120409E or msg == 0xB5971BF1 then
        if both() and ((msg == 0x9120409E and isFirst(M)) or (msg ~= 0x9120409E and isLast(M))) then return end
    elseif msg == 0x0C407210 or msg == 0x406415E3 then
        if #Us.list - Us.visible > 0 and Us.fE5 ~= 0 then base = false end
    end
    if base then IS.vf4(self, msg, obj, ctl, p4) end
    local function mainIndex() for _ in next, NOJIT do end return M.cur and M:indexOf(M.cur) or 0 end
    if msg == 0x911AB364 then Us.fE5 = 0; H.index:set(self.name, M.cur and M:indexOf(M.cur) or 0)
    elseif msg == 0x5B481ED5 then Us.fE0 = 1; Us:vf8(msg, obj, ctl, p4)
    elseif msg == 0x0C407210 then
        if Us.fE5 == 0 then return end
        self.selected = Us.cur
        if Us.cur and obj == Us.cur.obj then H.index:set(self.name, mainIndex()); Us:vf8(0x0C407210, obj, ctl, p4) end
    elseif msg == 0x406415E3 then
        if Us.fE5 == 0 then return end
        self.selected = Us.cur
        if Us.cur then H.index:set(self.name, mainIndex()); Us:vf8(0x0C407210, Us.cur.obj, ctl, p4) end
    elseif msg == 0x72619778 or msg == 0x911C0A4B then
        local up = msg == 0x72619778
        if both() then
            local atEnd
            if up then atEnd = isFirst(Us) else atEnd = isLast(Us) end
            if not atEnd then Us:step(up and -1 or 1); Us:vf8(msg, obj, ctl, p4) end
        elseif swap() then self:showCat(M.cur, 1); Us:vf8(0x5B481ED5, obj, ctl, p4) end
        self:vf20()
    elseif msg == 0x9120409E or msg == 0xB5971BF1 then
        if both() then
            if self.param == 0 and self.build.index >= 0 then Us:setCurrent(Us:optAt(self.build.index)); Us:vf8(msg, obj, ctl, p4) end
            self:showCat(M.cur, 1); Us:vf8(0x5B481ED5, obj, ctl, p4)
        elseif swap() then Us:step(msg == 0x9120409E and -1 or 1); Us:vf8(msg, obj, ctl, p4) end
        self:vf20()
    elseif msg == 0xC98356BA then if Us.count > Us.spacers then Us:vf4() end end
end

-- ---------------------------------------------------------------- car selection (PORT_EXCEPTIONS 24; the JS's notes)
local function hideIcons(pkg, n) for _ in next, NOJIT do end
    for _, q in ipairs({ "Locked_Fabricator_New_Icon_" .. n, "Check_Mark_" .. n }) do for _ in next, NOJIT do end
        local o = findObj(pkg, fhash(q))
        if o and o.type == 1 and band(o.flags, 1) == 0 then o.flags = u32(bor(o.flags, 0x2400001)) end
    end
end
local MOVE_MSGS = { 0x72619778, 0x5B481ED5, 0x911C0A4B, 0x9120409E, 0xB5971BF1 }
local CO = S.class(IO)
S.CarOption = CO
function CO.new(label, index) for _ in next, NOJIT do end local self = IO.init(setmetatable({}, CO), 0, index, 1, 0); self.label = label; return self end
function CO:bind(host, pkg, prefix, n, flags) for _ in next, NOJIT do end hideIcons(pkg, n); return IO.bind(self, host, pkg, prefix, n, flags) end
function CO:vf8(pkg, msg) for _ in next, NOJIT do end
    msg = u32(msg)
    if msg == 0x0C407210 or msg == 0x406415E3 then local C = self.host.ctx.cars; if C then C.choose(self.id) end; return end
    if has(MOVE_MSGS, msg) then textObj(pkg, 0x3A0F4BE4, ""); labelObj(pkg, 0x666D40DF, 0x3FC32947) end
end
local CSS = S.class(DS)
S.CarSelectScreen = CSS
function CSS.new(host, a) for _ in next, NOJIT do end
    local self = DS.init(setmetatable({}, CSS), host, a, 0)
    host.carSelectScreen = self
    local C = host.ctx.cars
    local list = C and C.list() or {}
    local o = findObj(self.fpkg, 0xC35E41CF)
    if o then hide(o) end
    self:title(0x55D3BF99)
    local PAGE = 50
    local cur = C and math.max(0, C.current()) or 0
    local k, p0 = 0, 0
    while p0 < #list do for _ in next, NOJIT do end
        local op = IO.new(0, k, 1, 0)
        op.label = "CARS " .. (p0 + 1) .. "-" .. math.min(p0 + PAGE, #list)
        local cat = self:addOption(op)
        self:startList(cat, 3)
        for i = p0, math.min(p0 + PAGE, #list) - 1 do for _ in next, NOJIT do end self:addSub(CO.new(list[i + 1], i)) end
        self:closeList()
        self:selectSub((cur >= p0 and cur < p0 + PAGE) and cur - p0 or 0)
        p0 = p0 + PAGE; k = k + 1
    end
    self:vf1C(); self:vf10(math.floor(cur / PAGE))
    self.host.E:send(bhash("NORMAL_HELP"), nil, self.fpkg, FE.T_PKG, 0xFF)
    self:vf20()
    if self.sub.cur then self.sub.cur:vf8(self.fpkg, 0x5B481ED5, 0, 0, 0) end
    return self
end
function CSS:destroy() for _ in next, NOJIT do end if self.host.carSelectScreen == self then self.host.carSelectScreen = nil end; DS.destroy(self) end

-- ---------------------------------------------------------------- the radio (PORT_EXCEPTIONS 25; the JS's notes)
local RO = S.class(IO)
S.RadioOption = RO
function RO.new(screen, kind, index) for _ in next, NOJIT do end
    local self = IO.init(setmetatable({}, RO), 0, index, 1, 0)
    self.screen = screen; self.rkind = kind; self.label = screen:labelOf(kind, index)
    return self
end
function RO:bind(host, pkg, prefix, n, flags) for _ in next, NOJIT do end hideIcons(pkg, n); return IO.bind(self, host, pkg, prefix, n, flags) end
function RO:vf8(pkg, msg) for _ in next, NOJIT do end
    msg = u32(msg)
    local R = self.host.ctx.radio
    if (msg == 0x0C407210 or msg == 0x406415E3) and R then
        if self.rkind == "toggle" then R.toggle()
        elseif self.rkind == "shuffle" then R.shuffle()
        elseif self.rkind == "next" then R.next()
        else R.play(self.id) end
        self.screen:refresh()
        return
    end
    if has(MOVE_MSGS, msg) then textObj(pkg, 0x3A0F4BE4, ""); labelObj(pkg, 0x666D40DF, self.rkind == "song" and 0xCE08C1EC or 0x3FC32947) end
end
local RS = S.class(DS)
S.RadioScreen = RS
function RS.new(host, a) for _ in next, NOJIT do end
    local self = DS.init(setmetatable({}, RS), host, a, 0)
    host.radioScreen = self
    local R = host.ctx.radio
    local songs = R and R.songs() or {}
    local o = findObj(self.fpkg, 0xC35E41CF)
    if o then hide(o) end
    self:title(0xAFF76EA3)
    local cat = self:addOption(IO.new(0xAFF76EA3, 0, 1, 0))
    self:startList(cat, 3)
    for _, k in ipairs({ "toggle", "shuffle", "next" }) do for _ in next, NOJIT do end self:addSub(RO.new(self, k, -1)) end
    for i = 1, #songs do for _ in next, NOJIT do end self:addSub(RO.new(self, "song", i - 1)) end
    self:closeList()
    local st = R and R.state() or nil
    self:selectSub((st and st.mode == "song" and st.song >= 0) and 3 + st.song or 0)
    self:vf1C(); self:vf10(0)
    self.host.E:send(bhash("NORMAL_HELP"), nil, self.fpkg, FE.T_PKG, 0xFF)
    self:vf20()
    if self.sub.cur then self.sub.cur:vf8(self.fpkg, 0x5B481ED5, 0, 0, 0) end
    return self
end
function RS:labelOf(kind, i) for _ in next, NOJIT do end
    local H = self.host
    local R = H.ctx.radio
    local st = R and R.state() or { on = false, mode = "shuffle", song = -1 }
    if kind == "toggle" then return H:str(0xAFF76EA3) .. ": " .. H:str(st.on and 0x417B2604 or 0x606FBFCD) end
    if kind == "shuffle" then return ((st.on and st.mode == "shuffle") and "> " or "") .. H:str(0x849C2A98) end
    if kind == "next" then return H:str(0xE00F145A) end
    local s = R.songs()[i + 1]
    return ((st.on and st.song == i) and "> " or "") .. s.title .. " - " .. s.artist
end
function RS:refresh() for _ in next, NOJIT do end
    for _, r in ipairs(self.records) do for _ in next, NOJIT do end
        for _, o in ipairs(r.list) do for _ in next, NOJIT do end
            if getmetatable(o) == RO then o.label = self:labelOf(o.rkind, o.id); if o.obj then o:vf10() end end
        end
    end
end
function RS:destroy() for _ in next, NOJIT do end if self.host.radioScreen == self then self.host.radioScreen = nil end; DS.destroy(self) end

-- FeCustomizeParts sub option (0x5871B0 with vtable 0x9F7884): the part option plus +0xB0 (Autosculpt list)
local PSO = S.class(PO)
S.PartsSubOption = PSO
function PSO.new(nameHash, id, part, b) for _ in next, NOJIT do end
    local self = PO.new(nameHash, id, part, 1, 0, 0)
    setmetatable(self, PSO)
    self.bB0 = truthy(b) and 1 or 0; self.newFlag = 0
    return self
end
-- vf8 0x85F700
function PSO:vf8(pkg, msg, obj, ctl, p4) for _ in next, NOJIT do end
    PO.vf8(self, pkg, msg, obj, ctl, p4)
    msg = u32(msg)
    if msg ~= 0x5B481ED5 and msg ~= 0x72619778 and msg ~= 0x911C0A4B then return end
    local H = self.host
    local Ss, scr = H.session, H.parts
    if H.ec then if truthy(H.ec:subNotice(scr, self.part:vf54(), pkg)) then return end
    elseif self.part:vf54() == 0x2F then
        local it = Ss:itemOfSlot(0x4A)
        local n
        if it then n = it:vf18() else n = Ss:installedName(Ss.saved, 0x4A) end
        if n == 0x28C09CCB or n == 0 then scr:notice(1, pkg); return end
    end
    scr:notice(0, pkg)
    if self.bB0 ~= 0 then
        Ss.sculptLive = 0
        self.part:vf10(1)
        if not truthy(self.part:vf6C()) then scr.region = S.asRegion(self.part:vf54()) end
        local hl = H.highlight
        local on = self.id == 0x4E and 1 or 0
        hl.b74db0 = on; hl.a7a020 = 4; hl.b74db4 = 0; hl.b74db1 = on
    else self.part:vf10(1) end
    scr:helpLabels(); scr:help()
end
end
