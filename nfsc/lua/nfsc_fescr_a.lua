--@name NFSC FE screens (a: helpers, managers)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part a (JS lines 1-480): the FEng object helpers the screens use, the
-- string table 0x578830, the same-test 0x5EC540, property writes 0x5F2FF0 / 0x5F33A0, the string randomizer 0x59A620,
-- the per-package index table 0x571340 and the state manager base 0x59AFE0. SPEC.md 25.11-25.32; the JS's comments
-- cite every rule. Parts b.. add to the same namespace table S (nfsc_fescreens.lua puts them together).
-- Conventions (as nfsc_fengine.lua): object data are 32-bit words (FE.gF / gI / gU / sF / sI); text is UTF-16 code
-- arrays; the game's indices stay 0-based where the JS indexes with them.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bnot, bxor, lshift, rshift, arshift, tobit = bit.band, bit.bor, bit.bnot, bit.bxor, bit.lshift, bit.rshift, bit.arshift, bit.tobit
local gF, gI, gU, sF, sI = FE.gF, FE.gI, FE.gU, FE.sF, FE.sI
local abs, floor = math.abs, math.floor

local function notPorted(what) for _ in next, NOJIT do end error("FE screens: " .. what .. " reached, not ported", 2) end
S.notPorted = notPorted
-- 0x5EA6A0 FEng hash: seed -1, h*33 + upper-cased byte
local fmemo = {}                                            -- name -> hash (pure, finite set of names)
local function fhash(s) for _ in next, NOJIT do end
    local m = fmemo[s]; if m then return m end
    local h = 0xFFFFFFFF
    for i = 1, #s do for _ in next, NOJIT do end
        local b = string.byte(s, i)
        if b >= 0x61 and b <= 0x7A then b = b - 0x20 end
        h = u32(U.imul(h, 33) + b)
    end
    fmemo[s] = h
    return h
end
-- 0x471050 bStringHash: seed -1, h*33 + byte
local bmemo = {}                                            -- name -> hash (pure, finite set of names)
local function bhash(s) for _ in next, NOJIT do end
    local m = bmemo[s]; if m then return m end
    local h = 0xFFFFFFFF
    for i = 1, #s do for _ in next, NOJIT do end h = u32(U.imul(h, 33) + string.byte(s, i)) end
    bmemo[s] = h
    return h
end
S.fhash, S.bhash = fhash, bhash
S.ONE, S.HALF, S.ZERO, S.ONE5, S.TICK, S.THREE = 1.0, 0.5, 0.0, 1.5, 0.0002500000118743628, 3.0
local HALF = S.HALF

-- ------------------------------------------------------------------ FEng object helpers (game wrappers)
-- (the first object of that hash in the package's list, as the game's walk finds it; looked up in an index of the first
-- object per hash, made again whenever the list's length changes: objects are only ever added, ExtendedCustomization's
-- clones, each named before it goes in)
local function findObj(pkg, h) for _ in next, NOJIT do end                             -- 0x5983F0 + 0x5F3760
    if not pkg then return nil end
    local O = pkg.objects
    local I = pkg._byHash
    if not I or pkg._byHashN ~= #O then
        I = {}
        for _, o in ipairs(O) do for _ in next, NOJIT do end local k = u32(o.hash); if I[k] == nil then I[k] = o end end
        pkg._byHash, pkg._byHashN = I, #O
    end
    return I[u32(h)]
end
-- 0x5EC760(id) + 0x5F3610(script, 0) + time 0
local function playScript(o, id) for _ in next, NOJIT do end
    if not o then return end
    local s = o:script(id)
    if not s then return end
    if s ~= o.cur then o.cur = s; o.pkg:rebase(o, s) end
    s.time = 0
end
local function show(o) for _ in next, NOJIT do end if o then o.flags = u32(bor(band(o.flags, bnot(1)), 0x2400000)) end end   -- 0x586900
local function hide(o) for _ in next, NOJIT do end if o then o.flags = u32(bor(o.flags, 0x2400001)) end end                  -- 0x586920
local function isHidden(o) for _ in next, NOJIT do end return band(o.flags, 1) ~= 0 end
local function pos(o) for _ in next, NOJIT do end return { gF(o, 0x1C), gF(o, 0x20) } end
local function size(o) for _ in next, NOJIT do end return { gF(o, 0x38), gF(o, 0x3C) } end
local function isQuadType(t) for _ in next, NOJIT do end return t == 1 or t == 7 or t == 9 or t == 0xC end
S.findObj, S.playScript, S.show, S.hide, S.isHidden, S.pos, S.size, S.isQuadType = findObj, playScript, show, hide, isHidden, pos, size, isQuadType
local function jx(j, w) for _ in next, NOJIT do end if band(j, 1) ~= 0 then return w * -0.5 elseif band(j, 2) ~= 0 then return -w end return 0 end   -- 0x575FB0
local function jy(j, h) for _ in next, NOJIT do end if band(j, 4) ~= 0 then return h * -0.5 elseif band(j, 8) ~= 0 then return -h end return 0 end   -- 0x575FE0
local function sliceFrom(t, i) for _ in next, NOJIT do end local o = {}; for k = i + 1, #t do for _ in next, NOJIT do end o[#o + 1] = t[k] end; return o end   -- the JS's t.slice(i)
S.sliceFrom = sliceFrom
-- 0x586240: the widest suffix width (0x586150 with flags 0); a suffix after '\n' or '^' is skipped
-- R:width(f, sliceFrom(t, s), 0, 0, 0) without the slice: the suffix t[s + 1 ..] (no wrap: flags and max width 0)
local function widthFrom(R, f, t, s) for _ in next, NOJIT do end
    local w, n, i = 0, #t, s
    while i < n do for _ in next, NOJIT do end
        local c = t[i + 1]
        if c == 0 or c == 10 then return w end
        if c == 0x5E then break end
        w = f32(R:advance(f, c, i == s and 0 or t[i], 0) + w)
        i = i + 1
    end
    return w
end
local function maxLineWidth(R, f, t) for _ in next, NOJIT do end
    local m = widthFrom(R, f, t, 0)
    for i = 1, #t - 1 do for _ in next, NOJIT do end
        local prev = t[i]
        if prev ~= 10 and prev ~= 0x5E then local w = widthFrom(R, f, t, i); if m < w then m = w end end
    end
    return m
end
S.maxLineWidth = maxLineWidth
-- String measures (font = object +0x24, 0x585B30): text = the label (+0x60, flag 2 clear) else the raw text (+0x64)
local function strMeasure(o, raw, flagsH) for _ in next, NOJIT do end
    local H = o.pkg.engine
    local R = H.renderer
    local f = R:font(o.tex_hash or 0)
    if not f then return nil end
    local t
    if not raw and band(o.flags, 2) == 0 then t = H.screensHost and H.screensHost:label(o.label_hash or 0) or nil end
    if t == nil then t = FE.codes(o.runtimeText ~= nil and o.runtimeText or (o.text or "")) end
    local w = maxLineWidth(R, f, t)
    local h
    if flagsH then h = R:height(f, t, U.toi32(o.leading or 0), u32(o.flags), u32(o.max_width or 0), band(band(rshift(u32(o.justification or 0), 4), 0xFFFFFF01), 1))
    else h = R:height(f, t, U.toi32(o.leading or 0), 0, 0, 0) end
    return { w = w, h = h }
end
S.strMeasure = strMeasure
local function sxy(o) for _ in next, NOJIT do end return gF(o, 0x38), gF(o, 0x3C) end
-- 0x597900: the object's position (quads: their centre)
local function topLeft(o) for _ in next, NOJIT do end
    if not o then return nil end
    local p = pos(o)
    if o.type ~= 2 then return p end
    local m = strMeasure(o, false, false)
    if not m then return nil end
    local sx, sy = sxy(o)
    local j = u32(o.justification or 0)
    local w, h = f32(m.w * sx), f32(m.h * sy)
    return { f32(w * HALF + jx(j, w) + p[1]), f32(h * HALF + jy(j, h) + p[2]) }
end
-- 0x597330: the minimum corner
local minCorner, maxCorner
minCorner = function(o) for _ in next, NOJIT do end
    if not o then return nil end
    local p = pos(o)
    local sx, sy = sxy(o)
    if isQuadType(o.type) then return { f32(p[1] - abs(sx) * HALF), f32(p[2] - abs(sy) * HALF) } end
    if o.type == 2 then
        local m = strMeasure(o, false, true)
        if not m then return nil end
        local j = u32(o.justification or 0)
        local w, h = f32(m.w * abs(sx)), f32(m.h * abs(sy))
        return { f32(jx(j, w) + p[1]), f32(jy(j, h) + p[2]) }
    end
    if o.type == 5 then
        local x, y = 40000.0, 40000.0
        for _, c in ipairs(o.children) do for _ in next, NOJIT do end local q = minCorner(c) or { 0, 0 }; if q[1] < x then x = q[1] end; if q[2] < y then y = q[2] end end
        return { x == 40000.0 and p[1] or f32(p[1] + x), y == 40000.0 and p[2] or f32(p[2] + y) }
    end
    return p
end
-- 0x597CD0(obj, &rect): the object's rect {x0, y0, x1, y1} in its parent's frame (the JS's notes)
local function objRect(o) for _ in next, NOJIT do end
    if not o then return { 0, 0, 0, 0 } end
    local ax, ay = abs(gF(o, 0x38)), abs(gF(o, 0x3C))
    local R
    local t = o.type
    if t == 1 or t == 7 or t == 9 or t == 10 or t == 11 or t == 12 then
        local hx, hy = f32(ax * HALF), f32(ay * HALF)
        R = { -hx, -hy, hx, hy }
    elseif t == 2 then
        local m1, m2 = strMeasure(o, false, true), strMeasure(o, false, false)
        if not m1 or not m2 then return { 0, 0, 0, 0 } end
        local j = u32(o.justification or 0)
        local w1, h1, w2, h2 = f32(m1.w * ax), f32(m1.h * ay), f32(m2.w * ax), f32(m2.h * ay)
        R = { f32(jx(j, w1)), f32(jy(j, h1)), f32(jx(j, w2) + w2), f32(jy(j, h2) + h2) }
    elseif t == 5 then
        local Sv = 40000.0
        R = { Sv, Sv, -Sv, -Sv }
        for _, c in ipairs(o.children) do for _ in next, NOJIT do end
            local q = objRect(c)
            if q[1] < R[1] then R[1] = q[1] end
            if q[3] > R[3] then R[3] = q[3] end
            if q[2] < R[2] then R[2] = q[2] end
            if q[4] > R[4] then R[4] = q[4] end
        end
        if R[1] == Sv then R[1] = 0 end
        if R[2] == Sv then R[2] = 0 end
        if R[3] == -Sv then R[3] = 0 end
        if R[4] == -Sv then R[4] = 0 end
        R = { f32(ax * R[1]), f32(ay * R[2]), f32(ax * R[3]), f32(ay * R[4]) }
    else R = { 0, 0, 0, 0 } end
    local px, py = gF(o, 0x1C), gF(o, 0x20)
    local q = { gF(o, 0x28), gF(o, 0x2C), gF(o, 0x30), gF(o, 0x34) }
    if q[1] == 0 and q[2] == 0 and q[3] == 0 and gU(o, 0x34) == 0x3F800000 then
        return { f32(px + R[1]), f32(py + R[2]), f32(px + R[3]), f32(py + R[4]) }
    end
    local rot = FE.quatMatEngine(q)
    local pv = { gF(o, 0x10), gF(o, 0x14), gF(o, 0x18) }
    local Mx
    if pv[1] == 0 and pv[2] == 0 and pv[3] == 0 then Mx = rot
    else
        local function T(v) for _ in next, NOJIT do end local m = FE.ident(); m[13] = v[1]; m[14] = v[2]; m[15] = v[3]; return m end
        Mx = FE.mul5f1c(FE.mul5f1c(FE.mul5f1c(FE.ident(), T(pv)), rot), T({ -pv[1], -pv[2], -pv[3] }))
    end
    local z = gF(o, 0x24)
    local cs = { { R[3], R[4] }, { R[1], R[4] }, { R[3], R[2] }, { R[1], R[2] } }
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, c in ipairs(cs) do for _ in next, NOJIT do end
        local q2 = FE.xform(Mx, { c[1], c[2], z })
        if q2[1] < x0 then x0 = q2[1] end; if q2[1] > x1 then x1 = q2[1] end
        if q2[2] < y0 then y0 = q2[2] end; if q2[2] > y1 then y1 = q2[2] end
    end
    return { f32(x0 + px), f32(y0 + py), f32(x1 + px), f32(y1 + py) }
end
-- 0x5976D0: the maximum corner
maxCorner = function(o) for _ in next, NOJIT do end
    if not o then return nil end
    local p = pos(o)
    local sx, sy = sxy(o)
    if isQuadType(o.type) then return { f32(abs(sx) * HALF + p[1]), f32(abs(sy) * HALF + p[2]) } end
    if o.type == 2 then
        local m = strMeasure(o, false, false)
        if not m then return nil end
        local j = u32(o.justification or 0)
        local w, h = f32(m.w * abs(sx)), f32(m.h * abs(sy))
        return { f32(jx(j, w) + p[1] + w), f32(jy(j, h) + p[2] + h) }
    end
    if o.type == 5 then
        local x, y = -40000.0, -40000.0
        for _, c in ipairs(o.children) do for _ in next, NOJIT do end local q = maxCorner(c) or { 0, 0 }; if x < q[1] then x = q[1] end; if y < q[2] then y = q[2] end end
        return { x == -40000.0 and p[1] or f32(p[1] + x), y == -40000.0 and p[2] or f32(p[2] + y) }
    end
    return p
end
-- 0x597BC0: the object's size (Strings measure their raw text +0x64; groups: max - min corner)
local function extent(o) for _ in next, NOJIT do end
    if not o then return nil end
    if isQuadType(o.type) then return size(o) end
    if o.type == 2 then
        local m = strMeasure(o, true, false)
        if not m then return nil end
        local sx, sy = sxy(o)
        return { f32(m.w * sx), f32(m.h * sy) }
    end
    if o.type == 5 then local a, b = minCorner(o), maxCorner(o); return { f32(b[1] - a[1]), f32(b[2] - a[2]) } end
    return { 0, 0 }
end
S.topLeft, S.minCorner, S.maxCorner, S.objRect, S.extent = topLeft, minCorner, maxCorner, objRect, extent

-- 0x5EC540(new, cur): the "same" test with eps 1e-6 (the JS's notes)
local function near3(n, c) for _ in next, NOJIT do end
    local EP = 9.999999974752427e-07
    for i = 1, 3 do for _ in next, NOJIT do end
        local a = f32(EP + n[i])
        if not (a >= c[i]) then return false end
        local b = f32(n[i] - EP)
        if not (b <= c[i]) then return false end
    end
    return true
end
-- 0x5F2FF0(prop, v, rel): every script's first track at the property's field offset (0x9D73F4) gets v as its base (or
-- += v), bit 7 of its action cleared; then the data at 0x5EC7D0(prop) (= or +=)
local PROP_FIELD = { [0] = 0, 4, 7, 10, 14, 17, 19, 21, 25, 29, 33 }
local PROP_DATA = { [0] = 0, 0x10, 0x1C, 0x28, 0x38, 0x44, 0x4C, 0x54, 100, 0x74, 0x84 }
local function setProp3(o, prop, v, rel) for _ in next, NOJIT do end               -- rel: 0 / 1 (or false / true)
    rel = rel == true or (rel ~= false and rel ~= nil and rel ~= 0)
    for _, s in ipairs(o.scripts) do for _ in next, NOJIT do end
        for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end
            if tr.offset == PROP_FIELD[prop] then
                local b = {}
                for i = 1, 3 do for _ in next, NOJIT do end if rel then b[i] = f32(tr.base.v[i] + v[i]) else b[i] = f32(v[i]) end end
                tr.base.v = b; tr.action = band(tr.action, 0x7F)
                break
            end
        end
    end
    local d = PROP_DATA[prop]
    for i = 0, 2 do for _ in next, NOJIT do end if rel then sF(o, d + 4 * i, f32(gF(o, d + 4 * i) + v[i + 1])) else sF(o, d + 4 * i, f32(v[i + 1])) end end
end
-- 0x5F33A0(obj, pos, rel)
local function setPosition(o, v, rel) for _ in next, NOJIT do end
    if o.type >= 0x100 then return end
    rel = rel == true or (rel ~= false and rel ~= nil and rel ~= 0)
    local cur = rel and { 0, 0, 0 } or { gF(o, 0x1C), gF(o, 0x20), gF(o, 0x24) }
    if not near3(v, cur) then o.flags = u32(bor(o.flags, 0x400000)) end
    setProp3(o, 2, v, rel)
end
S.near3, S.setProp3, S.setPosition = near3, setProp3, setPosition
-- 0x597A70(obj, x, y) -> 0x5F33A0(pos, 0): position property (z kept)
local function setPos(o, x, y) for _ in next, NOJIT do end
    if not o then return end
    if o.type == 2 then notPorted("0x597A70 on a String") end
    setPosition(o, { f32(x), f32(y), gF(o, 0x24) }, 0)
end
local function setX(o, x) for _ in next, NOJIT do end local p = topLeft(o); setPos(o, x, p[2]) end   -- 0x59DBE0
local function setY(o, y) for _ in next, NOJIT do end local p = topLeft(o); setPos(o, p[1], y) end   -- 0x59DC10
-- 0x570A90(obj, w, h): size into data +0x38/+0x3C, flag 0x400000
local function setSize(o, w, h) for _ in next, NOJIT do end
    if not o then return end
    sF(o, 0x38, f32(w)); sF(o, 0x3C, f32(h))
    o.flags = u32(bor(o.flags, 0x400000))
end
-- 0x582370: data colour (B, G, R, A ints) -> ARGB, each clamped to [0, 255] (alpha < 0 drops it)
local function colourARGB(o) for _ in next, NOJIT do end
    local c = { gI(o, 0), gI(o, 4), gI(o, 8), gI(o, 12) }
    local function cl(v) for _ in next, NOJIT do end if v < 0 then return 0 elseif v < 0x100 then return v end return 0xFF end
    local rgb = u32(bor(lshift(bor(lshift(cl(c[3]), 8), cl(c[2])), 8), cl(c[1])))
    if c[4] < 0 then return rgb end
    return u32(bor(lshift(cl(c[4]), 24), rgb))
end
-- 0x570C90 -> 0x5F35A0 (property 0 base on every script + data, flag 0x400000 unless within +-1)
local function setColourARGB(o, argb) for _ in next, NOJIT do end
    if not o then return end
    local c = { band(argb, 0xFF), band(rshift(argb, 8), 0xFF), band(rshift(argb, 16), 0xFF), rshift(u32(argb), 24) }
    local cur = { gI(o, 0), gI(o, 4), gI(o, 8), gI(o, 12) }
    local same = true
    for _, i in ipairs({ 3, 2, 1, 4 }) do for _ in next, NOJIT do end if not (c[i] <= cur[i] + 1 and cur[i] - 1 <= c[i]) then same = false end end
    if not same then o.flags = u32(bor(o.flags, 0x400000)) end
    for _, s in ipairs(o.scripts) do for _ in next, NOJIT do end
        for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end if tr.offset == 0 then tr.base.v = { c[1], c[2], c[3], c[4] }; tr.action = band(tr.action, 0x7F); break end end
    end
    for i = 1, 4 do for _ in next, NOJIT do end sI(o, 4 * (i - 1), U.toi32(c[i])) end
end
-- text length in UTF-16 units / its first n units (the JS's string length / slice)
local function ulen(s) for _ in next, NOJIT do end return #FE.codes(s) end
local function uhead(s, n) for _ in next, NOJIT do end
    local c = FE.codes(s)
    local t = {}
    for i = 1, math.min(n, #c) do for _ in next, NOJIT do end t[i] = c[i] end
    return S.ustr(t)
end
-- UTF-16 code units -> a UTF-8 Lua string (String.fromCharCode)
function S.ustr(codes) for _ in next, NOJIT do end
    local out = {}
    local i = 1
    while i <= #codes do for _ in next, NOJIT do end
        local c = codes[i]
        if c >= 0xD800 and c < 0xDC00 and codes[i + 1] and codes[i + 1] >= 0xDC00 and codes[i + 1] < 0xE000 then
            c = 0x10000 + (c - 0xD800) * 1024 + (codes[i + 1] - 0xDC00); i = i + 1
        end
        if c < 0x80 then out[#out + 1] = string.char(c)
        elseif c < 0x800 then out[#out + 1] = string.char(0xC0 + floor(c / 64), 0x80 + c % 64)
        elseif c < 0x10000 then out[#out + 1] = string.char(0xE0 + floor(c / 4096), 0x80 + floor(c / 64) % 64, 0x80 + c % 64)
        else out[#out + 1] = string.char(0xF0 + floor(c / 262144), 0x80 + floor(c / 4096) % 64, 0x80 + floor(c / 64) % 64, 0x80 + c % 64) end
        i = i + 1
    end
    return table.concat(out)
end
S.ulen, S.uhead = ulen, uhead
-- 0x5910E0 (String / group): text, flags 0x400002 (same rule as nfsc_hud.lua setText)
local function setText(o, s) for _ in next, NOJIT do end
    if not o then return end
    local function one(x) for _ in next, NOJIT do end
        local cap = U.toi32(x.buffer or 0)
        local t = s
        if cap ~= 0 and u32(cap) < 0x400 and ulen(t) >= cap then t = uhead(t, cap - 1) end
        x.runtimeText = t
        x.flags = u32(bor(x.flags, 0x400002))
    end
    if o.type == 2 then one(o)
    elseif o.type == 5 then
        local function w(g) for _ in next, NOJIT do end for _, c in ipairs(g.children) do for _ in next, NOJIT do end if c.type == 2 then one(c) end; if c.type == 5 then w(c) end end end
        w(o)
    end
end
-- object +0x24 (texture / font handle) change, flags 0x2400000
local function setTexHash(o, h) for _ in next, NOJIT do end if o and u32(o.tex_hash or 0) ~= u32(h) then o.tex_hash = u32(h); o.flags = u32(bor(o.flags, 0x2400000)) end end
-- 0x571080 / visitor 0x9D058C vf4 0x583A50: label hash +0x60, flag 2 cleared, 0x400000
local function setLabel(o, h) for _ in next, NOJIT do end
    if not o then return end
    local function one(x) for _ in next, NOJIT do end x.label_hash = u32(h); x.flags = u32(bor(band(x.flags, bnot(2)), 0x400000)) end
    if o.type == 2 then one(o)
    elseif o.type == 5 then
        local function w(g) for _ in next, NOJIT do end for _, c in ipairs(g.children) do for _ in next, NOJIT do end if c.type == 2 then one(c) end; if c.type == 5 then w(c) end end end
        w(o)
    end
end
-- 0x5A0830(pkg, hash, label)
local function labelObj(pkg, h, label) for _ in next, NOJIT do end local o = findObj(pkg, h); if o and (o.type == 5 or o.type == 2) then setLabel(o, label) end end
-- 0x5A0910(pkg, hash, fmt, v)
local function textObj(pkg, h, s) for _ in next, NOJIT do end local o = findObj(pkg, h); if o and (o.type == 5 or o.type == 2) then setText(o, s) end end
-- 0x473A60 with "%$d": signed decimal, ',' every 3 digits (English)
local function fmtGrouped(v) for _ in next, NOJIT do end
    v = U.toi32(v)
    local neg = v < 0
    local u = neg and -v or v
    local out, n = "", 0
    repeat for _ in next, NOJIT do end
        n = n + 1
        if n > 3 then out = "," .. out; n = 1 end
        out = tostring(u % 10) .. out
        u = floor(u / 10)
    until u == 0
    return (neg and "-" or "") .. out
end
-- visitor 0x9D0E6C vf4 0x586850 over a group: each String whose colour has non-zero RGB gets argb
local function colourStrings(g, argb) for _ in next, NOJIT do end
    local function w(x) for _ in next, NOJIT do end
        for _, c in ipairs(x.children) do for _ in next, NOJIT do end
            if c.type == 2 and band(colourARGB(c), 0xFFFFFF) ~= 0 then setColourARGB(c, argb) end
            if c.type == 5 then w(c) end
        end
    end
    if g and g.type == 5 then w(g) end
end
S.setPos, S.setX, S.setY, S.setSize, S.colourARGB, S.setColourARGB, S.setText = setPos, setX, setY, setSize, colourARGB, setColourARGB, setText
S.setTexHash, S.setLabel, S.labelObj, S.textObj, S.fmtGrouped, S.colourStrings = setTexHash, setLabel, labelObj, textObj, fmtGrouped, colourStrings

-- ------------------------------------------------------------------ strings 0x578830 (remap 0x5786B0, fallback 0x881F8EFA)
function S.makeStrings(Sx, slots) for _ in next, NOJIT do end
    local function look(h) for _ in next, NOJIT do end
        local k = string.format("%08x", u32(h))
        for _, sl in ipairs(slots) do for _ in next, NOJIT do end if Sx[sl] and U.key(Sx[sl], k) ~= nil then return U.key(Sx[sl], k) end end
        return nil
    end
    local R = { { bhash("COMMON_SHOWCASE"), bhash("COMMON_PHOTOMODE") }, { bhash("MENU_COMMON_SHOWCASE"), bhash("MENU_COMMON_PHOTOMODE_NG") },
        { bhash("MENU_COMMON_PHOTOMODE_TITLE"), bhash("MENU_COMMON_PHOTOMODE_TITLE_NG") } }
    return function(h) for _ in next, NOJIT do end
        h = u32(h)
        for _, ab in ipairs(R) do for _ in next, NOJIT do end if h == ab[1] then h = ab[2] end end
        local v = look(h)
        if v ~= nil then return v end
        return look(0x881F8EFA)
    end
end

-- ------------------------------------------------------------------ string randomizer 0x59A620 (screen +0x20)
local RANDOMIZER = { charset = "ABCDEFGHJKLMNOPQRSTUV1234567890*+-!;:.", steps = 20, interval = 0.04500000178813934, a4 = 5, a8 = 5, ac = 100, seq = 1 }
local Randomizer = {}
Randomizer.__index = Randomizer
function Randomizer.new(host, fpkg) for _ in next, NOJIT do end
    local R = RANDOMIZER
    local self = setmetatable({ host = host, fpkg = fpkg, list = {}, step = 0 }, Randomizer)
    self.charset = { string.byte(R.charset, 1, -1) }; self.clen = #self.charset
    self.gathered = 0; self.done = 0; self.last = 0
    self.steps = R.steps; self.interval = R.interval; self.fa4 = R.a4; self.fa8 = R.a8; self.fac = R.ac; self.seq = R.seq
    self.count = 0
    return self
end
-- 0x577410: Strings with flag 0x400 (groups recursed)
function Randomizer:gather() for _ in next, NOJIT do end
    local n = 0
    local function walk(list) for _ in next, NOJIT do end
        for _, o in ipairs(list) do for _ in next, NOJIT do end
            if o.type == 2 and band(o.flags, 0x400) ~= 0 then if self:add(o) ~= 0 then n = n + 1 end end
            if o.type == 5 then walk(o.children) end
        end
    end
    walk(self.fpkg.roots)
    self.step = 0; self.gathered = 1; self.last = self.host.ticks; self.count = n
end
-- 0x59A850
function Randomizer:add(o) for _ in next, NOJIT do end
    local R = self.host.E.renderer
    local e = { obj = o, done = 0, just = u32(o.justification or 0), off = 0, restoreFlag = band(bnot(rshift(o.flags, 1)), 1), revealed = {}, shown = {} }
    local t = R:text(o)                                    -- 0x5918F0
    e.text = {}
    for i = 1, math.min(#t, 0x3FF) do for _ in next, NOJIT do end e.text[i] = t[i] end
    e.len = #e.text
    if e.len <= 0 then return 0 end
    if band(o.justification or 0, 3) ~= 0 then
        local sc = gF(o, 0x38)                             -- 0x570810 (String: data +0x38)
        local f = R:font(o.tex_hash or 0)
        if not f then notPorted("0x586240 without a font") end
        local w = maxLineWidth(R, f, e.text)
        if band(o.justification, 1) ~= 0 then w = f32(w * -0.5) elseif band(o.justification, 2) ~= 0 then w = -w else w = 0 end
        e.off = f32(w * sc)
        o.justification = u32(band(o.justification, bnot(3)))
        setPosition(o, { e.off, 0, 0 }, 1)
        o.flags = u32(bor(o.flags, 0x400000))
    end
    o.flags = u32(bor(o.flags, 2))
    self.list[#self.list + 1] = e
    return 1
end
-- 0x5932E0 (screen tick)
function Randomizer:tick() for _ in next, NOJIT do end
    if self.gathered == 0 then self:gather() end
    local H = self.host
    if self.done ~= 0 or self.step >= self.steps or not (self.interval <= f32((H.ticks - self.last) * S.TICK)) then return end
    self.last = H.ticks
    self.step = self.step + 1
    if self.done == 0 and self.step < self.steps then
        local all = 1
        for _, e in ipairs(self.list) do for _ in next, NOJIT do end
            if e.done == 0 then if self:scramble(e) ~= 0 then e.done = 1; self:restore(e) else all = 0 end end
        end
        self.done = all
    else
        for _, e in ipairs(self.list) do for _ in next, NOJIT do end if e.done == 0 then e.done = 1; self:restore(e) end end
    end
end
-- 0x588220 (sequential mode +0xB0 = 1); indices 0-based as the JS's (e.revealed[i] at [i + 1])
function Randomizer:scramble(e) for _ in next, NOJIT do end
    local H = self.host
    if self.seq == 0 then notPorted("string randomizer random mode (+0xB0 = 0)") end
    if self.steps < e.len then self.steps = e.len end
    local i = 0
    while e.revealed[i + 1] do for _ in next, NOJIT do end e.shown[i + 1] = e.text[i + 1]; i = i + 1 end
    if self.step % U.toi32(self.steps / e.len) == 0 then e.revealed[i + 1] = 1; e.shown[i + 1] = e.text[i + 1]; i = i + 1 end
    local r = 1
    while i < e.len do for _ in next, NOJIT do end
        r = 0
        local c = 0x20
        if self.fac == 0 or H:rand(self.fac) ~= 0 then c = self.charset[H:rand(self.clen) + 1] end
        e.shown[i + 1] = c
        i = i + 1
    end
    for k = #e.shown, e.len + 1, -1 do for _ in next, NOJIT do end e.shown[k] = nil end
    e.obj.runtimeText = S.ustr(e.shown)                    -- 0x5F8430 (raw text)
    e.obj.flags = u32(bor(e.obj.flags, 0x400000))
    return r
end
-- 0x577350
function Randomizer:restore(e) for _ in next, NOJIT do end
    local o = e.obj
    if e.restoreFlag ~= 0 then o.flags = u32(band(o.flags, bnot(2))) end
    o.justification = e.just
    setPosition(o, { -e.off, 0, 0 }, 1)
    o.runtimeText = S.ustr(e.text)
    o.flags = u32(bor(o.flags, 0x400000))
end
function Randomizer:finished() for _ in next, NOJIT do end return self.done ~= 0 or self.step >= self.steps end   -- 0x577490
S.Randomizer = Randomizer

-- ------------------------------------------------------------------ per-package remembered index (0x571340 / 0x571300)
local IndexTable = {}
IndexTable.__index = IndexTable
function IndexTable.new() for _ in next, NOJIT do end return setmetatable({ t = {} }, IndexTable) end
function IndexTable:set(name, v) for _ in next, NOJIT do end
    local h = fhash(name)
    for _, x in ipairs(self.t) do for _ in next, NOJIT do end if x.h == h then x.v = band(v, 0xFF); return end end
    if #self.t < 0x2E then self.t[#self.t + 1] = { h = h, v = band(v, 0xFF) } end
end
function IndexTable:get(name) for _ in next, NOJIT do end local h = fhash(name); for _, x in ipairs(self.t) do for _ in next, NOJIT do end if x.h == h then return x.v end end; return 0 end
S.IndexTable = IndexTable

-- ================================================================== state managers
-- Classes are metatables with __index chains (S.class); "super" calls name the base explicitly.
function S.class(base) for _ in next, NOJIT do end
    local c = {}
    c.__index = c
    if base then setmetatable(c, { __index = base }) end
    return c
end
local Manager = S.class()
S.Manager = Manager
-- 0x59AFE0(parent, entry mode)
function Manager.init(self, host, parent, entry) for _ in next, NOJIT do end
    self.host = host
    self.state = 0; self.entry = entry; self.nextId = -1; self.ret = -1; self.prev = -1; self.kind = 0
    self.screenName = ""; self.dialog = nil; self.retPending = 0; self.popToRoot = 0; self.screens = 0; self.wait = 0
    self.parent = parent; self.child = nil; self.pendingChild = nil; self.optStack = {}
    return self
end
function Manager.new(host, parent, entry) for _ in next, NOJIT do end return Manager.init(setmetatable({}, Manager), host, parent, entry) end
function Manager:active() for _ in next, NOJIT do end local m = self; while m.child and m.child.kind ~= -1 do for _ in next, NOJIT do end m = m.child end; return m end
-- ---- base virtuals (empty unless noted; 0x9D2420)
function Manager:vf10(id) for _ in next, NOJIT do end end
function Manager:vf1C() for _ in next, NOJIT do end notPorted("manager vf1C (pure)") end
-- vf20 0x59B2E0(screen): back through the option stack to the record of the current state, then screen vf10(id)
function Manager:vf20(screen) for _ in next, NOJIT do end
    local i
    for k, r in ipairs(self.optStack) do for _ in next, NOJIT do end if r.state == self.state then i = k; break end end
    if not i then return end
    local id = self.optStack[i].id
    for k = #self.optStack, i, -1 do for _ in next, NOJIT do end self.optStack[k] = nil end
    screen:vf10(id)
end
function Manager:vf28(h) for _ in next, NOJIT do end end
function Manager:vf2C(h) for _ in next, NOJIT do end end
function Manager:vf30() for _ in next, NOJIT do end end
function Manager:vf34(n) for _ in next, NOJIT do end end
function Manager:vf3C() for _ in next, NOJIT do end end
function Manager:vf44() for _ in next, NOJIT do end self.popToRoot = self.parent and 1 or 0; self.pendingChild = self.parent; self.kind = 3; self:transitionDone() end   -- 0x5ACA40
function Manager:vf48() for _ in next, NOJIT do end end
function Manager:vf4C() for _ in next, NOJIT do end end
function Manager:vf50(n) for _ in next, NOJIT do end return false end
function Manager:vf118(id, msg) for _ in next, NOJIT do end end
function Manager:vf54() for _ in next, NOJIT do end end
function Manager:vf58() for _ in next, NOJIT do end end
function Manager:vf5C() for _ in next, NOJIT do end end
function Manager:vf60() for _ in next, NOJIT do end end
function Manager:vf68(msg, idx) for _ in next, NOJIT do end return idx end            -- 0x59AD50
function Manager:vf70(id) for _ in next, NOJIT do end end
function Manager:vf74(id, fl) for _ in next, NOJIT do end end
for _, n in ipairs({ "vf78", "vf7C", "vf80", "vfDC", "vfE0", "vfE4", "vfE8", "vfEC", "vfFC", "vf100", "vf104", "vf10C", "vf114", "btnPress", "btnRelease" }) do for _ in next, NOJIT do end
    Manager[n] = function() for _ in next, NOJIT do end end
end
-- ---- transitions
-- 0x593750(package, state)
function Manager:showScreen(name, state) for _ in next, NOJIT do end
    self.prev = self.state; self.state = state; self:vf114()
    local H = self.host
    H:registryParam(name, 0)
    H.E:showPackage(name, H:padMask())
    self.screenName = name
end
-- 0x5A5360 -> 0x59B140(package, 0x2E76EDFB, state, n); 0x5A5340 passes 0x93E8A57C (the "back" exit)
function Manager:pushScreen(name, state, n, msg) for _ in next, NOJIT do end
    self.ret = state; self.wait = n; self.retPending = 1
    self.host:exitScreens(msg or 0x2E76EDFB)
    self.dialog = name
end
function Manager:backScreen(name, state, n) for _ in next, NOJIT do end self:pushScreen(name, state, n, 0x93E8A57C) end
-- 0x5A52B0(child, state, n)
function Manager:pushChild(child, state, n) for _ in next, NOJIT do end
    self.prev = self.state; self.state = state; self:vf114()
    self.wait = n; self.pendingChild = child
    self.host:exitScreens(0x2E76EDFB)
end
function Manager:returnTo(state) for _ in next, NOJIT do end self.ret = state; self.retPending = 1; self.host:exitScreens(0x2E76EDFB) end   -- 0x5A53C0
function Manager:returnBack(state) for _ in next, NOJIT do end self.ret = state; self.retPending = 1; self.host:exitScreens(0x93E8A57C) end -- 0x5A53A0
function Manager:popToParent() for _ in next, NOJIT do end self.pendingChild = self.parent; self.kind = 3; self:transitionDone() end      -- 0x5A52F0
function Manager:popWith(n) for _ in next, NOJIT do end self.nextId = n; self.pendingChild = self.parent; self.kind = 3; self:transitionDone() end   -- 0x5B2FD0
function Manager:setState(s) for _ in next, NOJIT do end self.prev = self.state; self.state = s; self:vf114(); self:vf10C() end            -- 0x579C10
-- 0x59B1B0
function Manager:transitionDone() for _ in next, NOJIT do end
    if self.retPending ~= 0 then local p = self.state; self.state = self.ret; self.retPending = 0; self.prev = p; self:vf114() end
    if self.dialog == nil then
        if self.kind == 1 then self.kind = 0; self:vf10C(); return end
        if self.kind ~= 3 or self.screens < 1 then
            local c = self.pendingChild
            if not c then return end
            if c ~= self.parent then
                self.wait = self.wait - 1
                if self.wait < 1 then self.pendingChild = nil; self.child = c; self:vf30(); c:vf1C(); return end   -- 0x579C80
                self.host:exitScreens(0x93E8A57C)
                return
            end
            self.pendingChild = nil; self.kind = -1
            if self.popToRoot == 0 then                    -- 0x579370(+0xC)
                self.parent:dropChild()
                self.parent:vf34(self.nextId)
                if self.parent.state == -1 then self.parent.state = self.parent.prev; self.parent.prev = -1 end
            else notPorted("0x579440 (pop to the root)") end
            self:vf4C()
            return
        end
    else
        self.wait = self.wait - 1
        if self.wait < 1 then
            local n = self.dialog
            self.dialog = nil
            self.host:registryParam(n, 0)
            self.host.E:showPackage(n, self.host:padMask())
            self.screenName = n
            return
        end
    end
    self.host:exitScreens(0x93E8A57C)
end
-- 0x579180(1): the child is deleted (deferred in the game through 0x561590 / 0x66CAE0)
function Manager:dropChild() for _ in next, NOJIT do end local c = self.child; self.child = nil; if c and c.destroy then c:destroy() end end
end
