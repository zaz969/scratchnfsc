--@name NFSC FEng engine
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_feng.js (track evaluator) + nfsc_fengine.js (FEng engine and the game's FE
-- renderer), SPEC.md 25.2-25.4. The JS is the reference (tools/parity.py --hud compares the poly lists).
-- Track evaluator 0x5F4FC0 (keys 0x5EA1E0 / 0x5EA190 / 0x5E8A40), slerp 0x5F06A0, the per-track dispatch of
-- 0x5FBDF0 / 0x5FA910, the loader's INIT pass 0x600230; engine tick 0x600C90, messages 0x5FCAA0, package ops 0x6007C0,
-- object update 0x5FCDC0 / apply 0x5FA2D0 / events 0x5F7B90 / responses 0x5F7260, input pass 0x5FD770, mouse pass
-- 0x5F6F90; render 0x5F9E40 with the client cFEng (vtable 0x9D0610) and renderer cFEngRender (Image 0x599370, CBV
-- 0x5995E0, MultiImage 0x598EF0, String 0x5A17A0 / 0x599CC0, FE poly 0x71C770). The JS's comments cite every rule.
-- Object data blocks are 32-bit words (raw[k + 1] = the dword at byte offset 4k) read as int32 / uint32 / f32 exactly
-- as the JS's DataView; text is arrays of UTF-16 code units (the JS's string char codes).

local U = require("nfsc_util.lua")
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bxor, bnot, lshift, rshift, arshift, tobit = bit.band, bit.bor, bit.bxor, bit.bnot, bit.lshift, bit.rshift, bit.arshift, bit.tobit
local floor, sqrt = math.floor, math.sqrt

local M = {}
local C, TYPES, CAM

-- ------------------------------------------------------------------ raw words
-- data_raw (hex of little-endian dwords) -> unsigned words: one tonumber per word, byte-swapped. The words of each
-- hex text are kept (an open copies them: objects write their own), so reopening a screen parses nothing.
local RAW_KEEP = 40000
local rawCache, rawCount = {}, 0
local bswap, sub = bit.bswap, string.sub
local function parseHex(h) for _ in next, NOJIT do end
    local w, n = {}, 0
    for i = 1, #h - 7, 8 do for _ in next, NOJIT do end
        n = n + 1
        w[n] = bswap(tonumber(sub(h, i, i + 7), 16)) % 4294967296
    end
    return w
end
local function rawFromHex(h) for _ in next, NOJIT do end
    if not h then return {} end
    local c = rawCache[h]
    if not c then
        if rawCount >= RAW_KEEP then rawCache, rawCount = {}, 0 end
        c = parseHex(h); rawCache[h] = c; rawCount = rawCount + 1
    end
    local w = {}
    for i = 1, #c do for _ in next, NOJIT do end w[i] = c[i] end
    return w
end
-- the words of these package objects parsed ahead (the menu's prefetch)
function M.warmRaw(objects) for _ in next, NOJIT do end for _, oj in ipairs(objects) do for _ in next, NOJIT do end local h = oj.data_raw; if h and not rawCache[h] then rawFromHex(h) end end end
local function gU(o, off) for _ in next, NOJIT do end return o.raw[off / 4 + 1] or 0 end
local function gI(o, off) for _ in next, NOJIT do end local v = o.raw[off / 4 + 1] or 0; if v >= 2147483648 then return v - 4294967296 end return v end
local function gF(o, off) for _ in next, NOJIT do end return U.bitsF32(o.raw[off / 4 + 1] or 0) end
local function sI(o, off, v) for _ in next, NOJIT do end local k = off / 4 + 1; if k <= #o.raw then o.raw[k] = u32(v) end end
local function sF(o, off, v) for _ in next, NOJIT do end local k = off / 4 + 1; if k <= #o.raw then o.raw[k] = U.f32Bits(v) end end
M.gU, M.gI, M.gF, M.sI, M.sF = gU, gI, gF, sI, sF

-- UTF-8 (the decoded JSON) -> UTF-16 code units (the JS's string)
local function codes(s) for _ in next, NOJIT do end
    local out, i, n = {}, 1, #s
    while i <= n do for _ in next, NOJIT do end
        local c = string.byte(s, i)
        local cp, len
        if c < 0x80 then cp, len = c, 1
        elseif c < 0xE0 then cp, len = (c % 0x20) * 64 + string.byte(s, i + 1) % 64, 2
        elseif c < 0xF0 then cp, len = (c % 0x10) * 4096 + (string.byte(s, i + 1) % 64) * 64 + string.byte(s, i + 2) % 64, 3
        else cp, len = (c % 8) * 262144 + (string.byte(s, i + 1) % 64) * 4096 + (string.byte(s, i + 2) % 64) * 64 + string.byte(s, i + 3) % 64, 4 end
        if cp >= 0x10000 then
            cp = cp - 0x10000
            out[#out + 1] = 0xD800 + floor(cp / 1024); out[#out + 1] = 0xDC00 + cp % 1024
        else out[#out + 1] = cp end
        i = i + len
    end
    return out
end
M.codes = codes

-- ------------------------------------------------------------------ the track evaluator (nfsc_feng.js)
function M.init(index, camera) for _ in next, NOJIT do end
    C = index.exe.consts
    TYPES = index.exe.types
    CAM = camera
    CAM.setTables(index.exe.trig)
end
local function INT_PARAM(pt) for _ in next, NOJIT do end return pt == 0 or pt == 1 or pt == 6 or pt == 7 end

-- 0x5EA1E0: first key whose time >= t, else the last (0-based; -1 when the track has no delta keys)
local function findKey(tr, t) for _ in next, NOJIT do end
    local ks = tr.keys
    if #ks == 0 then return -1 end
    local i = 0
    while i + 1 < #ks and ks[i + 1].time < t do for _ in next, NOJIT do end i = i + 1 end
    return i
end
-- 0x5EA190: as 0x5EA1E0, but a negative time gives the base key node (track +8)
local function findKeyOrBase(tr, t) for _ in next, NOJIT do end
    if t < 0 then return "base" end
    local i = findKey(tr, t)
    if i < 0 then return "base" end
    return i
end
local function keyAt(tr, i) for _ in next, NOJIT do end if i == "base" then return tr.base end return tr.keys[i + 1] end

-- 0x5E8580: this (a) times b
local function qmul(a, b) for _ in next, NOJIT do end
    return { f32(b[4] * a[1] + a[4] * b[1] + (a[2] * b[3] - b[2] * a[3])),
             f32(b[2] * a[4] + b[4] * a[2] + (b[1] * a[3] - a[1] * b[3])),
             f32(b[4] * a[3] + a[4] * b[3] + (b[2] * a[1] - a[2] * b[1])),
             f32(b[4] * a[4] - (b[3] * a[3] + b[2] * a[2] + b[1] * a[1])) }
end
-- 0x5EEC40
local function qnorm(q) for _ in next, NOJIT do end
    local inv = f32(C.ONE / sqrt(q[4] * q[4] + q[3] * q[3] + q[2] * q[2] + q[1] * q[1]))
    if C.EPS < inv then return { f32(inv * q[1]), f32(inv * q[2]), f32(inv * q[3]), f32(inv * q[4]) } end
    return { 0, 0, 0, 1 }
end
-- 0x46DCD0: sin of radians through the u16 sine 0x46DC30
local function sinRad(r) for _ in next, NOJIT do end return f32(CAM.sin16(trunc(r * C.RAD_U16))) end
-- 0x5F06A0(q1, q2, t, base, out)
local function slerp(q1, q2, t, base) for _ in next, NOJIT do end
    local l = { q2[1], q2[2], q2[3], q2[4] }
    local dot = f32(l[2] * q1[2] + l[4] * q1[4] + l[3] * q1[3] + l[1] * q1[1])
    if dot < C.ZERO then dot = -dot; l = { -l[1], -l[2], -l[3], -l[4] } end
    local r
    if C.SLERP_LIN <= dot then
        -- bug-compatible: the lerp uses the key as passed in, not the negated copy
        r = qnorm({ f32((q2[1] - q1[1]) * t + q1[1]), f32((q2[2] - q1[2]) * t + q1[2]), f32((q2[3] - q1[3]) * t + q1[3]), f32((q2[4] - q1[4]) * t + q1[4]) })
    else
        local s16 = arshift(lshift(CAM.asin16(dot), 16), 16)   -- short result of 0x46DE10
        local th = f32(band(0x4000 - s16, 0xffff) * C.U16_RAD)
        local s, a, b = sinRad(th), sinRad(f32(th * t)), sinRad(f32((C.ONE - t) * th))
        local inv = f32(C.ONE / s)
        r = {}
        for i = 1, 4 do for _ in next, NOJIT do end r[i] = f32((f32(a * l[i]) + f32(b * q1[i])) * inv) end
    end
    return qmul(r, base)
end
M.qmul, M.qnorm, M.slerp = qmul, qnorm, slerp

local function copyList(v) for _ in next, NOJIT do end local o = {}; for i = 1, #v do for _ in next, NOJIT do end o[i] = v[i] end; return o end
-- 0x5F4FC0(track, time, out)
local function evalLinear(tr, t) for _ in next, NOJIT do end
    local pt, base = tr.param_type, tr.base.v
    local f, k, p = 0, -1, -1
    local len = tr.length
    if #tr.keys == 0 then return copyList(base) end
    local act = band(tr.action, 0x7f)
    if act == 0 then
        k = findKey(tr, t)
        p = k > 0 and k - 1 or -1
        local kt = tr.keys[k + 1].time
        if p < 0 then f = 1
        elseif t < kt then
            local gap = f32(kt - tr.keys[p + 1].time)
            f = gap <= C.EPS and 0 or f32((t - tr.keys[p + 1].time) / gap)
        else f = 1 end
    elseif act == 1 then
        local kk = findKey(tr, t)
        local kt = tr.keys[kk + 1].time
        if kt < t then
            k = 0; p = kk                                   -- wrap from the last key to the first (0x5E8A40)
            local gap = f32(len + tr.keys[1].time - kt)
            f = gap <= C.EPS and 0 or f32((t - kt) / gap)
        else
            k = kk
            if kt == t then f = 0; p = kk
            elseif kk == 0 then
                p = findKeyOrBase(tr, len)
                local i8 = len - keyAt(tr, p).time
                local gap = f32(i8 + kt)
                f = gap <= C.EPS and 0 or f32((i8 + t) / gap)
            else
                p = kk - 1
                local gap = f32(kt - tr.keys[p + 1].time)
                f = gap <= C.EPS and 0 or f32((t - tr.keys[p + 1].time) / gap)
            end
        end
    elseif act == 2 then
        error("FEng ping-pong track (action 2) reached: the game dereferences a null key here")
    else return copyList(base) end
    local A = nil
    if p == "base" or p >= 0 then A = keyAt(tr, p).v end
    local B = keyAt(tr, k).v
    if f ~= C.ZERO and f ~= C.ONE then
        if pt == 1 then return { tobit(trunc((B[1] - A[1]) * f + C.HALF) + base[1] + A[1]) }
        elseif pt == 2 then return { f32((B[1] - A[1]) * f + A[1] + base[1]) }
        elseif pt == 3 or pt == 4 then
            local o = {}
            for i = 1, #B do for _ in next, NOJIT do end o[i] = f32((B[i] - A[i]) * f + A[i] + base[i]) end
            return o
        elseif pt == 5 then return slerp(A, B, f, base)
        elseif pt == 6 then
            local o = {}
            for i = 1, #B do for _ in next, NOJIT do end o[i] = tobit(trunc((B[i] - A[i]) * f + C.HALF) + base[i] + A[i]) end
            return o
        end
        return nil
    end
    local V
    if f == C.ZERO then V = A else V = B end
    if V == nil then error("FEng track: null key at factor 0") end
    if pt == 1 then return { tobit(base[1] + V[1]) }
    elseif pt == 2 then return { f32(base[1] + V[1]) }
    elseif pt == 3 or pt == 4 then
        local o = {}
        for i = 1, #V do for _ in next, NOJIT do end o[i] = f32(base[i] + V[i]) end
        return o
    elseif pt == 5 then return qmul(V, base)
    elseif pt == 6 then
        local o = {}
        for i = 1, #V do for _ in next, NOJIT do end o[i] = tobit(base[i] + V[i]) end
        return o
    end
    return nil
end
-- 0x5FBDF0 / 0x5FA910 dispatch on the interp type (track +2)
local function evalTrack(tr, t) for _ in next, NOJIT do end
    if tr.interp == 0 then error("FEng step track (interp 0, 0x5F0A10) reached: none in this install") end
    if tr.interp == 1 or tr.interp == 3 then return evalLinear(tr, t) end
    return nil
end
M.evalTrack = evalTrack

-- ------------------------------------------------------------------ objects
local Obj = {}
Obj.__index = Obj
local function newObj(j) for _ in next, NOJIT do end
    local o = setmetatable({}, Obj)
    for k, v in pairs(j) do for _ in next, NOJIT do end o[k] = v end
    o.raw = rawFromHex(j.data_raw)
    o.data_raw = nil
    o.children = {}
    o.scripts = o.scripts or {}
    o.responders = o.responders or {}
    return o
end
-- write a track result at its field offset (dwords), as the evaluators write into object +0x2C
function Obj:store(offsetDw, pt, vals) for _ in next, NOJIT do end
    for i = 1, #vals do for _ in next, NOJIT do end
        local k = offsetDw + i
        if k > #self.raw then return end
        if INT_PARAM(pt) then self.raw[k] = u32(vals[i]) else self.raw[k] = U.f32Bits(vals[i]) end
    end
end
function Obj:script(id) for _ in next, NOJIT do end
    id = u32(id)
    for _, s in ipairs(self.scripts) do for _ in next, NOJIT do end if u32(s.id) == id then return s end end
    return nil
end
-- property values by name, decoded from the data block with the registered property list (0x5FAF80)
function Obj:prop(name) for _ in next, NOJIT do end
    local p
    for _, q in ipairs(U.key(TYPES, tostring(self.type)).props) do for _ in next, NOJIT do end if q[1] == name then p = q; break end end
    if not p then return nil end
    local pt, sz, off = p[2], p[3], p[4]
    local out = {}
    for o = off, off + sz - 4, 4 do for _ in next, NOJIT do end out[#out + 1] = INT_PARAM(pt) and gI(self, o) or gF(self, o) end
    return out
end
M.Obj, M.newObj = Obj, newObj

local INIT = 0x1744B3
M.INIT, M.INIT_SCRIPT = INIT, INIT
local T_BROADCAST, T_CLIENT, T_ALLPKG, T_PKGRESP, T_PKG, T_CLIENT2, T_ENGINE = 0, 0xFFFFFFFF, 0xFFFFFFFE, 0xFFFFFFFD, 0xFFFFFFFC, 0xFFFFFFFB, 0xFFFFFFFA
M.T_BROADCAST, M.T_CLIENT, M.T_ALLPKG, M.T_PKGRESP, M.T_PKG, M.T_CLIENT2, M.T_ENGINE = T_BROADCAST, T_CLIENT, T_ALLPKG, T_PKGRESP, T_PKG, T_CLIENT2, T_ENGINE
local MSG_FOCUS_LOST, MSG_FOCUS_GAINED, MSG_SET_FOCUS, MSG_INPUT_ON, MSG_INPUT_OFF = 0x55D1E635, 0xABC08912, 0x1B3909AA, 0x59BED120, 0x5D4CE32D

-- ------------------------------------------------------------------ matrices (row-major, p' = p.M, 1-based 16-arrays)
local function ident() for _ in next, NOJIT do end return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
-- D3DXMatrixMultiply(out, a, b) = a*b (0x70E040), stored f32
local function mul(a, b) for _ in next, NOJIT do end
    local o = {}
    for r = 0, 3 do for _ in next, NOJIT do end
        local r4 = r * 4
        local a0, a1, a2, a3 = a[r4 + 1], a[r4 + 2], a[r4 + 3], a[r4 + 4]
        for c = 1, 4 do for _ in next, NOJIT do end o[r4 + c] = f32(a0 * b[c] + a1 * b[4 + c] + a2 * b[8 + c] + a3 * b[12 + c]) end
    end
    return o
end
-- 0x5F1C00(dst, a, b) = b*a
local function mul5f1c(a, b) for _ in next, NOJIT do end return mul(b, a) end
-- 0x5EB560: out = p.M (with translation)
local function xform(Mx, p) for _ in next, NOJIT do end
    return { f32(Mx[1] * p[1] + Mx[5] * p[2] + Mx[9] * p[3] + Mx[13]),
             f32(Mx[6] * p[2] + Mx[2] * p[1] + Mx[10] * p[3] + Mx[14]),
             f32(Mx[7] * p[2] + Mx[3] * p[1] + Mx[11] * p[3] + Mx[15]) }
end
-- 0x5EB430 (engine, groups): quaternion -> rotation matrix
local function quatMatEngine(q) for _ in next, NOJIT do end
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local x2, y2, z2 = f32(x + x), f32(y + y), f32(z + z)
    local xx, xw = f32(x2 * x), f32(x2 * w)
    local m = ident()
    m[1] = f32(1 - (z2 * z + y2 * y))
    m[5] = f32(y2 * x - z2 * w); m[9] = f32(y2 * w + z2 * x)
    m[2] = f32(z2 * w + y2 * x); m[6] = f32(1 - (z2 * z + xx)); m[10] = f32(z2 * y - xw)
    m[3] = f32(z2 * x - y2 * w); m[7] = f32(xw + z2 * y); m[11] = f32(1 - (y2 * y + xx))
    return m
end
-- 0x4780B0 (renderer): the same matrix with the game's other operation order
local function quatMatRender(q) for _ in next, NOJIT do end
    local x, y, z, w = q[1], q[2], q[3], q[4]
    local x2, y2, z2 = f32(x + x), f32(y + y), f32(z + z)
    local xw = f32(x2 * w)
    local m = ident()
    m[1] = f32((1 - y2 * y) - z2 * z)
    m[5] = f32(y2 * x - z2 * w); m[9] = f32(y2 * w + z2 * x)
    m[2] = f32(z2 * w + y2 * x)
    local a = f32(1 - x2 * x)
    m[6] = f32(a - z2 * z); m[10] = f32(z2 * y - xw)
    m[3] = f32(z2 * x - y2 * w); m[7] = f32(xw + z2 * y); m[11] = f32(a - y2 * y)
    return m
end
-- NFSCHDContentSupport.asi HDFontSupport (on: the plugin's ini reader defaults to "1"): FONT_NFS_BOD 256 x 256,
-- _TIT 512 x 256, _MOV 512 x 512; any other texture keeps its header size (the JS's notes)
local function hdSize(tx) for _ in next, NOJIT do end
    local n = tx.name or ""
    if string.sub(n, 1, 8) == "FONT_NFS" then
        local k = string.sub(n, 9, 12)
        if k == "_BOD" then return 256, 256 end
        if k == "_TIT" then return 512, 256 end
        if k == "_MOV" then return 512, 512 end
    end
    return tx.width, tx.height
end
M.ident, M.mul, M.mul5f1c, M.xform, M.quatMatEngine, M.quatMatRender, M.hdSize = ident, mul, mul5f1c, xform, quatMatEngine, quatMatRender, hdSize

local function find(list, pred) for _ in next, NOJIT do end for _, x in ipairs(list) do for _ in next, NOJIT do end if pred(x) then return x end end return nil end
local function hasResp(list, msg) for _ in next, NOJIT do end msg = u32(msg); for _, r in ipairs(list) do for _ in next, NOJIT do end if u32(r.msg) == msg then return r end end return nil end

-- 0x5E9E40(mask, dt): previous = current, current = mask; a held button's timer grows by dt, a new press resets it
local Pad = {}
Pad.__index = Pad
function Pad.new() for _ in next, NOJIT do end local p = setmetatable({ prev = 0, cur = 0, t = {} }, Pad); for k = 0, 31 do for _ in next, NOJIT do end p.t[k] = 0 end; return p end
function Pad:update(mask, dt) for _ in next, NOJIT do end
    self.prev = self.cur; self.cur = u32(mask)
    for k = 0, 31 do for _ in next, NOJIT do end
        local b = lshift(1, k)
        if band(self.cur, b) ~= 0 then self.t[k] = band(self.prev, b) ~= 0 and u32(self.t[k] + dt) or 0 end
    end
end
function Pad:holdTime(mask) for _ in next, NOJIT do end                                -- 0x5E9EF0: the smallest timer of the set bits
    local t = 0xFFFFFFFF
    for k = 0, 31 do for _ in next, NOJIT do end if band(mask, lshift(1, k)) ~= 0 and self.t[k] <= t then t = self.t[k] end end
    return u32(t)
end
-- 0x5EB7E0(state, dt): the engine's mouse record (the JS's notes)
local Mouse = {}
Mouse.__index = Mouse
function Mouse.new() for _ in next, NOJIT do end return setmetatable({ x = 0, y = 0, wheel = 0, prev = 0, cur = 0, t = { [0] = 0, 0, 0 }, moved = 0 }, Mouse) end
function Mouse:update(st, dt) for _ in next, NOJIT do end
    self.moved = (st.x == self.x and st.y == self.y) and 0 or 1
    self.x = st.x; self.y = st.y; self.wheel = st.wheel
    self.prev = self.cur; self.cur = band(st.buttons, 0xFFFF)
    for k = 0, 2 do for _ in next, NOJIT do end
        local b = lshift(1, k)
        if band(self.cur, b) ~= 0 then self.t[k] = band(self.prev, b) ~= 0 and tobit(self.t[k] + dt) or 0 end
    end
end
M.Pad, M.Mouse = Pad, Mouse

-- forward declarations
local Package, Client, Renderer, skip

-- ------------------------------------------------------------------ engine
local Engine = {}
Engine.__index = Engine
M.Engine = Engine
function Engine.new(data) for _ in next, NOJIT do end
    local E = setmetatable({}, Engine)
    E.data = data                      -- {index, packages: name -> json, fonts, strings, tex}
    E.packages = {}                    -- engine +0xE0 list, sorted by priority (+0x1C)
    E.queue = {}                       -- +0x4118 message queue
    E.pkgOps = {}                      -- +0x4128 deferred package ops
    E.running = 1; E.input = 0; E.keepNames = 1; E.keepScriptNames = 1; E.rendered = 0
    E.client = Client.new(E)
    E.renderer = Renderer.new(E)
    E.slotCounter = 0
    E.pads = { Pad.new() }; E.padSource = nil
    E.mouse = Mouse.new(); E.mouseSource = nil
    E.take, E.pressFocus = {}, {}
    for b = 0, 0x12 do for _ in next, NOJIT do end E.take[b] = 0 end
    E.consumed, E.repeatOld, E.repeatNew, E.wrap = 0, 0, 0, 0
    return E
end
function Engine:G() for _ in next, NOJIT do end return self.rendered ~= 0 and 0 or -1 end   -- DAT_00A60DA8 = (engine +0x5254 != 0) - 1

-- 0x5FD770(pkg): button edges -> messages (focus object first, else the package), directions with repeat and focus
-- navigation (0x5F48F0)
function Engine:inputPass(pkg) for _ in next, NOJIT do end
    local T = self.data.index.exe.input
    local pads = {}
    for i, p in ipairs(self.pads) do for _ in next, NOJIT do end if band(pkg.mask, lshift(1, i - 1)) ~= 0 then pads[#pads + 1] = { p = p, i = i - 1 } end end
    local hold, pb, rb, hb = {}, {}, {}, {}
    for b = 0, 0x12 do for _ in next, NOJIT do end hold[b] = 0; pb[b] = 0; rb[b] = 0; hb[b] = 0 end
    local P, R, H = 0, 0, 0
    local function scan(b, bt, sel) for _ in next, NOJIT do end
        for _, x in ipairs(pads) do for _ in next, NOJIT do end
            local p, i = x.p, x.i
            local c, o = band(p.cur, bt) == bt, band(p.prev, bt) == bt
            if c and not o then P = bor(P, sel); pb[b] = bor(pb[b], lshift(1, i)) end
            if not c and o then R = bor(R, sel); rb[b] = bor(rb[b], lshift(1, i)) end
            if c and o then H = bor(H, sel); local t = p:holdTime(bt); hold[b] = t < hold[b] and hold[b] or t; hb[b] = bor(hb[b], lshift(1, i)) end
        end
    end
    local function respTo(o, msg) for _ in next, NOJIT do end return o and hasResp(o.responders, msg) ~= nil end
    local function sendTo(msg, bits) for _ in next, NOJIT do end
        local f = pkg.focus
        if respTo(f, msg) then self:send(msg, nil, pkg, f, bits); self:send(msg, f, pkg, T_CLIENT2, bits); return end
        if hasResp(pkg.responders, msg) then self:send(msg, nil, pkg, T_PKGRESP, bits); self:send(msg, nil, pkg, T_CLIENT2, bits) end
    end
    for b = 4, 0x12 do for _ in next, NOJIT do end
        if pkg.inputOn == 0 then break end
        local bt = lshift(1, b)
        P, R, H = 0, 0, 0
        scan(b, bt, bt)
        if b == 4 and pkg.p17 ~= 0 then                       -- pkg +0x17: button 6 (0x40) also acts as button 4
            for _, x in ipairs(pads) do for _ in next, NOJIT do end
                local p, i = x.p, x.i
                local c, o = band(p.cur, 0x40) ~= 0, band(p.prev, 0x40) ~= 0
                if c and not o then P = bor(P, 0x10); pb[4] = bor(pb[4], lshift(1, i)) end
                if not c and o then R = bor(R, 0x10); rb[4] = bor(rb[4], lshift(1, i)) end
                if c and o then H = bor(H, 0x10); local t = p:holdTime(0x40); if hold[4] <= t then hold[4] = t end; hb[4] = bor(hb[4], lshift(1, i)) end
            end
        end
        if P ~= 0 or R ~= 0 or H ~= 0 then
            local f = pkg.focus
            local kind = T.kind[b - 4 + 1]                      -- 0x5FE2F4 index bytes: 0 button 4, 1 press, 2 held+press
            if kind == 0 then
                if band(P, 0x10) ~= 0 then                       -- 5FDA8C: focus 0x0C407210, else package 0x406415E3
                    self.pressFocus[4] = f
                    if respTo(f, 0x0C407210) then self:send(0x0C407210, nil, pkg, f, pb[4]); self:send(0x0C407210, f, pkg, T_CLIENT2, pb[4])
                    elseif hasResp(pkg.responders, 0x406415E3) then self:send(0x406415E3, nil, pkg, T_PKGRESP, pb[4]); self:send(0x406415E3, nil, pkg, T_CLIENT2, pb[4]) end
                end
            else
                if kind == 2 and band(H, bt) ~= 0 then sendTo(T.held[b + 1], hb[b]) end
                if band(P, bt) ~= 0 then self.pressFocus[b] = f; sendTo(T.press[b + 1], pb[b]) end
            end
            if band(R, bt) ~= 0 then                            -- 5FDCCA
                local msg = b == 4 and 0x936A6A7F or T.release[b + 1]
                if self.pressFocus[b] == f and f then
                    self.pressFocus[b] = nil
                    if respTo(f, msg) then self:send(msg, nil, pkg, f, rb[b]); self:send(msg, f, pkg, T_CLIENT2, rb[b]) end
                end
                if hasResp(pkg.responders, msg) then self:send(msg, nil, pkg, T_PKGRESP, rb[b]); self:send(msg, nil, pkg, T_CLIENT2, rb[b]) end
            end
            if #self.queue > 0 then self:pump() end
        end
    end
    -- directions 0..3
    P = 0
    for b = 0, 3 do for _ in next, NOJIT do end
        if pkg.inputOn == 0 then break end
        local bt = lshift(1, b)
        R, H = 0, 0
        scan(b, bt, bt)
    end
    for k = 0, 7 do for _ in next, NOJIT do end
        if pkg.inputOn == 0 then return end
        local cmb = T.combo[k + 1]
        local a, b2, idx = cmb[1], cmb[2], cmb[3]
        local t, press, bits
        if b2 == 0xFF then t = hold[a]; bits = bor(pb[a], hb[a]); press = band(rshift(P, a), 1)
        else
            t = hold[a] <= hold[b2] and hold[a] or hold[b2]
            bits = bor(band(pb[a], pb[b2]), band(hb[a], hb[b2]))
            press = band(band(rshift(P, a), rshift(P, b2)), 1)
        end
        local kb = lshift(1, k)
        local th = band(self.repeatOld, kb) ~= 0 and 0x78 or 0x140
        local fire = false
        if th <= t then fire = true; if t ~= 0 then self.repeatNew = bor(self.repeatNew, kb) end
        elseif press ~= 0 then if t == 0 then fire = true end
        elseif t == 0 then self.repeatNew = band(self.repeatNew, bnot(kb)) end
        if not fire then
            if #self.queue > 0 then self:pump() end
        else
            self.take[a] = th; hold[a] = 0; self.consumed = bor(self.consumed, lshift(1, a))
            if b2 ~= 0xFF then self.take[b2] = th; hold[b2] = 0; self.consumed = bor(self.consumed, lshift(1, b2)) end
            local msg = T.dir[idx + 1]
            local f = pkg.focus
            if not f then
                if hasResp(pkg.responders, msg) then self:send(msg, nil, pkg, T_PKGRESP, bits); self:send(msg, nil, pkg, T_CLIENT2, bits) end
                return
            end
            local nf = nil
            local r = hasResp(f.responders, msg)
            if r then self:send(msg, nil, pkg, f, bits) end
            if band(f.flags, 0x80000) == 0 then
                local has104 = false
                if r then for _, x in ipairs(r.responses) do for _ in next, NOJIT do end if u32(x.id) == 0x104 then has104 = true end end end
                if not r or not has104 then nf = self:navigate(pkg, f, idx) end
            end
            if not r then self:send(msg, nil, pkg, T_PKGRESP, bits) end
            self:send(msg, f, pkg, T_CLIENT2, bits)
            if not nf then return end
            for bb = 4, 0x12 do for _ in next, NOJIT do end                              -- releases owed to the old focus
                if self.pressFocus[bb] then
                    self.pressFocus[bb] = nil
                    local m2 = bb == 4 and 0x936A6A7F or T.release[bb + 1]
                    if respTo(f, m2) then self:send(m2, nil, pkg, f, rb[bb]); self:send(m2, f, pkg, T_CLIENT2, rb[bb]) end
                end
            end
            if pkg.focus then self:send(0x55D1E635, nil, pkg, pkg.focus, 0); self:send(0x55D1E635, pkg.focus, pkg, T_CLIENT2, 0) end
            self:send(0xABC08912, nil, pkg, nf, 0); self:send(0xABC08912, nf, pkg, T_CLIENT2, 0)
            pkg.focus = nf
            return
        end
    end
end
-- 0x5EF010: an object's screen position (slot matrix applied to its position) or its position
function Engine:screenPos(o) for _ in next, NOJIT do end
    local p = { gF(o, 0x1C), gF(o, 0x20), gF(o, 0x24) }
    if o.slot ~= 0 and self.renderer.slots[o.slot] then local q = xform(self.renderer.slots[o.slot].M, p); return { q[1], q[2] } end
    return { p[1], p[2] }
end
-- 0x5F48F0(focus, dir, client, wrap): over the package's button table (+0x90, flag 0x10000000 objects)
function Engine:navigate(pkg, f, dir) for _ in next, NOJIT do end
    local T = self.data.index.exe.input
    local p0 = self:screenPos(f)
    local best, bi = 1e30, -1
    local btns = pkg.buttons
    for w = 0, 4 do for _ in next, NOJIT do end
        if not (w ~= 0 and band(T.wrapFlags[w + 1], self.wrap) == 0) then
            local sx, sy = f32(p0[1] + T.wrap[w + 1][1]), f32(p0[2] + T.wrap[w + 1][2])
            for i, o in ipairs(btns) do for _ in next, NOJIT do end
                if band(o.flags, 0x4000000) == 0 and o ~= f then
                    local q = self:screenPos(o)
                    local dx, dy = f32(q[1] - sx), f32(q[2] - sy)
                    local dist = f32(sqrt(dx * dx + dy * dy))
                    if 1e-4 <= dist then
                        local al = f32(f32(dx * f32(1 / dist)) * T.dirs[dir + 1][1] + dy * f32(1 / dist) * T.dirs[dir + 1][2])
                        if 0 <= al then al = f32(al * al) end
                        local sc = 1500
                        if 0.25 <= al then sc = f32((1 - al) * 200 + dist) end
                        if sc < best then best = sc; bi = i end
                    end
                end
            end
        end
    end
    if best < 1500 then return btns[bi] end
    return nil
end
-- 0x6005F0(name, priority, user mask, param4): load (or reuse) and insert a package
function Engine:openPackage(name, priority, mask, p4) for _ in next, NOJIT do end
    local j = self.data.packages[name]
    if not j then error("FEng package not loaded: " .. tostring(name)) end
    -- each open is its own copy (keys are rebased); the chip may hand over one it copied ahead (spareCopy)
    local c = self.spareCopy and self.spareCopy(name, j)
    local pkg = Package.new(self, c or U.deepCopy(j))
    if self.onPackageLoaded then self.onPackageLoaded(pkg) end
    pkg.mask = u32(mask or 0)
    pkg.priority = band(priority or 0, 0xFF)
    pkg.active = self.running
    pkg.p18 = p4 or 0
    self.client:packageOpened(pkg)                         -- vf0xC 0x5912A0
    self:insertPackage(pkg)                                -- 0x5ED280
    return pkg
end
function Engine:insertPackage(pkg) for _ in next, NOJIT do end
    local i = #self.packages
    while i > 0 and self.packages[i].priority > pkg.priority do for _ in next, NOJIT do end i = i - 1 end
    table.insert(self.packages, i + 1, pkg)
end
function Engine:closePackage(pkg) for _ in next, NOJIT do end
    for i = #self.packages, 1, -1 do for _ in next, NOJIT do end if self.packages[i] == pkg then table.remove(self.packages, i) end end
end
function Engine:topWithMask() for _ in next, NOJIT do end
    for i = #self.packages, 1, -1 do for _ in next, NOJIT do end if self.packages[i].mask ~= 0 then return self.packages[i] end end
    return nil
end
function Engine:opMask(top, mask) for _ in next, NOJIT do end
    if top then if mask == 0 then mask = top.mask end; top.savedMask = top.mask; top.mask = 0; return u32(mask) end
    for i = #self.pkgOps, 1, -1 do for _ in next, NOJIT do end if band(self.pkgOps[i].flags, 2) ~= 0 then if mask ~= 0 then return u32(mask) end return self.pkgOps[i].mask end end
    if mask == 0 then return 0xFF end
    return u32(mask)
end
function Engine:queueOp(flags, mask, name) for _ in next, NOJIT do end
    local top = self:topWithMask()
    local op = { flags = flags, top = top, mask = 0, name = name }
    op.mask = self:opMask(top, mask)
    self.pkgOps[#self.pkgOps + 1] = op
end
function Engine:showPackage(name, mask) for _ in next, NOJIT do end self:queueOp(2, u32(mask), name) end
function Engine:popPackage() for _ in next, NOJIT do end self:queueOp(1, 0, nil) end
function Engine:unloadPackage(pkg) for _ in next, NOJIT do end
    local has = false
    for _, p in ipairs(self.packages) do for _ in next, NOJIT do end if p == pkg then has = true end end
    if not has then return 0 end
    self:pump()
    if self.client.packageClosing then self.client.packageClosing(pkg) end
    local keep = {}
    for _, op in ipairs(self.pkgOps) do for _ in next, NOJIT do end if op.top ~= pkg then keep[#keep + 1] = op end end
    self.pkgOps = keep
    self:closePackage(pkg)
    return 1
end
function Engine:find(name) for _ in next, NOJIT do end return find(self.packages, function(p) for _ in next, NOJIT do end return p.name == name end) end
-- 0x5F6F90(pkg)
function Engine:mousePass(pkg) for _ in next, NOJIT do end
    if band(pkg.mask, 1) == 0 or pkg.inputOn == 0 then return end
    for _, r in ipairs(pkg.mouseRecs) do for _ in next, NOJIT do end self:mouseObject(pkg, r, self.mouse.x, self.mouse.y) end
end
-- 0x5F6D50(pkg, record, x, y): the mouse messages of one record (the JS's notes)
function Engine:mouseObject(pkg, r, x, y) for _ in next, NOJIT do end
    local o, Cl = r.obj, self.client
    if o and band(o.flags, 0x10000000) ~= 0 and band(o.flags, 0x4000000) ~= 0 then return end
    if not Cl:mouseVisible(o) then return end
    local lp = Cl:objPosition(o) or { 0, 0 }
    local hit = Cl:mouseHit(f32(x - f32(r.x - lp[1])), f32(y - f32(r.y - lp[2])), o)
    local Mo = self.mouse
    local left, right = band(Mo.cur, 1) ~= 0, band(Mo.cur, 2) ~= 0
    local wasOver, wasLeft, wasRight = band(r.state, 1) ~= 0, band(r.state, 2) ~= 0, band(r.state, 4) ~= 0
    local function send(m) for _ in next, NOJIT do end self:send(m, nil, pkg, o, 0) end
    if hit then send(wasOver and 0xB30D0683 or 0x13F4BD45)
    elseif wasOver then send(0xB30793C1) end
    if left then if wasLeft then send(0x1E646B2E) elseif hit then send(0xF459B307) end
    elseif wasLeft and hit then send(0x7EABCA56) end
    local over = hit
    if right then
        if wasRight then send(0x0DA2F4E1)
        elseif hit then send(0xCE59C3DA)
        else over = false end
    elseif wasRight then
        if hit then send(0x98ADF589) else over = false end
    end
    if over then if Mo.wheel > 0 then send(0x1301F220) elseif Mo.wheel < 0 then send(0xDB3DAEF3) end end
    r.state = u32(bor(band(r.state, bnot(7)), over and 1 or 0, left and 2 or 0, right and 4 or 0))
end
-- 0x5F2960(msg, obj, pkg, target, ctl)
function Engine:send(msg, obj, pkg, target, ctl) for _ in next, NOJIT do end self.queue[#self.queue + 1] = { msg = u32(msg), obj = obj, pkg = pkg, target = target, ctl = ctl or 0 } end

-- 0x600C90(dt): the per-frame tick
function Engine:tick(dt) for _ in next, NOJIT do end
    dt = tobit(dt)
    if self.running ~= 0 then
        self.consumed = 0
        if self.input ~= 0 then
            if self.mouseSource then self.mouse:update(self.client:mouseState(self.mouseSource()), dt) end
            for i, p in ipairs(self.pads) do for _ in next, NOJIT do end p:update(self.padSource and u32(self.padSource(i - 1)) or 0, dt) end
        end
        for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end
            if pkg.inputOn ~= 0 then self:inputPass(pkg); if self.mouseSource then self:mousePass(pkg) end end
        end
        for b = 0, 0x12 do for _ in next, NOJIT do end
            if band(self.consumed, lshift(1, b)) ~= 0 then
                for _, pd in ipairs(self.pads) do for _ in next, NOJIT do end
                    for k = 0, 31 do for _ in next, NOJIT do end
                        if band(lshift(1, b), lshift(1, k)) ~= 0 then pd.t[k] = self.take[b] < pd.t[k] and pd.t[k] - self.take[b] or 0 end
                    end
                end
            end
            self.take[b] = 0
        end
        self.repeatOld = self.repeatNew
        for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end
            pkg.engine = self; pkg.dt = dt
            for _, o in ipairs(pkg.roots) do for _ in next, NOJIT do end pkg:updateObject(o, dt) end
        end
        self:pump()
        self:runPackageOps()
        if #self.queue > 0 then self:pump() end
        self.rendered = 0
    else
        for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end pkg.dt = dt; for _, o in ipairs(pkg.roots) do for _ in next, NOJIT do end pkg:updateObject(o, dt) end end
    end
end
-- 0x6007C0: run the ops queued before this pass
function Engine:runPackageOps() for _ in next, NOJIT do end
    local n = #self.pkgOps
    while n > 0 do for _ in next, NOJIT do end
        n = n - 1
        local op = table.remove(self.pkgOps, 1)
        if not op then break end
        local prio, held, heldParent = nil, nil, nil
        if not op.top then
            op.top = self:topWithMask()
            if op.top then prio = op.top.priority; op.top.savedMask = op.top.mask; op.top.mask = 0 else prio = -1 end
        else prio = op.top.priority end
        local top = op.top
        if band(op.flags, 1) ~= 0 and prio >= 0 then
            if band(op.flags, 2) == 0 then for _, p in ipairs(self.packages) do for _ in next, NOJIT do end if p.parent == top then p.parent = top.parent end end
            else held = top; heldParent = top.parent end
            if top.parent then top.parent.mask = top.parent.savedMask end
            self:unloadPackage(top)
            prio = prio - 1
        end
        if band(op.flags, 2) ~= 0 then
            local pkg = self:openPackage(op.name, band(prio + 1, 0xFF), op.mask, 0)
            if band(op.flags, 1) == 0 then if prio >= 0 then pkg.parent = top end
            else pkg.parent = heldParent; for _, p in ipairs(self.packages) do for _ in next, NOJIT do end if p.parent == held then p.parent = pkg end end end
        end
        if band(op.flags, 4) ~= 0 and top and top.parent then
            local m = band(top.mask, op.mask)
            top.mask = u32(band(top.mask, bnot(m))); top.parent.mask = u32(bor(top.parent.mask, m))
            self:send(0x334C5493, nil, top.parent, T_PKG, op.mask)
        end
        if band(op.flags, 8) ~= 0 then
            local ch = find(self.packages, function(p) for _ in next, NOJIT do end return p.parent == top end)
            if ch then
                local m = band(top.mask, op.mask)
                top.mask = u32(band(top.mask, bnot(m))); ch.mask = u32(bor(ch.mask, m))
                self:send(0x334C5493, nil, ch, T_PKG, op.mask)
            end
        end
    end
end
-- 0x5FCAA0: deliver queued messages in order (messages queued while pumping are delivered in the same pass)
function Engine:pump() for _ in next, NOJIT do end
    while #self.queue > 0 do for _ in next, NOJIT do end
        local m = table.remove(self.queue, 1)
        local t = m.target
        if t == T_BROADCAST then
            for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end
                local r = hasResp(pkg.responders, m.msg)
                if r then pkg:respond(r, nil, m.ctl) end
                local tl = pkg:targetList(m.msg)
                if tl then for _, g in ipairs(tl.targets) do for _ in next, NOJIT do end local o = pkg.byGuid[g]; if o then pkg:deliver(o, m.msg, m.ctl) end end end
            end
        elseif t == T_ENGINE then
            if m.msg == MSG_INPUT_ON then if m.pkg then m.pkg.inputOn = 1 end
            elseif m.msg == MSG_INPUT_OFF then if m.pkg then m.pkg.inputOn = 0 end end
        elseif t == T_CLIENT2 then
            self.client:message2(m.msg, m.obj, m.ctl, m.pkg)
        elseif t == T_PKG then
            local pkg = find(self.packages, function(p) for _ in next, NOJIT do end return p == m.pkg end)
            if pkg then
                pkg:packageRespond(m.msg, m.ctl)
                local tl = pkg:targetList(m.msg)
                if tl then for _, g in ipairs(tl.targets) do for _ in next, NOJIT do end local o = pkg.byGuid[g]; if o then pkg:deliver(o, m.msg, m.ctl) end end end
            end
        elseif t == T_PKGRESP then
            m.pkg:packageRespond(m.msg, m.ctl)
        elseif t == T_ALLPKG then
            for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end local r = hasResp(pkg.responders, m.msg); if r then pkg:respond(r, nil, m.ctl) end end
        elseif t == T_CLIENT then
            self.client:message(m.msg, m.obj, m.ctl, m.pkg)
        else
            m.pkg:deliver(t, m.msg, m.ctl)                  -- t is an object
        end
    end
end
-- 0x5F9E40: render all packages; returns the frame's draw list (polys in submission order)
function Engine:render() for _ in next, NOJIT do end
    local out = {}
    self.slotCounter = 0
    local V = ident()
    for _, pkg in ipairs(self.packages) do for _ in next, NOJIT do end
        self.client:renderBegin(pkg)
        local list = {}
        for _, o in ipairs(pkg.roots) do for _ in next, NOJIT do end
            if o.type == 5 then self:collectGroup(pkg, o, ident(), V, 0, list) else self:collectLeaf(o, V, 0, list) end
        end
        -- 0x5EE9D0: stable LSD radix sort on the depth's f32 bits (4 byte passes)
        for i, e in ipairs(list) do for _ in next, NOJIT do end e.k = U.f32Bits(e.z); e.i = i end
        table.sort(list, function(a, b) for _ in next, NOJIT do end if a.k ~= b.k then return a.k < b.k end return a.i < b.i end)
        for i = #list, 1, -1 do for _ in next, NOJIT do end self.client:renderObject(list[i].o, out) end   -- vf30 0x571D80: back to front
        self.client:renderEnd(pkg)
    end
    self.rendered = self.running
    return out
end
function Engine:visible(o) for _ in next, NOJIT do end return o and band(o.flags, 1) == 0 end   -- client vf50 0x5720B0
-- 0x5F2860(obj, M, slot)
function Engine:collectLeaf(o, Mx, slot, list) for _ in next, NOJIT do end
    if gI(o, 0xC) == 0 then return end
    if not self:visible(o) then return end
    local p = { f32(gF(o, 0x10) + gF(o, 0x1C)), f32(gF(o, 0x14) + gF(o, 0x20)), f32(gF(o, 0x18) + gF(o, 0x24)) }
    local z = xform(Mx, p)[3]
    o.slot = slot
    if z > 0 or z ~= z then list[#list + 1] = { o = o, z = z } end
end
-- 0x5F7000(group, W_parent, V, slot)
function Engine:collectGroup(pkg, g, Wp, V, slot, list) for _ in next, NOJIT do end
    if gI(g, 0xC) == 0 then return end
    if self.running == 0 and tobit(g.flags) < 0 then return end
    if not self:visible(g) then return end
    local R = quatMatEngine({ gF(g, 0x28), gF(g, 0x2C), gF(g, 0x30), gF(g, 0x34) })
    local piv = { gF(g, 0x10), gF(g, 0x14), gF(g, 0x18) }
    local u = xform(R, { f32(piv[1] * -1), f32(piv[2] * -1), f32(piv[3] * -1) })
    R[13] = f32(gF(g, 0x1C) + piv[1] + u[1])
    R[14] = f32(gF(g, 0x20) + piv[2] + u[2])
    R[15] = f32(gF(g, 0x24) + piv[3] + u[3])
    local W = mul5f1c(R, Wp)
    local Ml = mul5f1c(W, V)
    self.slotCounter = band(self.slotCounter + 1, 0xFFFF)
    local s = self.slotCounter
    g.slot = slot
    self.client:groupSlot(s, g)
    for _, c in ipairs(g.children) do for _ in next, NOJIT do end
        if c.type == 5 then self:collectGroup(pkg, c, W, V, s, list) else self:collectLeaf(c, Ml, s, list) end
    end
end

-- ------------------------------------------------------------------ packages and objects
Package = {}
Package.__index = Package
M.Package = Package
function Package.new(engine, j) for _ in next, NOJIT do end
    local pkg = setmetatable({}, Package)
    pkg.engine = engine
    pkg.name = j.name
    pkg.j = j
    pkg.objects, pkg.byGuid, pkg.roots = {}, {}, {}
    for _, oj in ipairs(j.objects) do for _ in next, NOJIT do end local o = newObj(oj); pkg.objects[#pkg.objects + 1] = o; pkg.byGuid[o.guid] = o end
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end
        local par = o.parent ~= nil and pkg.byGuid[o.parent] or nil
        local list = par and par.children or pkg.roots
        list[#list + 1] = o
    end
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end
        o.flags = u32(o.flags or 0)
        o.pkg = pkg
        o.cur = o:script(INIT)
        for _, s in ipairs(o.scripts) do for _ in next, NOJIT do end s.time = 0; s.chainScript = (s.chain and s.chain ~= 0) and o:script(s.chain) or nil end
        o.slot = 0; o.ro = nil; o.movieTime = 0
    end
    pkg.responders = j.responders or {}
    pkg.targets = j.targets and j.targets.lists or {}
    pkg.focus = nil
    pkg.buttons = {}
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end if band(o.flags, 0x10000000) ~= 0 then pkg.buttons[#pkg.buttons + 1] = o end end
    pkg.p17, pkg.inputOn, pkg.mask, pkg.priority, pkg.active, pkg.dt, pkg.p16 = 0, 0, 0, 0, 0, 0, 0
    pkg.parent, pkg.savedMask = nil, 0
    -- 0x600230: the INIT pass at load and the rebase 0x5F2E40
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end
        local s = o:script(INIT)
        if s then for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end local v = evalTrack(tr, 0); if v then o:store(tr.offset, tr.param_type, v) end end end
    end
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end if o.cur then pkg:rebase(o, o.cur) end end
    -- 0x5F7B30 -> 0x5F3B70: one mouse record per flag-0x20000 object, pre-order
    pkg.mouseRecs = {}
    local function walk(list) for _ in next, NOJIT do end
        for _, o in ipairs(list) do for _ in next, NOJIT do end
            if band(o.flags, 0x20000) ~= 0 then local r = { obj = o, x = 0, y = 0, state = 0 }; pkg.mouseRecs[#pkg.mouseRecs + 1] = r; pkg:mouseRecPos(r) end
            if o.type == 5 then walk(o.children) end
        end
    end
    walk(pkg.roots)
    return pkg
end
-- 0x5F3800(obj): the record's position = the object's absolute position (the JS's notes)
function Package:mouseRecPos(r) for _ in next, NOJIT do end
    local g = r.obj.guid
    local function findp(o) for _ in next, NOJIT do end
        if o.guid == g then return { gF(o, 0x1C), gF(o, 0x20) } end
        if o.type == 5 then
            for _, c in ipairs(o.children) do for _ in next, NOJIT do end
                local q = findp(c)
                if q then return { f32(f32(q[1] * gF(o, 0x38)) + gF(o, 0x1C)), f32(f32(q[2] * gF(o, 0x3C)) + gF(o, 0x20)) } end
            end
        end
        return nil
    end
    local p = nil
    for _, o in ipairs(self.roots) do for _ in next, NOJIT do end p = findp(o); if p then break end end
    r.x = p and p[1] or 0; r.y = p and p[2] or 0
end
function Package:targetList(msg) for _ in next, NOJIT do end msg = u32(msg); return find(self.targets, function(t) for _ in next, NOJIT do end return u32(t.msg) == msg end) end
-- 0x5F2E40 (ECX = the object, on its current script): the first delta key of interp 3 / 4 tracks becomes the object's
-- current value less the base (the JS's notes)
function Package:rebase(o, s) for _ in next, NOJIT do end
    for _, tr in ipairs(s.tracks) do for _ in next, NOJIT do end
        tr.action = band(tr.action, 0x7F)
        if (tr.interp == 3 or tr.interp == 4) and tr.keys[1] then
            local k = tr.keys[1]
            local b, off = tr.base.v, tr.offset * 4
            local function fl(i) for _ in next, NOJIT do end return gF(o, off + 4 * i) end
            local function it(i) for _ in next, NOJIT do end return gI(o, off + 4 * i) end
            local pt = tr.param_type
            if pt == 1 then k.v = { tobit(it(0) - b[1]) }
            elseif pt == 2 then k.v = { f32(fl(0) - b[1]) }
            elseif pt == 3 then k.v = { f32(fl(0) - b[1]), f32(fl(1) - b[2]) }
            elseif pt == 4 then k.v = { f32(fl(0) - b[1]), f32(fl(1) - b[2]), f32(fl(2) - b[3]) }
            elseif pt == 5 then k.v = qmul({ fl(0), fl(1), fl(2), fl(3) }, { f32(-b[1]), f32(-b[2]), f32(-b[3]), b[4] })
            elseif pt == 6 then k.v = { tobit(it(0) - b[1]), tobit(it(1) - b[2]), tobit(it(2) - b[3]), tobit(it(3) - b[4]) } end
        end
    end
end
-- 0x5FCDC0(obj, dt), ECX = this package
function Package:updateObject(o, dt) for _ in next, NOJIT do end
    local E = self.engine
    local G = E:G()
    if band(o.flags, 0x1C00000) == 0 then o.flags = u32(band(o.flags, bor(G, 0xFDFFFFFF)))
    else o.flags = u32(bor(o.flags, 0x2000000)) end
    local s = o.cur
    if not s then error("FEng object without a current script (the game dereferences +0x54)") end
    local t0, len = s.time, s.length
    s.time = tobit(t0 + dt)
    if s.time < 0 then s.time = 0 end
    local t = s.time
    if len <= t then
        if self.active ~= 0 then
            if not s.chainScript then
                local mode = band(s.flags, 3)
                if mode == 0 then
                    if #s.events > 0 then self:events(o, s, t0, len) end
                    s.time = len + 1
                elseif mode == 1 then
                    if len > 0 then
                        if #s.events > 0 then self:events(o, s, t0, len) end
                        s.time = s.time % len
                        if #s.events > 0 then self:events(o, s, 0, s.time) end
                        self:rebase(o, s)
                    else s.time = 0 end
                elseif mode == 2 then
                    if len > 0 then s.time = t % (len * 2) else s.time = 0 end
                end
            else
                self:apply(o, s)
                local over = tobit(s.time - len)
                s.time = 0
                if #s.events > 0 then self:events(o, s, t0, len) end
                local n = s.chainScript
                o.cur = n
                if not n then error("FEng chained script id not found: the game writes through a null script (0x5FCDC0)") end
                self:rebase(o, n)
                n.time = over
                if #n.events > 0 then self:events(o, n, 0, over) end
                s = n
            end
        end
    elseif self.active ~= 0 and #s.events > 0 then
        local mode = band(s.flags, 3)
        if mode == 0 then self:events(o, s, t0, t)
        elseif mode == 1 then
            if t < t0 then self:events(o, s, t0, len); self:events(o, s, 0, s.time) else self:events(o, s, t0, t) end
        elseif mode == 2 then error("FEng ping-pong script reached: no script in the install uses it") end
    end
    -- LAB_005fcfe4
    s = o.cur
    if self.active == 0 or t0 ~= s.time or t0 ~= tobit(s.length + 1) or band(o.flags, 0x400000) ~= 0 then self:apply(o, s) end
    if o.type == 5 then
        for _, c in ipairs(o.children) do for _ in next, NOJIT do end c.flags = u32(bor(c.flags, band(o.flags, 0x3C00000))); self:updateObject(c, dt) end
    elseif o.type == 7 then
        if self.active ~= 0 then o.movieTime = o.movieTime + dt end
    elseif o.type == 4 or o.type == 6 then error("FEng list object reached: none in the install") end
    if band(o.flags, 0x20000) ~= 0 and band(o.flags, 0x1400000) ~= 0 then
        local r = find(self.mouseRecs, function(x) for _ in next, NOJIT do end return x.obj == o end)
        if r then self:mouseRecPos(r) end
    end
    if self.active ~= 0 and t0 == s.time and t0 == tobit(s.length + 1) and band(o.flags, 0x400000) == 0 then
        o.flags = u32(band(o.flags, bor(G, 0xFE7FFFFF)))
    end
    o.flags = u32(band(o.flags, bor(G, 0xFFBFFFFF)))
    if band(o.flags, 0x1C00000) ~= 0 then o.flags = u32(bor(o.flags, 0x2000000)) end
end
-- 0x5FA2D0(obj, script), ECX = this package
function Package:apply(o, s) for _ in next, NOJIT do end
    local G = self.engine:G()
    local tr = s.tracks
    local t = s.time
    local function ev(k) for _ in next, NOJIT do end local v = evalTrack(k, t); if v then o:store(k.offset, k.param_type, v) end end
    if self.active ~= 0 then
        local function ev9570(k) for _ in next, NOJIT do end                           -- 0x5F9570
            if band(k.action, 0x80) ~= 0 then return end
            ev(k)
            if #k.keys == 0 then k.action = bor(k.action, 0x80) end
        end
        if #tr > 0 and tr[1].offset == 0 then
            if band(tr[1].action, 0x80) ~= 0 then o.flags = u32(band(o.flags, bor(G, 0xFF7FFFFF)))
            else o.flags = u32(bor(o.flags, 0x800000)) end
            ev9570(tr[1])
        else o.flags = u32(band(o.flags, bor(G, 0xFF7FFFFF))) end
        local all = 0x80
        if gI(o, 0xC) ~= 0 and #tr > 0 then
            for _, k in ipairs(tr) do for _ in next, NOJIT do end all = band(all, k.action); ev9570(k) end
            if all == 0 then o.flags = u32(bor(o.flags, 0x1000000))
            else o.flags = u32(band(o.flags, bor(G, 0xFEFFFFFF))) end
        else o.flags = u32(band(o.flags, bor(G, 0xFEFFFFFF))) end
    else
        if #tr > 0 and tr[1].offset == 0 then ev(tr[1]) end
        if gI(o, 0xC) ~= 0 then for _, k in ipairs(tr) do for _ in next, NOJIT do end ev(k) end end
    end
    if band(o.flags, 0x1C00000) ~= 0 then o.flags = u32(bor(o.flags, 0x2000000)) end
end
-- 0x5F7B90(engine, obj, script, from, to): events with from <= time < to (to = length -> length + 1)
function Package:events(o, s, from, to) for _ in next, NOJIT do end
    local E = self.engine
    if not (from <= to) then return end
    if to == s.length then to = to + 1 end
    local ev = s.events
    local i = 1
    while i <= #ev and u32(ev[i][3]) < u32(from) do for _ in next, NOJIT do end i = i + 1 end
    while i <= #ev do for _ in next, NOJIT do end
        local msg, target, time = ev[i][1], ev[i][2], ev[i][3]
        if u32(to) <= u32(time) then return end
        local tg = u32(target)
        if tg == T_CLIENT2 then E:send(msg, o, self, T_CLIENT2, 0)
        elseif tg == 0 then
            if u32(msg) == MSG_SET_FOCUS then self:setFocusEvent(nil) else E:send(msg, o, self, 0, 0) end
        elseif tg == T_ENGINE or tg == T_PKG then E:send(msg, o, self, tg, 0)
        elseif tg == T_CLIENT then E.client:message(msg, o, 0, self)   -- direct call, not queued
        else
            local to2 = self.byGuid[tg]
            if u32(msg) == MSG_SET_FOCUS then self:setFocusEvent(to2)
            elseif o then E:send(msg, o, self, to2 == nil and 0 or to2, 0) end
        end
        i = i + 1
    end
end
function Package:setFocusEvent(n) for _ in next, NOJIT do end                          -- the 0x1B3909AA branch of 0x5F7B90
    local E = self.engine
    if self.focus then E:send(MSG_FOCUS_LOST, nil, self, self.focus, 0); E:send(MSG_FOCUS_LOST, self.focus, self, T_CLIENT2, 0) end
    if n then E:send(MSG_FOCUS_GAINED, nil, self, n, 0); E:send(MSG_FOCUS_GAINED, n, self, T_CLIENT2, 0) end
    self.focus = n
end
-- 0x5F3880(obj, notify, gained)
function Package:setFocus(n, notify, gained) for _ in next, NOJIT do end
    local E = self.engine
    if not notify then self.focus = n; return end
    if self.focus then E:send(MSG_FOCUS_LOST, nil, self, self.focus, 0); E:send(MSG_FOCUS_LOST, self.focus, self, T_CLIENT2, 0) end
    if n then
        local m = gained ~= 0 and gained and MSG_FOCUS_GAINED or MSG_FOCUS_LOST
        E:send(m, nil, self, n, 0); E:send(m, n, self, T_CLIENT2, 0)
    end
    self.focus = n
end
-- 0x5FA0E0(obj, pkg, msg, ctl): the object's responder for msg
function Package:deliver(o, msg, ctl) for _ in next, NOJIT do end
    if o.type == 4 or o.type == 6 then error("FEng list object message: none in the install") end
    local r = hasResp(o.responders, msg)
    if r then self:respond(r, o, ctl) end
end
function Package:packageRespond(msg, ctl) for _ in next, NOJIT do end                 -- 0x5FA150
    local r = hasResp(self.responders, msg)
    if r then self:respond(r, nil, ctl) end
end
-- 0x5F7260(responder, obj, pkg, ctl)
function Package:respond(r, o, ctl) for _ in next, NOJIT do end
    local E, rs = self.engine, r.responses
    local i = 1
    while i <= #rs do for _ in next, NOJIT do end
        local x = rs[i]
        local id, prm = u32(x.id), u32(x.param)
        if id == 0 then
            if o then local s = o:script(prm); if s then o.cur = s; self:rebase(o, s); s.time = 0 end end
        elseif id == 1 then
            local tg = u32(x.target)
            if tg ~= T_PKG and tg ~= T_CLIENT then tg = self.byGuid[tg] or 0 end
            E:send(prm, o, self, tg, ctl)
        elseif id == 2 then E:send(prm, o, self, T_CLIENT, ctl)
        elseif id == 3 then E:send(prm, o, self, T_CLIENT2, ctl)
        elseif id == 0x100 then
            local n, ok = nil, true
            if prm ~= 0 then n = self.byGuid[prm]; if not n then ok = false end end
            if ok then self:setFocus(n, n ~= nil, 1) end
        elseif id == 0x101 then self.inputOn = prm == 1 and 1 or 0
        elseif id == 0x300 then if o and o.cur and u32(o.cur.id) ~= prm then i = skip(rs, i) end
        elseif id == 0x301 then if o and o.cur and u32(o.cur.id) == prm then i = skip(rs, i) end
        elseif id == 0x500 then i = skip(rs, i)
        elseif id == 0x501 then -- end marker
        else error(string.format("FEng response 0x%x reached: not in the install data, not ported", id)) end
        i = i + 1
    end
end
-- 0x5EB740(i): index of the matching end of a conditional block (1-based indices here; returns past the end as n + 1)
skip = function(rs, i) for _ in next, NOJIT do end
    local n = #rs
    if i == n then return n + 1 end
    local depth = 1
    repeat for _ in next, NOJIT do end
        i = i + 1
        local id = u32(rs[i].id)
        if id == 0x500 then if depth == 1 then depth = 0 end
        elseif id == 0x300 or id == 0x301 then depth = depth + 1
        elseif id == 0x501 then depth = depth - 1 end
    until not (i + 1 <= n and depth ~= 0)
    return i
end
M.skip = skip

-- ------------------------------------------------------------------ client (cFEng interface)
Client = {}
Client.__index = Client
M.Client = Client
function Client.new(E) for _ in next, NOJIT do end return setmetatable({ E = E, drawEnabled = 1, mode = 0, onMessage = nil, geom = nil }, Client) end
-- vf44 0x572050: the mouse object in the engine's form (the JS's notes)
function Client:mouseState(m) for _ in next, NOJIT do end
    local function s16(v) for _ in next, NOJIT do end return arshift(lshift(band(v, 0xFFFF), 16), 16) end
    return { x = s16(trunc(f32(m.x - 320.0))), y = s16(trunc(f32(m.y - 240.0))), wheel = s16(tobit(m.wheel or 0)),
        buttons = bor(lshift(m.right and 1 or 0, 1), m.left and 1 or 0) }
end
function Client:mouseVisible(o) for _ in next, NOJIT do end return o ~= nil and band(o.flags, 1) == 0 end
function Client:mouseHit(x, y, o) for _ in next, NOJIT do end
    if not o or not self.geom then return false end
    local R = self.geom.rect(o)
    local x0, y0, x1, y1 = R[1], R[2], R[3], R[4]
    if not (x0 <= x1) then x0, x1 = x1, x0 end
    if not (y0 <= y1) then y0, y1 = y1, y0 end
    return x >= x0 and x <= x1 and y >= y0 and y <= y1
end
function Client:objPosition(o) for _ in next, NOJIT do end if self.geom then return self.geom.topLeft(o) end return { gF(o, 0x1C), gF(o, 0x20) } end
-- vf0xC 0x5912A0: activate; update once with dt 0; the package's screen; the three object walks (the JS's notes)
function Client:packageOpened(pkg) for _ in next, NOJIT do end
    pkg.active = 1
    if pkg.p16 == 0 then pkg.dt = 0; for _, o in ipairs(pkg.roots) do for _ in next, NOJIT do end pkg:updateObject(o, 0) end end
    if self.createScreen then self.createScreen(pkg) end
    local function walk(list, fn) for _ in next, NOJIT do end for _, o in ipairs(list) do for _ in next, NOJIT do end fn(o); if o.type == 5 then walk(o.children, fn) end end end
    walk(pkg.roots, function(o) for _ in next, NOJIT do end if o.type == 7 then error("FEng movie object set-up (0x5BAEA0) not ported") end end)
    walk(pkg.roots, function(o) for _ in next, NOJIT do end
        if band(o.flags, 0x40) == 0 then return end
        o.flags = u32(bor(o.flags, 0x2400001))
        if band(o.flags, 0x10000000) ~= 0 then o.flags = u32(band(o.flags, bnot(0x10000000))) end
        o.flags = u32(bor(o.flags, 0x400000))
    end)
    local function pass4(o) for _ in next, NOJIT do end
        if band(o.flags, 4) ~= 0 and o.type == 5 then for _, c in ipairs(o.children) do for _ in next, NOJIT do end c.flags = u32(bor(c.flags, 4)); pass4(c) end end
    end
    walk(pkg.roots, pass4)
end
function Client:renderBegin(pkg) for _ in next, NOJIT do end self.drawEnabled = 1; self.E.renderer.zLast = f32(-1e6) end
function Client:renderEnd() for _ in next, NOJIT do end end
function Client:groupSlot(i, g) for _ in next, NOJIT do end self.E.renderer:setSlot(i, g) end
local HIGHLIGHT = { [0] = 0xFFE6E6C8, 0xFFFFAF41, 0xFFAAE646 }
function Client:renderObject(o, out) for _ in next, NOJIT do end
    if band(o.flags, 0x10) ~= 0 then
        local argb = HIGHLIGHT[self.mode]
        if argb then
            local v = { band(argb, 0xFF), band(rshift(argb, 8), 0xFF), band(rshift(argb, 16), 0xFF), rshift(argb, 24) }
            for i = 1, 4 do for _ in next, NOJIT do end sI(o, 4 * (i - 1), v[i]) end
        end
    end
    if self.drawEnabled ~= 0 then self.E.renderer:renderObject(o, out) end
end
function Client:message(msg, o, ctl, pkg) for _ in next, NOJIT do end if self.onMessage then self.onMessage("client", u32(msg), o, ctl, pkg) end end
function Client:message2(msg, o, ctl, pkg) for _ in next, NOJIT do end if self.onMessage then self.onMessage("client2", u32(msg), o, ctl, pkg) end end

-- ------------------------------------------------------------------ renderer (cFEngRender)
Renderer = {}
Renderer.__index = Renderer
M.Renderer = Renderer
function Renderer.new(E) for _ in next, NOJIT do end return setmetatable({ E = E, slots = {}, zLast = 0 }, Renderer) end
function Renderer:tex(h) for _ in next, NOJIT do end
    -- (kept per hash: callers only read the entry)
    local C = self.texCache
    if not C then C = {}; self.texCache = C end
    local hit = C[h]
    if hit then return hit end
    hit = self:texEntry(h)
    C[h] = hit
    return hit
end
function Renderer:texEntry(h) for _ in next, NOJIT do end
    local T = self.E.data.tex
    local k = string.format("%08x", u32(h))
    local t = U.key(T.textures, k)
    -- Object.assign({hash}, entry): the entry's own fields after the hash
    if t then local o = { hash = u32(h) }; for kk, v in pairs(t) do for _ in next, NOJIT do end o[kk] = v end; return o end
    local o = { hash = tonumber(T.defaultalpha, 16) }
    for kk, v in pairs(U.key(T.textures, T.defaultalpha)) do for _ in next, NOJIT do end o[kk] = v end
    return o
end
local INF = math.huge
local function plainT(v) for _ in next, NOJIT do end return v == v and v ~= INF and v ~= -INF and (v ~= 0 or 1 / v > 0) end
-- 0x584BF0(data, slot, scale) -> {M, c}
function Renderer:objMatrix(o, slot, scale) for _ in next, NOJIT do end
    local piv = { gF(o, 0x10), gF(o, 0x14), gF(o, 0x18) }
    local hasPiv = false
    for i = 1, 3 do for _ in next, NOJIT do end if piv[i] ~= 0 or piv[i] ~= piv[i] then hasPiv = true end end
    local hasScale = gU(o, 0x38) ~= 0x3F800000 or gU(o, 0x3C) ~= 0x3F800000 or gU(o, 0x40) ~= 0x3F800000 or scale ~= 1
    local q = { gF(o, 0x28), gF(o, 0x2C), gF(o, 0x30), gF(o, 0x34) }
    local hasRot = q[1] ~= 0 or q[2] ~= 0 or q[3] ~= 0 or gU(o, 0x34) ~= 0x3F800000 or q[1] ~= q[1] or q[2] ~= q[2] or q[3] ~= q[3]
    local function T(x, y, z) for _ in next, NOJIT do end local m = ident(); m[13] = x; m[14] = y; m[15] = z; return m end
    -- T(x, y, z) x identity: the translation itself when x, y, z are finite and not -0 (then every f32 sum is exact);
    -- otherwise the product (a NaN / inf spreads through the 0 * v terms, -0 + 0 is +0)
    local tx, ty, tz = gF(o, 0x1C), gF(o, 0x20), gF(o, 0x24)
    local Mx
    if plainT(tx) and plainT(ty) and plainT(tz) then Mx = ident(); Mx[13] = tx; Mx[14] = ty; Mx[15] = tz
    else Mx = mul(T(tx, ty, tz), ident()) end
    if hasPiv then Mx = mul(T(piv[1], piv[2], piv[3]), Mx) end
    if hasRot then Mx = mul(quatMatRender(q), Mx) end
    if hasPiv then Mx = mul(T(f32(-piv[1]), f32(-piv[2]), f32(-piv[3])), Mx) end
    if hasScale then local S = ident(); S[1] = f32(scale * gF(o, 0x38)); S[6] = f32(scale * gF(o, 0x3C)); S[11] = f32(scale * gF(o, 0x40)); Mx = mul(S, Mx) end
    local c0 = { gI(o, 0), gI(o, 4), gI(o, 8), gI(o, 12) }
    if slot and slot ~= 0 then
        local s = self.slots[slot]
        local c = {}
        for i = 1, 4 do for _ in next, NOJIT do end c[i] = arshift(tobit(s.c[i] * c0[i] + 0x80), 8) end
        return { M = mul(Mx, s.M), c = c }
    end
    return { M = Mx, c = c0 }
end
-- vf28 0x591290: a group's slot (matrix and colour bytes clamped to 0..255)
function Renderer:setSlot(i, g) for _ in next, NOJIT do end
    local r = self:objMatrix(g, g.slot, 1)
    local c = {}
    for k = 1, 4 do for _ in next, NOJIT do end local v = r.c[k]; c[k] = v < 1 and 0 or (v > 255 and 255 or v) end
    self.slots[i] = { M = r.M, c = c, g = g }
end
-- 0x5B0A50 -> 0x5B0920
function Renderer:renderObject(o, out) for _ in next, NOJIT do end
    if band(o.flags, 0x40) ~= 0 then return end
    if o.type == 7 then o.flags = u32(bor(o.flags, 0x2000000)) end
    local h = u32(o.hash)
    if h == 0x572181E6 or h == 0x4E0C9902 or h == 0x603EEB61 or h == 0x666CDECB then
        error(string.format("FEng special widget 0x%x (0x5B0920) reached: not ported", h))
    end
    if o.ro and o.ro.valid and band(o.flags, 0x2000000) == 0 then for _, p in ipairs(o.ro.polys) do for _ in next, NOJIT do end out[#out + 1] = p end; return end
    local polys
    if o.type == 1 then polys = self:image(o)
    elseif o.type == 9 then polys = self:cbv(o)
    elseif o.type == 2 then polys = self:string(o)
    elseif o.type == 12 then polys = self:multi(o)
    elseif o.type == 7 then error("FEng Movie draw (0x598D00) not ported")
    else return end
    if not polys then return end
    o.ro = { valid = true, polys = polys }
    for _, p in ipairs(polys) do for _ in next, NOJIT do end out[#out + 1] = p end
end
local function np2(v) for _ in next, NOJIT do end
    if v == 0 then return 0 end
    local u, r2 = u32(v - 1), 2
    u = rshift(u, 1)
    while u ~= 0 do for _ in next, NOJIT do end r2 = r2 * 2; u = rshift(u, 1) end
    return r2
end
-- 0x599370 / 0x5995E0 common part
function Renderer:quadSetup(o) for _ in next, NOJIT do end
    local r = self:objMatrix(o, o.slot, 1)
    local S = ident(); S[13] = 320; S[14] = 240                -- the 0x43A00000 / 0x43700000 translate
    local Mx = mul(r.M, S)                                     -- 0x46EFB0(M, T, M) = M*T
    local tx = self:tex(o.tex_hash or 0)
    local su, sv = f32(tx.width / np2(tx.width)), f32(tx.height / np2(tx.height))
    local uv = { f32(su * gF(o, 0x44)), f32(sv * gF(o, 0x48)), f32(su * gF(o, 0x4C)), f32(sv * gF(o, 0x50)) }
    return r, Mx, tx, uv
end
-- 0x598EF0: MultiImage, the second uv set turned by 0x573BA0 and drawn with the mask texture (the JS's notes)
function Renderer:multi(o) for _ in next, NOJIT do end
    local r, Mx, tx, uv = self:quadSetup(o)
    local mask = self:tex(o.tex1 or 0)
    local W, H = f32(tx.width), f32(tx.height)
    local su, sv = f32(tx.width / np2(tx.width)), f32(tx.height / np2(tx.height))
    local a, b, c, dd = f32(su * gF(o, 0x54)), f32(su * gF(o, 0x6C)), f32(sv * gF(o, 0x58)), f32(sv * gF(o, 0x70))
    local e = { f32(W * a), f32(H * c), f32(W * b), f32(H * c), f32(W * b), f32(H * dd), f32(W * a), f32(H * dd) }
    e = self:rotUV(e, f32(gF(o, 0x8C) * f32(0.01745329238474369)), f32(W * gF(o, 0x84)), f32(H * gF(o, 0x88)))
    local iw, ih = f32(1 / W), f32(1 / H)
    local uv2 = {}
    for i = 1, 8 do for _ in next, NOJIT do end uv2[i] = f32(e[i] * (i % 2 == 0 and ih or iw)) end
    local col = self:pack(r.c)
    local p = self:poly(Mx, -0.5, -0.5, 0.5, 0.5, uv, { col, col, col, col }, tx)
    local hu, hv = f32(0.5 / mask.width), f32(0.5 / mask.height)
    local sg = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }
    for i, v in ipairs(p.verts) do for _ in next, NOJIT do end v.u2 = f32(uv2[2 * i - 1] + sg[i][1] * hu); v.v2 = f32(uv2[2 * i] + sg[i][2] * hv) end
    p.mask = mask.hash; p.maskState = mask.state
    return { p }
end
-- 0x573BA0(angle, ox, oy), ESI = 8 floats (4 corners): about (half extent + offset), u16 sin/cos
function Renderer:rotUV(p, ang, ox, oy) for _ in next, NOJIT do end
    local hx, hy = f32((p[5] - p[1]) * 0.5), f32((p[6] - p[2]) * 0.5)
    local q = {}
    for i = 1, 8 do for _ in next, NOJIT do end local odd = i % 2 == 0; q[i] = f32(f32(p[i] - (odd and hy or hx)) - (odd and oy or ox)) end
    local a16 = band(trunc(ang * 10430.3779296875), 0xFFFF)
    local sn, cs = f32(CAM.sin16(a16)), f32(CAM.sin16(tobit(a16 + 0x4000)))
    local out = {}
    for k = 0, 3 do for _ in next, NOJIT do end
        local x, y = q[2 * k + 1], q[2 * k + 2]
        out[#out + 1] = f32(cs * x + sn * y + hx + ox)
        out[#out + 1] = f32(cs * y - sn * x + hy + oy)
    end
    return out
end
-- the poly colour: bytes c0/2, c1/2, c2/2 and c3 (JS: (((c0/2 | c3 << 8) << 8 | c1/2) << 8 | c2/2) >>> 0)
function Renderer:pack(c) for _ in next, NOJIT do end
    local function h(v) for _ in next, NOJIT do end return tobit(trunc(v / 2)) end
    return u32(bor(lshift(bor(lshift(bor(h(c[1]), lshift(tobit(c[4]), 8)), 8), h(c[2])), 8), h(c[3])))
end
function Renderer:image(o) for _ in next, NOJIT do end
    local r, Mx, tx, uv = self:quadSetup(o)
    local col = self:pack(r.c)
    return { self:poly(Mx, -0.5, -0.5, 0.5, 0.5, uv, { col, col, col, col }, tx) }
end
function Renderer:cbv(o) for _ in next, NOJIT do end
    local _, Mx, tx, uv = self:quadSetup(o)
    local base = { gI(o, 0), gI(o, 4), gI(o, 8), gI(o, 12) }
    local corners = {}
    for k = 0, 3 do for _ in next, NOJIT do end
        local a = 0x54 + 16 * k
        corners[k + 1] = { arshift(tobit(gI(o, a) * base[1] + 0x80), 8), arshift(tobit(gI(o, a + 4) * base[2] + 0x80), 8),
            arshift(tobit(gI(o, a + 8) * base[3] + 0x80), 8), arshift(tobit(gI(o, a + 12) * base[4] + 0x80), 8) }
    end
    local cols = {}
    if o.slot == 0 then for k = 1, 4 do for _ in next, NOJIT do end cols[k] = self:pack(corners[k]) end
    else
        local s = self.slots[o.slot].c
        local function half(v) for _ in next, NOJIT do end return arshift(v - arshift(v, 31), 1) end   -- signed /2 toward zero
        for k = 1, 4 do for _ in next, NOJIT do end
            local c = corners[k]
            local a0 = half(arshift(tobit(s[1] * c[1] + 0x80), 8))
            local a3 = arshift(tobit(s[4] * c[4] + 0x80), 8)
            local a1 = half(arshift(tobit(s[2] * c[2] + 0x80), 8))
            local a2 = half(arshift(tobit(s[3] * c[3] + 0x80), 8))
            cols[k] = u32(bor(lshift(bor(lshift(bor(a0, lshift(a3, 8)), 8), a1), 8), a2))
        end
    end
    return { self:poly(Mx, -0.5, -0.5, 0.5, 0.5, uv, cols, tx) }
end
-- 0x584700 + 0x5739A0 + 0x71C770: one FE poly in 640x480 space and its clip-space vertices
local SG = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }
local F320, F240 = f32(1 / 320), f32(1 / 240)               -- (constants: were recomputed per vertex)
-- the vertex colour of a packed colour (0x71C770: ARGB with R = c2/2, G = c1/2, B = c0/2), memoised per value
local VCOL = setmetatable({}, { __index = function(t, c) for _ in next, NOJIT do end
    local v = u32(bor(lshift(rshift(c, 24), 24), lshift(band(c, 0xFF), 16), lshift(band(rshift(c, 8), 0xFF), 8), band(rshift(c, 16), 0xFF)))
    t[c] = v
    return v
end })
function Renderer:poly(Mx, x0, y0, x1, y1, uv, cols, tx, z) for _ in next, NOJIT do end
    z = z or 1
    -- 0x71C770: half-texel inset (mode != 0x61): TL +,+  TR -,+  BR -,-  BL +,-
    local hu, hv = tx._hu, tx._hv                           -- NFSCHDContentSupport hook at 0x71CA06 (hdSize), kept per texture
    if not hu then
        local hw, hh = hdSize(tx)
        hu, hv = f32(0.5 / hw), f32(0.5 / hh)
        tx._hu, tx._hv = hu, hv
    end
    local m1, m2, m3, m5, m6, m7, m9, m10, m11, m13, m14, m15 = Mx[1], Mx[2], Mx[3], Mx[5], Mx[6], Mx[7], Mx[9], Mx[10], Mx[11], Mx[13], Mx[14], Mx[15]
    local ua, va, ub, vb = uv[1], uv[2], uv[3], uv[4]
    local verts = {}
    -- corners: (x0,y0) (x1,y0) (x1,y1) (x0,y1), the inset signs SG
    for i = 1, 4 do for _ in next, NOJIT do end
        local x, y, u, v, sx, sy
        if i == 1 then x, y, u, v, sx, sy = x0, y0, ua, va, 1, 1
        elseif i == 2 then x, y, u, v, sx, sy = x1, y0, ub, va, -1, 1
        elseif i == 3 then x, y, u, v, sx, sy = x1, y1, ub, vb, -1, -1
        else x, y, u, v, sx, sy = x0, y1, ua, vb, 1, -1 end
        local px = f32(m1 * x + m5 * y + m9 * z + m13)
        local py = f32(m6 * y + m2 * x + m10 * z + m14)
        verts[i] = { x = px, y = py,
            cx = f32(px * F320 - 1), cy = f32(-(py * F240 - 1)), cz = 1,
            u = f32(u + sx * hu), v = f32(v + sy * hv), color = VCOL[cols[i]] }
    end
    return { tex = tx.hash, state = tx.state, verts = verts }
end

-- ---------------------------------------------------------------- fonts and text
function Renderer:font(h) for _ in next, NOJIT do end                                 -- 0x585B30 (list newest first, alias 0xA5E5C8)
    local memo = self._fontMemo                           -- hash -> prepared font (or false), fonts never change
    if not memo then memo = {}; self._fontMemo = memo end
    local m = memo[h]
    if m ~= nil then return m or nil end
    local FL, h0 = self.E.data.fonts, h
    for _ = 1, 4 do for _ in next, NOJIT do end
        local f = find(FL, function(x) for _ in next, NOJIT do end return u32(x.hash) == u32(h) end)
        if f then m = self:prepFont(f); memo[h0] = m; return m end
        if u32(h) == 0x9583AA1A then h = 0x5B9D88B9 else break end
    end
    memo[h0] = false
    return nil
end
function Renderer:prepFont(f) for _ in next, NOJIT do end
    if not f._map then
        f._map = {}
        for i, g in ipairs(f.glyphs) do for _ in next, NOJIT do end f._map[g[1]] = i end
        f._tex = self:tex(f.texture_hash)
        f.lineF = f32(f.line_height)                        -- font +0x2C = (float) header +0x24
    end
    return f
end
-- 0x585AE0: index c - 0x20 when it holds c, else the binary search 0x575E30 over the sorted codes
function Renderer:glyph(f, c) for _ in next, NOJIT do end
    c = band(c, 0xFFFF)
    local G = f.glyphs
    local i = c - 0x20
    if i >= 0 and i < #G and G[i + 1][1] == c then return G[i + 1] end
    local lo, n = 0, #G
    while n ~= 0 do for _ in next, NOJIT do end
        local mid = lo + rshift(n, 1)
        local code = G[mid + 1][1]
        if c == code then return G[mid + 1] end
        if c > code then lo = mid + 1; n = n - 1 end
        n = rshift(n, 1)
    end
    return nil
end
function Renderer:kern(f, g, prev) for _ in next, NOJIT do end                        -- 0x575D90 (16-byte glyph path)
    local kn = g[8]
    if not kn or kn == 0 then return 0 end
    if f.glyph_stride ~= 16 then error("FEng 12-byte glyph kerning path: no font in the install uses it") end
    local p16 = arshift(lshift(prev, 16), 16)
    for i = 0, kn - 1 do for _ in next, NOJIT do end local e = f.kerning[g[9] + i + 1]; if e and e[1] == p16 then return e[2] end end
    return 0
end
function Renderer:remap(c) for _ in next, NOJIT do end                                -- shared by 0x586070 / 0x599CC0
    if band(c, 0xFFFF) > 0xFF7F then c = band(c, 0xFF) end
    c = band(c, 0xFFFF)
    if c == 0x99 then return 0x2122 end
    if c == 0x9C then return 0x153 end
    if c == 0xA0 then return 0x20 end
    return c
end
function Renderer:advance(f, c, prev, fl) for _ in next, NOJIT do end                 -- 0x586070(c, prev, flags)
    -- (kept per font: a function of c, prev's low 16 bits and flag 0x20 only)
    c = band(c, 0xFFFF)
    local key = (c * 65536 + band(prev, 0xFFFF)) * 2 + (band(fl, 0x20) ~= 0 and 1 or 0)
    local A = f._advMemo
    if not A then A = {}; f._advMemo = A end
    local v = A[key]
    if v == nil then v = self:advanceOf(f, c, prev, fl); A[key] = v end
    return v
end
function Renderer:advanceOf(f, c, prev, fl) for _ in next, NOJIT do end
    if (band(fl, 0x20) == 0 and (c == 10 or c == 0x5E)) or c == 0xD then return 0 end
    c = self:remap(c)
    local g = self:glyph(f, c)
    if not g then return 0 end
    if band(prev, 0xFFFF) == 0 then return g[10] end
    return self:kern(f, g, prev) + g[10]
end
-- t: 0-based code arrays as the JS's (t[i] for i = 0..n-1 is t.c[i + 1]); helpers on {c = codes}
local function at(t, i) for _ in next, NOJIT do end return t[i + 1] or 0 end
function Renderer:width(f, t, fl, maxw, wrap) for _ in next, NOJIT do end              -- 0x586150(text, flags, maxw, wrap)
    -- a function of the code array, the font, flag 0x20 and (maxw, wrap): kept on the array (strings share arrays)
    local key = (band(fl, 0x20) ~= 0 and 1 or 0) + 2 * (wrap ~= 0 and 1 or 0) + 4 * u32(maxw)
    local M = t._wm
    if not M then M = setmetatable({}, { __mode = "k" }); t._wm = M end
    local F = M[f]
    if not F then F = {}; M[f] = F end
    local v = F[key]
    if v == nil then v = self:widthOf(f, t, fl, maxw, wrap); F[key] = v end
    return v
end
function Renderer:widthOf(f, t, fl, maxw, wrap) for _ in next, NOJIT do end
    local w, lastSpace = 0, 0
    local i = 0
    while i < #t and t[i + 1] ~= 0 do for _ in next, NOJIT do end
        local c = t[i + 1]
        if c == 10 then return w end
        if c == 0x5E then break end
        if c == 0x20 then lastSpace = w end
        w = f32(self:advance(f, c, i == 0 and 0 or t[i], fl) + w)
        if maxw ~= 0 and u32(maxw) < w and wrap ~= 0 then if lastSpace <= 0 then return w end return lastSpace end
        i = i + 1
    end
    return w
end
function Renderer:wordWidth(f, t, i, fl) for _ in next, NOJIT do end                   -- 0x591F30(ptr, flags)
    local w = 0
    if band(fl, 0x200) ~= 0 then return 0 end
    local c, prev = at(t, i), at(t, i - 1)
    while true do for _ in next, NOJIT do end
        w = f32(self:advance(f, c, prev, fl) + w)
        local n = at(t, i + 1)
        if n == 0x20 or n == 0 or n == 10 then break end
        prev = at(t, i); i = i + 1; c = at(t, i)
        if n == 0x5E then break end
    end
    return w
end
function Renderer:height(f, t, lead, fl, maxw, wrap) for _ in next, NOJIT do end       -- 0x591FA0
    local h, any, brk, lw, prev = 0, true, false, 0, 0
    if #t == 0 or t[1] == 0 then return f32(h + f.lineF) end
    local i = 0
    while i < #t and t[i + 1] ~= 0 do for _ in next, NOJIT do end
        local c = t[i + 1]
        local function nl() for _ in next, NOJIT do end brk = false; lw = 0; any = false; h = f32(lead + h + f.lineF) end
        if c == 10 or c == 0x5E then nl()
        elseif c ~= 0xD then
            local g = self:glyph(f, band(c, 0xFF))
            if g then any = true end
            if wrap ~= 0 and maxw ~= 0 then
                if c == 0x20 and u32(maxw) < self:wordWidth(f, t, i, fl) + lw then brk = true end
                lw = f32(self:advance(f, c, prev, fl) + lw)
            end
            if brk then nl() end
        end
        prev = c
        i = i + 1
    end
    if not any then return h end
    return f32(h + f.lineF)
end
-- 0x5918F0: the label's language string unless flag 2; else the raw text ("UNLOCALIZED" 0x136E857F when not empty)
local CODES = {}                                            -- string -> its code array (never changed by the callers)
local function codesOf(s) for _ in next, NOJIT do end
    local c = CODES[s]
    if not c then c = codes(s); CODES[s] = c end
    return c
end
function Renderer:text(o) for _ in next, NOJIT do end
    local E = self.E
    local L = self._look                                    -- label hash -> the language string (or false), per renderer
    if not L then L = {}; self._look = L end
    local function look(h) for _ in next, NOJIT do end
        local v = L[h]
        if v == nil then
            v = false
            local S, slots = E.data.strings, E.data.languageSlots or { "Global", "Frontend" }
            local k = string.format("%08x", u32(h))
            for _, sl in ipairs(slots) do for _ in next, NOJIT do end
                if S[sl] and U.key(S[sl], k) ~= nil then v = U.key(S[sl], k); break end
            end
            L[h] = v
        end
        return v or nil
    end
    if band(o.flags, 2) == 0 then local l = look(o.label_hash or 0); if l ~= nil then return codesOf(l) end end
    local raw = o.runtimeText ~= nil and o.runtimeText or (o.text or "")
    if #raw > 0 and band(o.flags, 2) == 0 then local u = look(0x136E857F); if u ~= nil then return codesOf(u) end end
    return codesOf(raw)
end
-- 0x5A17A0
function Renderer:string(o) for _ in next, NOJIT do end
    local f = self:font(o.tex_hash or 0)
    if not f or not f._tex then return nil end
    local r = self:objMatrix(o, o.slot, 1)                  -- scale 2.0 only for languages 0xB..0xD
    local T = ident(); T[13] = 320; T[14] = 240
    local Mx = mul(r.M, T)
    local t = self:text(o)
    -- (E.cull: first with a width no text can pass, #t x the font's widest advance, which skips the measuring)
    if self.E.cull and self:textOff(f, t, o, Mx, #t * self:maxAdvance(f)) then return {} end
    local sw = u32(o.max_width or 0)
    local maxw = f32(sw)
    if maxw == 0 then maxw = 3.4028234663852886e38 end
    local w = self:width(f, t, 0, 0, 0)
    if sw ~= 0 and maxw < w and band(o.justification or 0, 0x10) == 0 then
        local S = ident(); S[1] = f32(maxw / w); Mx = mul(S, Mx)   -- 0x46EFB0(M, M, S) = S*M
    end
    if self.E.cull and self:textOff(f, t, o, Mx, w) then return {} end
    return self:textPolys(f, t, o, Mx, r.c)
end
local function sliceFrom(t, i) for _ in next, NOJIT do end local o = {}; for k = i + 1, #t do for _ in next, NOJIT do end o[#o + 1] = t[k] end; return o end
-- CHIP (cost, E.cull: the chip's drawers only; the parity runs keep every poly): a text object whose glyphs all fall
-- outside the 640 x 480 screen gets no polys (a long list's rows past the visible ones). The test box holds every glyph
-- textPolys could place: x within the unwrapped width either way of the anchor, y within the line count's height
-- either way, both widened by the font's largest glyph extent. A moved object (or one under a moved group) is dirty
-- (+0x2000000) and drawn anew, so a row scrolled into view gets its glyphs.
function Renderer:maxAdvance(f) for _ in next, NOJIT do end                         -- the widest glyph advance plus the largest kerning
    if not f._adv then
        local a, k = 0, 0
        for _, g in ipairs(f.glyphs) do for _ in next, NOJIT do end if math.abs(g[10]) > a then a = math.abs(g[10]) end end
        for _, e in ipairs(f.kerning or {}) do for _ in next, NOJIT do end if math.abs(e[2]) > k then k = math.abs(e[2]) end end
        f._adv = a + k
    end
    return f._adv
end
function Renderer:textOff(f, t, o, Mx, w) for _ in next, NOJIT do end
    if not f._ext then
        local ex, ey = 0, 0
        for _, g in ipairs(f.glyphs) do for _ in next, NOJIT do end
            local a = math.abs(g[6]) + math.max(g[2], 4)
            local b = math.abs(g[7] + f.adjust[1]) + g[3]
            if a > ex then ex = a end
            if b > ey then ey = b end
        end
        f._ext = { ex, ey }
    end
    local lines = 1
    local wrap = band(rshift(u32(o.justification or 0), 4), 1) ~= 0 and u32(o.max_width or 0) ~= 0
    for i = 1, #t do for _ in next, NOJIT do end
        local c = t[i]
        if c == 0 then break end
        if c == 10 or c == 0x5E or (wrap and c == 0x20) then lines = lines + 1 end
    end
    local lead = math.abs(trunc(f32(tobit(o.leading or 0) * f.adjust[2])))
    local X, Y = w + f._ext[1], lines * (f.lineF + lead) + f._ext[2]
    local left, right, up, down = true, true, true, true
    for _, c in ipairs({ { -X, -Y }, { X, -Y }, { X, Y }, { -X, Y } }) do for _ in next, NOJIT do end
        local p = xform(Mx, { c[1], c[2], 1 })
        if p[1] > 0 then left = false end
        if p[1] < 640 then right = false end
        if p[2] > 0 then up = false end
        if p[2] < 480 then down = false end
    end
    return left or right or up or down
end
-- 0x599CC0(colour, text, obj, M, ro)
function Renderer:textPolys(f, t, o, Mx, c) for _ in next, NOJIT do end
    local just, maxw, fl = u32(o.justification or 0), u32(o.max_width or 0), u32(o.flags)
    local lead = trunc(f32(tobit(o.leading or 0) * f.adjust[2]))   -- ftol((float)Sl * font +0x34)
    local wrap = band(rshift(just, 4), 1)
    local col = self:pack(c)
    local cols = { col, col, col, col }
    local w, h = self:width(f, t, fl, maxw, wrap), self:height(f, t, lead, fl, maxw, wrap)
    local function ax(wd) for _ in next, NOJIT do end if band(just, 1) ~= 0 then return f32(wd * -0.5) elseif band(just, 2) ~= 0 then return f32(-wd) end return 0 end   -- 0x575FB0
    local y = band(just, 4) ~= 0 and f32(h * -0.5) or (band(just, 8) ~= 0 and f32(-h) or 0)
    local x = ax(w)
    local x0 = x
    local polys = {}
    local counter, firstD = 0, true
    local tex = f._tex
    local i = 0
    while i < #t and t[i + 1] ~= 0 do for _ in next, NOJIT do end
        local ch = t[i + 1]
        local nxt = at(t, i + 1)
        local step = 1
        if ch ~= 0x20 or x0 ~= x or band(just, 0x10) == 0 then
            if band(fl, 0x20) == 0 and (ch == 10 or ch == 0x5E) then
                if nxt == 0 then break end
                x = ax(self:width(f, sliceFrom(t, i + 1), fl, maxw, wrap)); x0 = x
                y = f32(lead + f.lineF + y)
            else
                local wrapped = false
                if maxw ~= 0 and ch == 0x20 and band(just, 0x10) ~= 0 then
                    local ww = self:wordWidth(f, t, i, fl)
                    if maxw < (x - x0) + ww then
                        x = ax(self:width(f, sliceFrom(t, i + 1), fl, maxw, wrap)); x0 = x
                        y = f32(lead + f.lineF + y)
                        wrapped = true
                    end
                end
                if not wrapped then
                    if band(fl, 0x20) == 0 and band(fl, 0x800) == 0 and ch == 0x24 then
                        if nxt == 0x24 then step = 2; ch = 0x24; counter = counter + 1; firstD = false
                        elseif firstD then return nil end           -- returns before the submit
                    end
                    ch = self:remap(ch)
                    local g = self:glyph(f, ch)
                    if g then
                        local prevc = at(t, i + step - 2)
                        local k = (prevc ~= 0 and counter ~= 0) and self:kern(f, g, prevc) or 0
                        polys[#polys + 1] = self:glyphQuad(f, g, f32(k + x), y, cols, Mx, tex)
                        x = f32(self:advance(f, ch, counter == 0 and 0 or prevc, just) + x)
                    end
                end
            end
        end
        counter = counter + 1
        i = i + step
    end
    return polys
end
-- 0x585D10(glyph, x, y, colour, ro): [0xA97B44] = 0 (no writer), 0x9C2A3C = 4.0, 0xA5E600 = 1.0
function Renderer:glyphQuad(f, g, x, y, cols, Mx, tex) for _ in next, NOJIT do end
    local q = g._q                                          -- the parts that depend only on the glyph (per font texture)
    if not q or q.tex ~= tex then
        local gw, gh, gu, gv = g[2], g[3], g[4], g[5]
        local W, H = hdSize(tex)                            -- NFSCHDContentSupport hook at 0x585D20
        q = { tex = tex, wmin = gw < 4 and 4 or gw, gh = gh, xo = g[6], yo = g[7],
            uv = { f32((gu - 1) / W), f32((gv - 1) / H), f32((gu + gw + 1) / W), f32((gh + 1 + gv) / H) } }
        g._q = q
    end
    local X0, Y0 = f32(q.xo + x), f32(q.yo + f.adjust[1] + y)
    return self:poly(Mx, X0, Y0, f32(0 + X0 + q.wmin), f32(q.gh + Y0), q.uv, cols, tex)
end

return M
