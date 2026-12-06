--@name NFSC HUD
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_hud.js: the in-drive HUD elements on the FEng engine (SPEC.md 25.6): the element
-- base 0x5E4590, the tachometer 0x5E5CF0 (update 0x5DA340), the minimap 0x5E49E0 (free-roam parts), the nitrous gauge
-- 0x5E5760, the HUD factory 0x5E7B90 and its mask 0x5DC4B0. The JS's comments cite every rule.
-- PLACEHOLDER (TECH_DEBT 29, as in the JS): vars 0x7F2 / 0x32CC / 0x2B02 / 0xBCD and the 0x5792A0(8) / 0x7AA370
-- states of the HUD mask are passed in (0 / false until traced).

local U = require("nfsc_util.lua")
local FE = require("nfsc_fengine.lua")
local CAM = require("nfsc_camera.lua")
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, rshift = bit.band, bit.bor, bit.bnot, bit.rshift
local gI, gF, sI, sF = FE.gI, FE.gF, FE.sI, FE.sF

local M = {}

local bmemo = {}                                            -- name -> hash (pure, finite set of names)
local function bhash(s) for _ in next, NOJIT do end                                    -- 0x471050 bStringHash
    local m = bmemo[s]; if m then return m end
    local h = 0xFFFFFFFF
    for i = 1, #s do for _ in next, NOJIT do end h = u32(U.imul(h, 33) + string.byte(s, i)) end
    bmemo[s] = h
    return h
end
M.bhash = bhash
-- 0x5A0250(pkg, hash) -> 0x5F3760: object by name hash (+0x10)
local function find(pkg, name, hash) for _ in next, NOJIT do end
    local h = name == nil and u32(hash) or bhash(name)
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end if u32(o.hash) == h then return o end end
    return nil
end
-- 0x5704A0(obj, id, reset) -> 0x5F3610(script, 0)
local function play(pkg, o, id, reset) for _ in next, NOJIT do end
    if not o then return end
    local s = o:script(id)
    if not s then return end
    if s ~= o.cur then o.cur = s; pkg:rebase(o, s); s.time = 0 end
    if reset and reset ~= 0 then s.time = 0 end
end
local function isScript(o, id) for _ in next, NOJIT do end return o ~= nil and o.cur ~= nil and u32(o.cur.id) == u32(id) end   -- 0x570500
local function visible(o, v) for _ in next, NOJIT do end                               -- 0x570460
    if not o then return end
    if v then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) else o.flags = u32(bor(o.flags, 0x2400001)) end
end
local function meter(o, v, a, b, oa, ob) for _ in next, NOJIT do end                   -- 0x570790
    if not o then return end
    sF(o, 0x8C, f32((ob - oa) * f32((v - a) / (b - a)) + oa))
    o.flags = u32(bor(o.flags, 0x400000))
end
local function getColour(o) for _ in next, NOJIT do end                                -- 0x570CE0
    if not o then return { 0, 0, 0, 0 } end
    return { gI(o, 0), gI(o, 4), gI(o, 8), gI(o, 12) }
end
-- script track bases at field offset `off`, then the data
local function setProp(o, off, v, isInt) for _ in next, NOJIT do end
    for _, s in ipairs(o.scripts) do for _ in next, NOJIT do end
        for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end
            if tr.offset == off then
                local c = {}
                for i = 1, #v do for _ in next, NOJIT do end c[i] = v[i] end
                tr.base.v = c; tr.action = band(tr.action, 0x7F)
                break
            end
        end
    end
    for i = 1, #v do for _ in next, NOJIT do end if isInt then sI(o, (off + i - 1) * 4, v[i]) else sF(o, (off + i - 1) * 4, v[i]) end end
end
-- 0x570CC0 -> 0x5F35A0(c, 0): changes within +-1 per component (0x5EC680) do not flag 0x400000; then 0x5F31F0
local function setColour(o, c) for _ in next, NOJIT do end
    if not o then return end
    local cur = getColour(o)
    local same = true
    for _, i in ipairs({ 3, 2, 1, 4 }) do for _ in next, NOJIT do end if not (c[i] <= cur[i] + 1 and cur[i] - 1 <= c[i]) then same = false end end
    if not same then o.flags = u32(bor(o.flags, 0x400000)) end
    setProp(o, 0, { bit.tobit(c[1]), bit.tobit(c[2]), bit.tobit(c[3]), bit.tobit(c[4]) }, true)
end
-- 0x570C90: ARGB -> (B, G, R, A) (0x5EDED0) then 0x5F35A0
local function setColourARGB(o, argb) for _ in next, NOJIT do end setColour(o, { band(argb, 0xFF), band(rshift(argb, 8), 0xFF), band(rshift(argb, 16), 0xFF), rshift(argb, 24) }) end
-- 0x46F260: rotation matrix (1-based 16-array) -> quaternion
local function matQuat(m) for _ in next, NOJIT do end
    local t = f32(m[6] + m[1] + m[11])
    if 0 < t then
        local r = f32(math.sqrt(t + 1))
        local k = f32(0.5 / r)
        return { f32((m[7] - m[10]) * k), f32((m[9] - m[3]) * k), f32((m[2] - m[5]) * k), f32(0.5 * r) }
    end
    local i = m[1] < m[6] and 1 or 0
    if m[i * 5 + 1] < m[11] then i = 2 end
    local j = (i + 1) % 3
    local k2 = (j + 1) % 3
    local r = f32(math.sqrt(((m[i * 5 + 1] - m[j * 5 + 1]) - m[k2 * 5 + 1]) + 1))
    local q = { 0, 0, 0, 0 }
    q[i + 1] = f32(0.5 * r)
    if r ~= 0 then r = f32(0.5 / r) end
    q[4] = f32((m[k2 + j * 4 + 1] - m[j + k2 * 4 + 1]) * r)
    q[j + 1] = f32((m[i + j * 4 + 1] + m[j + i * 4 + 1]) * r)
    q[k2 + 1] = f32((m[i + k2 * 4 + 1] + m[k2 + i * 4 + 1]) * r)
    return q
end
-- 0x5705A0(obj, degrees): z rotation through the u16 sine (0x46DCD0), 0x46F260, then 0x5F3410
local function setRotation(o, deg) for _ in next, NOJIT do end
    if not o then return end
    local a = f32(deg * 0.01745329238474369)
    local function sinr(r) for _ in next, NOJIT do end return f32(CAM.sin16(trunc(r * 10430.3779296875))) end
    local c, sn = sinr(f32(a + 1.5707963705062866)), sinr(a)
    local q = matQuat({ c, sn, 0, 0, -sn, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 })
    o.flags = u32(bor(o.flags, 0x400000))
    for _, s in ipairs(o.scripts) do for _ in next, NOJIT do end
        for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end
            if tr.offset == 10 then tr.base.v = { q[1], q[2], q[3], q[4] }; tr.action = band(tr.action, 0x7F); break end
        end
    end
    for i = 1, 4 do for _ in next, NOJIT do end sF(o, 0x28 + 4 * (i - 1), q[i]) end
end
-- 0x5910E0 -> 0x591040 (String): text into the object's buffer (capacity +0x68 - 1), flags |= 0x400002; groups
-- share one buffer down their String descendants, each truncation shortening it for the later ones
local function setText(o, s) for _ in next, NOJIT do end
    if not o then return end
    local buf = { s = s }
    local function one(x) for _ in next, NOJIT do end
        local cap = bit.tobit(x.buffer or 0)
        if cap ~= 0 and u32(cap) < 0x400 and #FE.codes(buf.s) >= cap then
            local c = FE.codes(buf.s)
            local t = {}
            for i = 1, cap - 1 do for _ in next, NOJIT do end t[i] = string.char(c[i] < 256 and c[i] or 63) end
            buf.s = table.concat(t)
        end
        x.runtimeText = buf.s
        x.flags = u32(bor(x.flags, 0x400002))
    end
    if o.type == 2 then one(o); return end
    if o.type == 5 then
        local function walk(g) for _ in next, NOJIT do end for _, c in ipairs(g.children) do for _ in next, NOJIT do end if c.type == 2 then one(c) end; if c.type == 5 then walk(c) end end end
        walk(o)
    end
end
local function setTexture(o, h) for _ in next, NOJIT do end if o and u32(o.tex_hash or 0) ~= u32(h) then o.tex_hash = u32(h); o.flags = u32(bor(o.flags, 0x2400000)) end end   -- 0x571040

-- game variables from the chassis (the JS's header)
local function vars(car, opts) for _ in next, NOJIT do end
    opts = opts or {}
    local E, A = car.engine, car.E
    local units = opts.units == nil and 0 or opts.units    -- option 0x13B2
    return { speed = f32(car:speedFwd() * (units == 1 and 3.5999999046325684 or 2.236989974975586)),
        rpm = E.rpmDisp, redline = A.RED_LINE, maxRpm = A.MAX_RPM,
        gear = E.gear, shiftReq = bit.tobit(E.shiftReq or 0), shifting = E.shiftTime > 0 and 1 or 0, perfect = 0, units = units }
end
M.vars = vars

-- Element base 0x5E4590(pkg, mask, mask2)
local Element = {}
Element.__index = Element
function Element.new(pkg, mask, mask2) for _ in next, NOJIT do end return setmetatable({ pkg = pkg, mask = u32(mask), mask2 = u32(mask2), objs = {} }, Element) end
function Element:add(o) for _ in next, NOJIT do end if o then self.objs[#self.objs + 1] = o end end
-- 0x5E13D0(hash): the group's leaf descendants (groups recurse, the groups themselves not added); returns the group
function Element:addTree(nameOrHash) for _ in next, NOJIT do end
    local h = type(nameOrHash) == "number" and u32(nameOrHash) or bhash(nameOrHash)
    local g
    for _, o in ipairs(self.pkg.objects) do for _ in next, NOJIT do end if u32(o.hash) == h then g = o; break end end
    if not g then return nil end
    local function walk(x) for _ in next, NOJIT do end for _, c in ipairs(x.children) do for _ in next, NOJIT do end if c.type == 5 then walk(c) else self.objs[#self.objs + 1] = c end end end
    walk(g)
    return g
end
function Element:setMask(m, m2) for _ in next, NOJIT do end                            -- 0x5D85E0
    for _, o in ipairs(self.objs) do for _ in next, NOJIT do end visible(o, band(self.mask, m) ~= 0 or band(self.mask2, m2) ~= 0) end
end

-- Tachometer 0x5E5CF0(pkg, player) : Element(pkg, 2, 0)
local Tachometer = setmetatable({}, { __index = Element })
Tachometer.__index = Tachometer
function Tachometer.new(pkg, strings) for _ in next, NOJIT do end
    local t = setmetatable(Element.new(pkg, 2, 0), Tachometer)
    t.strings = strings
    t:addTree("MAIN_TAC_GAUGE")
    t.meterObj = find(pkg, "MAIN_RPM_METER")
    t.redline = find(pkg, "MAIN_REDLINE")
    t.numbers = find(pkg, "TEMP_RPM_NUMBERS")
    t.shiftIcon = find(pkg, "HUD_SHIFT_ICON_NORMAL")
    t.gearObj = find(pkg, "GEAR_GROUP")
    t.d1, t.d2, t.d3 = find(pkg, "SPEED_DIGIT_1"), find(pkg, "SPEED_DIGIT_2"), find(pkg, "SPEED_DIGIT_3")
    t.kmh = find(pkg, "KMH_GROUP")
    t.arrows = find(pkg, "RPM_ARROW_GROUP")
    t.icons = { find(pkg, "HUD_SHIFT_ICON_1"), find(pkg, "HUD_SHIFT_ICON_2"), find(pkg, "HUD_SHIFT_ICON_3") }
    t.saved = getColour(t.meterObj)
    t.inited = false; t.max = 0; t.angle = 0
    return t
end
function Tachometer:lang(h) for _ in next, NOJIT do end                                -- 0x578830 (missing -> the missing-string text)
    local k = string.format("%08x", u32(h))
    for _, sl in ipairs({ "Global", "InGame" }) do for _ in next, NOJIT do end
        local S = self.strings[sl]
        if S and U.key(S, k) ~= nil then return U.key(S, k) end
    end
    return U.key(self.strings.Global, "6f1c7fa4") or ""
end
function Tachometer:setup(v) for _ in next, NOJIT do end                               -- 0x5D3910 (once)
    if self.inited then return end
    self.inited = true
    local top, red, ang
    if not (v.maxRpm < 8000) then top = 10000; red = 6000; ang = -25; self.max = 10000; self.angle = 4
    else top = 8000; red = 5000; ang = -20; self.max = 8000; self.angle = 7 end
    setTexture(self.numbers, bhash(string.upper("HUD_RPM_" .. top)))   -- 0x5EA6A0 (FEng hash, upper-casing)
    meter(self.redline, v.redline, top, red, ang, 0)
end
function Tachometer:update(v) for _ in next, NOJIT do end                              -- 0x5DA340
    self:setup(v)
    setText(self.kmh, self:lang(v.units == 1 and 0x6127965B or 0x61279EDD))
    if self.arrows then
        for _, o in ipairs(self.icons) do for _ in next, NOJIT do end play(self.pkg, o, 0x9E99, 1) end
        local f = f32((v.redline - 600) * 0.125)
        if v.rpm < v.redline then
            for i, k in ipairs({ 5, 6, 7 }) do for _ in next, NOJIT do end if v.rpm >= f * k then play(self.pkg, self.icons[i], 0x6EBBFB68, 1) end end
        else for _, o in ipairs(self.icons) do for _ in next, NOJIT do end play(self.pkg, o, 0x61D30442, 1) end end
        local low = v.rpm < f * 8
        play(self.pkg, self.arrows, low and 0x1744B3 or 0x2C856ED, low and 1 or 0)
    end
    local s = math.abs(v.speed)
    local h = trunc(f32(s * 0.009999999776482582))
    local rest = f32(s - h * 100)
    local t = trunc(f32(rest * 0.10000000149011612))
    local u = trunc(rest - t * 10)
    setText(self.d3, tostring(h)); setText(self.d2, tostring(t)); setText(self.d1, tostring(u))
    visible(self.d3, h >= 1)
    visible(self.d2, h >= 1 or t >= 1)
    visible(self.d1, true)
    meter(self.meterObj, v.rpm, 0, self.max, 72, self.angle)
    if self.gearObj then
        local g = v.gear
        local txt
        if g >= 2 and g <= 9 then txt = tostring(g - 1) elseif g == 0 then txt = self:lang(0xDACAA42B) else txt = self:lang(0xA6D7D00A) end
        setText(self.gearObj, txt)
    end
    local want
    if v.rpm < v.redline then want = (v.shiftReq < 2 and v.perfect == 0) and 0x9E99 or 0x6EBBFB68
    else want = 0x61D30442 end
    if not isScript(self.shiftIcon, want) then play(self.pkg, self.shiftIcon, want, 1) end
    if v.perfect ~= 0 then setColour(self.meterObj, { 0x41, 0xFF, 0x9B, self.saved[4] }); return end
    local m = v.rpm < v.redline and v.rpm or v.redline
    if m / v.redline < 0.8999999761581421 then setColour(self.meterObj, self.saved); return end
    local a = (v.redline - m) / (v.redline - v.redline * 0.8999999761581421)
    local b = 1 - a
    setColour(self.meterObj, { trunc(self.saved[1] * a + b * 0), trunc(self.saved[2] * a + b * 70), trunc(self.saved[3] * a + b * 200), self.saved[4] })
end

-- FEObject vf4(0): a copy with its own data and scripts
local function cloneObj(pkg, o) for _ in next, NOJIT do end
    local j = {}
    for k, v in pairs(o) do for _ in next, NOJIT do end
        if k ~= "raw" and k ~= "children" and k ~= "pkg" and k ~= "cur" and k ~= "ro" then j[k] = U.deepCopy(v) end
    end
    for _, s in ipairs(j.scripts or {}) do for _ in next, NOJIT do end s.chainScript = nil end
    local c = FE.newObj(j)
    c.raw = {}
    for i = 1, #o.raw do for _ in next, NOJIT do end c.raw[i] = o.raw[i] end
    c.flags = o.flags; c.pkg = pkg; c.children = {}; c.slot = 0; c.ro = nil; c.movieTime = 0
    for _, s in ipairs(c.scripts) do for _ in next, NOJIT do end s.time = 0; s.chainScript = (s.chain and s.chain ~= 0) and c:script(s.chain) or nil end
    c.cur = o.cur and c:script(o.cur.id) or nil
    pkg.objects[#pkg.objects + 1] = c
    return c
end

-- Minimap 0x5E49E0(pkg, player) : Element(pkg, 0x10000, 0) (the JS's notes: no world background, no wingman parts)
local Minimap = setmetatable({}, { __index = Element })
Minimap.__index = Minimap
function Minimap.new(pkg) for _ in next, NOJIT do end
    local m = setmetatable(Element.new(pkg, 0x10000, 0), Minimap)
    local function reg(n) for _ in next, NOJIT do end local o = find(pkg, n); m:add(o); return o end
    m.tiles = {}
    for i = 1, 4 do for _ in next, NOJIT do end m.tiles[i] = reg("TRACK_MAP" .. i) end
    m.trackMap = reg("TRACK_MAP")
    m.north = reg("MINIMAP_NORTH_INDICATOR")
    m.maskObj = reg("MINIMAP_MASK")
    m.pulse = reg("PLAYER_PULSE_GROUP")
    m.player = reg("PLAYERCARINDICATOR")
    m.player2 = reg("PLAYERCARINDICATOR2")
    m.fader = find(pkg, "RACE_ICONS_GROUP_FADER")
    reg("SPLIT_LINE")
    m.heading = 0; m.zoom = 1; m.k = 0; m.c8 = -1; m.rotate = 1
    if m.fader then
        for _, a in ipairs({ 0x10, 0x14, 0x18 }) do for _ in next, NOJIT do end sF(m.fader, a, 0) end
        sF(m.fader, 0x1C, 0); sF(m.fader, 0x20, 0)
    end
    -- 30 icons: clones of PLAYERCARINDICATOR (vf4(0)), z + 10, children of the fader, hidden
    m.icons = {}
    local src = m.player
    for i = 1, 30 do for _ in next, NOJIT do end
        local c = false
        if src and m.fader then
            c = cloneObj(pkg, src)
            sF(c, 0x24, f32(gF(c, 0x24) + 10))
            c.parent = m.fader.guid
            m.fader.children[#m.fader.children + 1] = c
            visible(c, false)
            m:add(c)
        end
        m.icons[i] = c
    end
    m.finish = reg("MINIMAP_ICON_FINISHLINE")
    if m.trackMap then
        m.cx = gF(m.trackMap, 0x1C); m.cy = gF(m.trackMap, 0x20)
        for _, o in ipairs({ m.player or false, m.pulse or false }) do for _ in next, NOJIT do end if o then sF(o, 0x1C, m.cx); sF(o, 0x20, m.cy) end end
    end
    visible(find(pkg, nil, 0x572181E6), false)              -- 0x5A0250(pkg, 0x572181E6) -> 0x570460(.., 0)
    return m
end
-- 0x5E50F0(player, zoom, p3), free-roam parts (the JS's notes)
function Minimap:update(car) for _ in next, NOJIT do end
    local Mx = car.body.M
    local h16 = band(CAM.atan16(f32(-Mx[3][1]), Mx[3][3]), 0xFFFF)
    self.heading = f32(h16 * 0.0054931640625)
    self.c8 = self.c8 + 1 > 7 and 0 or self.c8 + 1
    setRotation(self.trackMap, self.rotate ~= 0 and f32(-self.heading) or 0)
    setRotation(self.north, self.rotate ~= 0 and f32(-self.heading) or 0)
    setRotation(self.player, self.rotate ~= 0 and 0 or self.heading)
    setColourARGB(self.player, 0xFF50F0F0)
    if self.rotate == 0 then self.heading = 0 end
    for _, c in ipairs(self.icons) do for _ in next, NOJIT do end if c then visible(c, false) end end
end

-- 0x583830 / 0x5838B0 (obj, uv, tex 0): Upper Left / Lower Right of the image (0x5EE7B0), flag 0x400000
local function setUV(o, ul, lr) for _ in next, NOJIT do end
    if not o then return end
    sF(o, 0x44, ul[1]); sF(o, 0x48, ul[2]); sF(o, 0x4C, lr[1]); sF(o, 0x50, lr[2])
    o.flags = u32(bor(o.flags, 0x400000))
end
-- Nitrous gauge 0x5E5760 (mask 0x800): reset vf8 0x5D3330, update vf4 0x5DA1E0 (the JS's notes)
local Nitrous = setmetatable({}, { __index = Element })
Nitrous.__index = Nitrous
function Nitrous.new(pkg) for _ in next, NOJIT do end
    local n = setmetatable(Element.new(pkg, 0x800, 0), Nitrous)
    n.g30 = n:addTree(0x3A163857)
    n.g34 = n:addTree("NOS_SHOW_HIDE_GROUP")
    n.o38 = find(pkg, nil, 0x11479E57)
    n.bar = find(pkg, nil, 0x3A84F86B)
    n.found = 1; n.level = 0
    return n
end
function Nitrous.amount(car) for _ in next, NOJIT do end
    local N = car.NOS
    if N.NOS_CAPACITY > 0 and N.TORQUE_BOOST > 0 then return car.engine.nosAmount end
    return 0
end
function Nitrous:reset(car) for _ in next, NOJIT do end                                -- 0x5D3330
    self.found = 1
    play(self.pkg, self.g30, 0x1744B3, 1); play(self.pkg, self.g34, 0x1744B3, 1)
end
function Nitrous:update(car) for _ in next, NOJIT do end                               -- 0x5DA1E0
    if self.found == 0 then return end
    local v = f32(Nitrous.amount(car))
    local want = v > 0 and 0x3D8EABC or 0x9E99            -- 0x5D33C0
    if not isScript(self.g30, want) then play(self.pkg, self.g30, want, 1) end
    self.level = v
    setUV(self.bar, { f32(v - 1), 0 }, { f32(f32(v - 1) + 1), 1 })   -- 0x583930
end

-- Elements the HUD factory 0x5E7B90 builds, with their masks and 0x5E13D0 registrations (the JS's ELEMENTS)
local ELEMENTS = {
    { "speed bonus / 3-2-1 0x5E52D0 (vfC 0x5E3A10)", 0x400, 0, { "321_GO_GROUP", "321GO_PULSE_GROUP", "MAIN_TICK_GROUP" } },
    { "heat meter 0x5E4600 (vfC 0x5E37B0)", 0x4000, 0, { "HEAT_METER_GROUP" } },
    { "base 0x5E4590", 0x10, 0, {} },
    { "tachometer 0x5E5CF0", 2, 0, nil },
    { "nitrous 0x5E5760", 0x800, 0, { 0x3A163857, "NOS_SHOW_HIDE_GROUP" } },
    { "messages 0x5E5390", 0x1000000, 0, { "GENERICMESSAGEPRIMARY1", "GENERICMESSAGESECONDARY1" } },
    { "engage 0x5E6A60", 0x400000, 0, { "Engage_Mechanic" } },
    { "position 0x5E5FD0", 0x4000000, 0, { 0xB1C5ED0D } },
    { "pursuit board 0x5E6110", 0x20000000, 0, { "PURSUITBOARD" } },
    { "drift 0x5E6330", 0x8000000, 0, { "X_MULTIPLIER_FLASHER", "HEADERSECONDARY_DRIFT", "DRIFT_METER" } },
    { "leaderboard 0x5E6520", 8, 0, { 0x5ED609A1 } },
    { "fade 0x5E66D0", 0, 1, {} },
    { "0x5E5620", 4, 0, {} },
    { "wrong way 0x5E5F00", 0x20, 0, { "WRONGWAY_CONTROLLER" } },
    { "0x5E6920", 0x2000000, 0, {} },
    { "mirror 0x5E46C0", 0x80000, 0, { "MIRROR_RADAR_BACKING" } },
    { "pip 0x5E4830", 0x100000, 0, { "PIP_BACKING" } },
    { "0x5E5A10", 0x40000, 0, { 0xE44B5D54 } },
    { "radar ring 0x5E5AF0", 0x800000, 0, { "RADAR_RING" } },
    { "steering 0x5E5BD0", 0x80000000, 0, { "STEERING_WHEEL_GROUP" } },
    { "wingman 0x5E5860 (crew: out of scope)", 0x200000, 0, { "WINGMAN_STATUS_GROUP" } },
    { "canyon 0x5E7370", 0x40000000, 0, { "TOUGE_ZONE_GROUP", "CANYON_METER_GROUP" } },
    { "minimap 0x5E49E0", 0x10000, 0, nil },
}
M.ELEMENTS = ELEMENTS

-- 0x5DC4B0: the HUD element mask (free-roam path; the JS's notes)
local function hudMask(g) for _ in next, NOJIT do end
    local m = 0
    if g.o13B3 ~= 2 and g.trackMapLoaded then m = bor(m, 0x810000) end
    if g.v7F2 ~= 0 then m = bor(m, 0x80000000) end
    if g.o139F ~= 0 then m = bor(m, 0x44802) end
    if g.o13A5 ~= 0 and g.v32CC ~= 0 then m = bor(m, 0x200000) end
    local race = 0
    if g.raceType == nil then m = bor(m, 0x400000)
    else error("HUD mask: race path (0xBC3 present) is out of scope") end
    if g.o13A2 ~= 0 and ((g.v2B02 ~= 0 and race == 0) or race == 10 or (g.v2B02 ~= 0 and race == 13)) then m = bor(m, 0x24000000) end
    m = bor(m, 0x11000000)
    if not g.s5792A0_8 and not g.s7AA370 then m = bor(m, 0x100000) end
    if g.vBCD ~= nil then
        if g.vBCD == bit.tobit(0x99C27E3B) or g.vBCD == 0x72743299 then return u32(band(m, 0xFBFFFFE7)), 1 end
        if g.vBCD == 0x4603D0DE and g.v2B02 == 0 then m = band(m, 0xFBFFFFFF) end
    end
    return u32(m), 1
end
local FREE_ROAM = { o13B3 = 1, trackMapLoaded = true, o139F = 1, o13A5 = 1, o13A2 = 1, o13AF = 0,
    v7F2 = 0, v32CC = 0, v2B02 = 0, s5792A0_8 = false, s7AA370 = false }
M.hudMask, M.FREE_ROAM = hudMask, FREE_ROAM

-- The HUD (FEngHud 0x5E7B90 + frame 0x5E6F70) for HUD_SingleRace: every element built, mask from 0x5DC4B0
local Hud = {}
Hud.__index = Hud
function Hud.new(pkg, strings, opts) for _ in next, NOJIT do end
    opts = opts or {}
    local h = setmetatable({ pkg = pkg, elements = {} }, Hud)
    for _, E in ipairs(ELEMENTS) do for _ in next, NOJIT do end
        local name, m, m2, reg = E[1], E[2], E[3], E[4]
        local e
        if string.sub(name, 1, 10) == "tachometer" then e = Tachometer.new(pkg, strings); h.tach = e
        elseif string.sub(name, 1, 7) == "minimap" then e = Minimap.new(pkg); h.mini = e
        elseif string.sub(name, 1, 7) == "nitrous" then e = Nitrous.new(pkg); h.nos = e
        else e = Element.new(pkg, m, m2); for _, r in ipairs(reg) do for _ in next, NOJIT do end e:addTree(r) end end
        e.name = name
        h.elements[#h.elements + 1] = e
    end
    h.mask = { 0, 0 }
    h:setMask(0xFFFFFFFF, 0); h:setMask(0, 0)              -- end of 0x5E7B90
    if opts.car then h.nos:reset(opts.car) end             -- 0x5D54B0
    h.g = {}
    for k, v in pairs(FREE_ROAM) do for _ in next, NOJIT do end h.g[k] = v end
    for k, v in pairs(opts.g or {}) do for _ in next, NOJIT do end h.g[k] = v end
    return h
end
function Hud:setMask(m, m2) for _ in next, NOJIT do end                                -- 0x5DC960 -> 0x5D85E0 on changed bits
    local o, o2 = self.mask[1], self.mask[2]
    for _, e in ipairs(self.elements) do for _ in next, NOJIT do end
        if band(bit.bxor(m, o), e.mask) ~= 0 or band(bit.bxor(m2, o2), e.mask2) ~= 0 then e:setMask(m, m2) end
    end
    self.mask = { u32(m), u32(m2) }
end
function Hud:active(e) for _ in next, NOJIT do end return band(self.mask[1], e.mask) ~= 0 or band(self.mask[2], e.mask2) ~= 0 end
function Hud:update(car) for _ in next, NOJIT do end                                   -- 0x5E6F70 (ported elements)
    local m, m2 = hudMask(self.g)
    if m ~= self.mask[1] or m2 ~= self.mask[2] then self:setMask(m, m2) end
    if self:active(self.mini) then self.mini:update(car) end
    if self:active(self.tach) then self.tach:update(vars(car)) end
    if self:active(self.nos) then self.nos:update(car) end
end

M.Element, M.Tachometer, M.Minimap, M.Nitrous, M.Hud = Element, Tachometer, Minimap, Nitrous, Hud
M.setColour, M.setRotation, M.matQuat, M.find, M.play, M.visible, M.meter, M.setText = setColour, setRotation, matQuat, find, play, visible, meter, setText
return M
