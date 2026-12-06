--@name NFSC parts
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_feparts.js: the parts query 0x7CDDF0 and the FE customization record (SPEC.md 25.15),
-- data web/data/fe_parts.json (tools/export_feparts.py). The JS's comments cite every rule.
-- Part indices, slots and car types are the game's (0-based) and so are the keys of the tables built here; nil plays
-- the JS's null. Lists the JS exposes (record nodes, vinyl layers) are 1-based Lua lists.

local U = require("nfsc_util.lua")
local u32 = U.u32
local band, bor, bxor, lshift, rshift, arshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift, bit.arshift
local floor = math.floor

local M = {}

local bmemo = {}                                            -- name -> hash (pure, finite set of names)
local function bhash(s) for _ in next, NOJIT do end                                    -- 0x471050 (bytes & 0xFF)
    local m = bmemo[s]; if m then return m end
    local h = 0xFFFFFFFF
    for i = 1, #s do for _ in next, NOJIT do end h = u32(U.imul(h, 33) + string.byte(s, i)) end
    bmemo[s] = h
    return h
end
-- Attrib hash (Jenkins lookup2, init 0xABCDEF00; tools/vlthash.py)
local vmemo, vltHash0 = {}, nil
local function vltHash(str) for _ in next, NOJIT do end
    local m = vmemo[str]; if m then return m end
    m = vltHash0(str); vmemo[str] = m
    return m
end
function vltHash0(str) for _ in next, NOJIT do end
    local k = { string.byte(str, 1, -1) }
    local n = #k
    local a, b, c, i, L = 0x9E3779B9, 0x9E3779B9, 0xABCDEF00, 0, n
    local function w(t, j) for _ in next, NOJIT do end return u32((t[j + 1] or 0) + (t[j + 2] or 0) * 256 + (t[j + 3] or 0) * 65536 + (t[j + 4] or 0) * 16777216) end
    local function mix() for _ in next, NOJIT do end
        a = u32(a - b - c); a = u32(bxor(a, rshift(c, 13))); b = u32(b - c - a); b = u32(bxor(b, lshift(a, 8)))
        c = u32(c - a - b); c = u32(bxor(c, rshift(b, 13))); a = u32(a - b - c); a = u32(bxor(a, rshift(c, 12)))
        b = u32(b - c - a); b = u32(bxor(b, lshift(a, 16))); c = u32(c - a - b); c = u32(bxor(c, rshift(b, 5)))
        a = u32(a - b - c); a = u32(bxor(a, rshift(c, 3))); b = u32(b - c - a); b = u32(bxor(b, lshift(a, 10)))
        c = u32(c - a - b); c = u32(bxor(c, rshift(b, 15)))
    end
    while L >= 12 do for _ in next, NOJIT do end a = u32(a + w(k, i)); b = u32(b + w(k, i + 4)); c = u32(c + w(k, i + 8)); mix(); i = i + 12; L = L - 12 end
    c = u32(c + n)
    local t = {}
    for j = i + 1, n do for _ in next, NOJIT do end t[#t + 1] = k[j] end
    for _ = 1, 12 do for _ in next, NOJIT do end t[#t + 1] = 0 end
    a = u32(a + w(t, 0)); b = u32(b + w(t, 4))
    c = u32(c + u32(lshift(t[9] + t[10] * 256 + t[11] * 65536, 8)))
    mix()
    return c
end
local function sbyte(v) for _ in next, NOJIT do end v = band(v, 0xFF); if band(v, 0x80) ~= 0 then return v - 256 end return v end
M.bhash, M.vltHash = bhash, vltHash

-- a JSON list as a 0-based table (the game's indices), f applied to each value
local function zero(list, f) for _ in next, NOJIT do end
    local t = {}
    for i, v in ipairs(list) do for _ in next, NOJIT do end t[i - 1] = f and f(v) or v end
    return t
end

local PartsDB = {}
PartsDB.__index = PartsDB
function PartsDB.new(json) for _ in next, NOJIT do end
    local self = setmetatable({}, PartsDB)
    -- the chip's copy has its long tables split for GMod's json.decode breadth limit (tools/export_chip_fe.py chunked)
    U.unchunkFields(json)
    local D = U.unchunkFields(json.db)
    if D.packs then U.unchunkFields(D.packs) end
    self.attrs = json.parts; self.keys = json.keys
    self.count = D.part_count
    self.car, self.gv, self.nameHashes, self.feNames = {}, {}, {}, {}
    for i, p in ipairs(D.parts) do for _ in next, NOJIT do end
        self.car[i - 1] = p[1]; self.gv[i - 1] = u32(p[2]); self.nameHashes[i - 1] = u32(p[3]); self.feNames[i - 1] = u32(p[4])
    end
    self.ncars = #D.cars
    self.cars = zero(D.cars, u32)
    self.slotRows = zero(D.slot_rows, function(r) for _ in next, NOJIT do end local o = {}; for j, x in ipairs(r) do for _ in next, NOJIT do end o[j] = u32(x) end; return o end)
    self.slotOver = {}
    for i, r in ipairs(D.slot_over) do for _ in next, NOJIT do end local o = {}; for j, x in ipairs(r) do for _ in next, NOJIT do end o[j] = u32(x) end; self.slotOver[i] = o end
    self.slotGroup = zero(D.slot_group)
    self.cartypes = zero(D.cartypes)
    self.rideHeight = D.ride_height
    self.customization = D.customization or { f2120C056 = 0, f863A8D57 = 0 }
    self.lodb = D.lodb and zero(D.lodb, u32) or nil
    self.loda = D.loda and zero(D.loda, u32) or nil
    self.vinylIndex = {}
    for _, e in ipairs(D.vinyl_index or {}) do for _ in next, NOJIT do end local h = u32(e[1]); if self.vinylIndex[h] == nil then self.vinylIndex[h] = e[2] end end
    self.vinylCars = D.vinyl_car or {}; self.vinylFE = D.vinyl_fe
    if D.packs then
        self.streamed = {}
        for _, x in ipairs(D.shared or {}) do for _ in next, NOJIT do end self.streamed[u32(x)] = true end
        for _, L in pairs(D.packs) do for _ in next, NOJIT do end for _, h in ipairs(L) do for _ in next, NOJIT do end self.streamed[u32(h)] = true end end
    end
    return self
end
function PartsDB:vinylSize(h) for _ in next, NOJIT do end return self.vinylIndex[u32(h)] end
function PartsDB:resident(p) for _ in next, NOJIT do end local h = self.lodb and self.lodb[p] or 0; return h ~= 0 and self.streamed[h] == true end
function PartsDB:residentA(p) for _ in next, NOJIT do end local h = self.loda and self.loda[p] or 0; return h ~= 0 and self.streamed[h] == true end
local function A(self, p) for _ in next, NOJIT do end return self.attrs[tostring(p)] end
function PartsDB:has(p, name) for _ in next, NOJIT do end local a = A(self, p); return a ~= nil and a[name] ~= nil end       -- 0x7B00E0
function PartsDB:attr(p, name, def) for _ in next, NOJIT do end                                                           -- 0x7C27C0
    local a = A(self, p)
    if a and a[name] ~= nil then return a[name] end
    if def == nil then return 0 end
    return def
end
function PartsDB:group(p) for _ in next, NOJIT do end return sbyte(rshift(self.gv[p], 8)) end                             -- 0x7C2890
function PartsDB:level(p) for _ in next, NOJIT do end return band(rshift(self.gv[p], 5), 7) end                           -- 0x7C28C0
function PartsDB:sub(p) for _ in next, NOJIT do end return band(self.gv[p], 0x1F) end                                     -- 0x7C2900
function PartsDB:nameHash(p) for _ in next, NOJIT do end return self.nameHashes[p] end                                    -- 0x7CD930
function PartsDB:feName(p) for _ in next, NOJIT do end return self.feNames[p] end                                         -- 0x842600
function PartsDB:carName(ct) for _ in next, NOJIT do end return self.cartypes[ct][1] end                                  -- 0x7B0290
function PartsDB:carHash(ct) for _ in next, NOJIT do end return u32(self.cartypes[ct][2]) end
function PartsDB:usage(ct) for _ in next, NOJIT do end return u32(self.cartypes[ct][3]) end                               -- car-type record +0x94
function PartsDB:solid(h) for _ in next, NOJIT do end return self.streamed ~= nil and self.streamed[u32(h)] == true end   -- 0x55B670
function PartsDB:modelA(p) for _ in next, NOJIT do end return self.loda and u32(self.loda[p]) or 0 end                    -- 0x7CDA40 with ForceLodA
-- 0x7B0360: the 7 car hashes searched for a slot (override rows {car hash, slot, 7 hashes} first); 1-based list of 7
function PartsDB:candidates(slot, ct) for _ in next, NOJIT do end
    local ch = self:carHash(ct)
    for _, o in ipairs(self.slotOver) do for _ in next, NOJIT do end
        if o[1] == ch and o[2] == slot then local r = {}; for j = 3, #o do for _ in next, NOJIT do end r[#r + 1] = o[j] end; return r end
    end
    local r = {}
    for j, x in ipairs(self.slotRows[slot]) do for _ in next, NOJIT do end r[j] = x == 0xFFFFFFFF and ch or x end
    return r
end
-- 0x558480: first record with car byte == key (binary search, then back to the first)
function PartsDB:bsearch(key) for _ in next, NOJIT do end
    local lo, hi = 0, self.count - 1
    while lo <= hi do for _ in next, NOJIT do end
        local mid = arshift(lo + hi, 1)
        local b = self.car[mid]
        if key < b then hi = mid - 1
        elseif key > b then lo = mid + 1
        else
            while mid > 0 and self.car[mid - 1] == key do for _ in next, NOJIT do end mid = mid - 1 end
            return mid
        end
    end
    return -1
end
-- 0x7CDDF0: the next part (global index) or nil
function PartsDB:find(ct, slot, name, after, level) for _ in next, NOJIT do end
    name = name or 0
    if level == nil then level = 0xFFFFFFFF end
    local cand, group = self:candidates(slot, ct), self.slotGroup[slot]
    local start = 0
    if after ~= nil then
        start = 7
        for i = 0, 6 do for _ in next, NOJIT do end if self.cars[self.car[after]] == cand[i + 1] then start = i; break end end
        if start == 7 then return nil end
    end
    for ci = start, 6 do for _ in next, NOJIT do end
        local ch = cand[ci + 1]
        if ch ~= 0 then
            local from
            local ok = true
            if after == nil or ci ~= start then
                local key = 0xFF
                for i = 0, self.ncars - 1 do for _ in next, NOJIT do end if self.cars[i] == ch then key = band(i, 0xFF); break end end
                local f = self:bsearch(key)
                if f < 0 then ok = false else from = f end
            else from = after + 1 end
            if ok then
                for p = from, self.count - 1 do for _ in next, NOJIT do end
                    if self.cars[self.car[p]] == ch then
                        if self:group(p) == group and (name == 0 or self:nameHash(p) == u32(name)) then
                            if u32(level) == 0xFFFFFFFF or self:level(p) == level then return p end
                        end
                    end
                end
            end
        end
    end
    return nil
end
function PartsDB:list(ct, slot) for _ in next, NOJIT do end
    local out = {}
    local p = self:find(ct, slot)
    while p ~= nil do for _ in next, NOJIT do end out[#out + 1] = p; p = self:find(ct, slot, 0, p) end
    return out
end
function PartsDB:byName(ct, slot, fmt) for _ in next, NOJIT do end return self:find(ct, slot, bhash((string.gsub(fmt, "%%s", self:carName(ct), 1)))) end
M.PartsDB = PartsDB

-- ------------------------------------------------------------------ the FE customization record
local FERecord = {}
FERecord.__index = FERecord
function FERecord.new(db, cartype) for _ in next, NOJIT do end return setmetatable({ db = db, cartype = cartype, nodes = {}, extra = {} }, FERecord) end
function FERecord:cat(slot) for _ in next, NOJIT do end return self.db.slotGroup[slot] end
-- 0x4ADBF0(head, cartype, slot): the first installed node of the slot's category
function FERecord:installed(slot) for _ in next, NOJIT do end
    local c = self:cat(slot)
    for _, v in ipairs(self.nodes) do for _ in next, NOJIT do end
        local p = arshift(v, 1)
        if p < self.db.count and self.db:group(p) == c and band(v, 1) ~= 0 then return p end
    end
    return nil
end
function FERecord:owns(p) for _ in next, NOJIT do end                                  -- 0x4ADE90
    if p == nil or p < 0 or p >= 0x7FFF then return false end
    for _, v in ipairs(self.nodes) do for _ in next, NOJIT do end if arshift(v, 1) == p then return true end end
    return false
end
function FERecord:set(slot, p, ct, flag) for _ in next, NOJIT do end if flag and flag ~= 0 then self:set1(ct, slot, p) else self:set0(ct, slot, p) end end   -- 0x4BAC50
-- 0x4BA610
function FERecord:set0(ct, slot, p) for _ in next, NOJIT do end
    if p == nil then self:clear0(ct, slot); return 1 end
    if p < 0 or p > 0x7FFE then return 0 end
    local c = self:cat(slot)
    local found = false
    for i, v in ipairs(self.nodes) do for _ in next, NOJIT do end
        local q = arshift(v, 1)
        if q < self.db.count and self.db:group(q) == c then
            if q == p then self.nodes[i] = bor(v, 1); found = true else self.nodes[i] = band(v, 0xFFFE) end
        end
    end
    if not found then self.nodes[#self.nodes + 1] = band(bor(lshift(p, 1), 1), 0xFFFF) end
    return 1
end
-- 0x4BA750
function FERecord:set1(ct, slot, p) for _ in next, NOJIT do end
    if p == nil then self:clear1(ct, slot); return 1 end
    if p < 0 or p >= 0x7FFF then return 0 end
    local c = self:cat(slot)
    local found = false
    local i = 1
    while i <= #self.nodes do for _ in next, NOJIT do end
        local q = arshift(self.nodes[i], 1)
        if q < self.db.count and self.db:group(q) == c then
            if q == p then self.nodes[i] = bor(self.nodes[i], 1); found = true; i = i + 1 else table.remove(self.nodes, i) end
        else i = i + 1 end
    end
    if not found then self.nodes[#self.nodes + 1] = band(bor(lshift(p, 1), 1), 0xFFFF) end
    return 1
end
-- 0x4ADC80
function FERecord:clear0(ct, slot) for _ in next, NOJIT do end
    for _, p in ipairs(self.db:list(ct, slot)) do for _ in next, NOJIT do end
        for i, v in ipairs(self.nodes) do for _ in next, NOJIT do end if arshift(v, 1) == p then self.nodes[i] = band(v, bor(0xFE, 0xFF00)); break end end
    end
end
-- 0x4ADD40: indices 0..n-1 (n = the length before); after a removal the next node moves to i and is skipped
function FERecord:clear1(ct, slot) for _ in next, NOJIT do end
    local n = #self.nodes
    for _, p in ipairs(self.db:list(ct, slot)) do for _ in next, NOJIT do end
        for i = 0, n - 1 do for _ in next, NOJIT do end
            if i < #self.nodes and arshift(self.nodes[i + 1], 1) == p then table.remove(self.nodes, i + 1) end
        end
    end
end
-- performance pairs record +4 + 8.type {level, tune code} and the owned bits at +0x3C (bit 3.type + level)
function FERecord:perfPair(t) for _ in next, NOJIT do end local p = self.extra.perf; if p then return p[t + 1] end return { 0, 0 } end
function FERecord:setPerf(t, pair) for _ in next, NOJIT do end                         -- 0x4C4760
    if not self.extra.perf then self.extra.perf = { { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } } end
    if not self.extra.owned then self.extra.owned = { 0, 0, 0, 0 } end
    self.extra.perf[t + 1] = { U.toi32(pair[1]), U.toi32(pair[2]) }
    local n = 3 * t + U.toi32(pair[1])
    local i = U.trunc(n / 8)
    self.extra.owned[i + 1] = band(bor(self.extra.owned[i + 1], lshift(1, n % 8)), 0xFF)
end
function FERecord:ownsPerf(t, level) for _ in next, NOJIT do end                       -- 0x4C47B0
    local n = 3 * t + level
    local o = self.extra.owned
    return o ~= nil and band(o[U.trunc(n / 8) + 1], lshift(1, n % 8)) ~= 0
end
function FERecord:copyFrom(r) for _ in next, NOJIT do end                              -- 0x4BAF00
    if r == self then return end
    self.cartype = r.cartype
    local n = {}
    for i, v in ipairs(r.nodes) do for _ in next, NOJIT do end n[i] = v end
    self.nodes = n
    self.extra = U.deepCopy(r.extra)
end
function FERecord:clone() for _ in next, NOJIT do end local r = FERecord.new(self.db, self.cartype); r:copyFrom(self); return r end
-- paint entries, record +0xC0 + 6n (n = 0 body, 1 rims) (the JS's notes)
function FERecord:paint(n) for _ in next, NOJIT do end
    local e = self.extra.paint and self.extra.paint[n + 1]
    if e then return { swatch = e.swatch, group = e.group, b4 = e.b4, b5 = e.b5 } end
    return { swatch = nil, group = nil, b4 = 0, b5 = 0 }
end
function FERecord:setPaint(n, e) for _ in next, NOJIT do end
    if n < 0 or n > 1 then return end
    if not self.extra.paint then self.extra.paint = { false, false } end
    self.extra.paint[n + 1] = { swatch = e.swatch, group = e.group, b4 = band(e.b4, 0xFF), b5 = band(e.b5, 0xFF) }
end
-- Autosculpt values, record +0xCC: 21 regions x 11 floats (SPEC 23); regions and zones 0-based keys
function FERecord:sculpt() for _ in next, NOJIT do end
    if not self.extra.sculpt then
        local s = {}
        for r = 0, 20 do for _ in next, NOJIT do end local z = {}; for k = 0, 10 do for _ in next, NOJIT do end z[k] = 0 end; s[r] = z end
        self.extra.sculpt = s
    end
    return self.extra.sculpt
end
function FERecord:sculptGet(r, z) for _ in next, NOJIT do end return self:sculpt()[r][z] end                         -- 0x49C790
function FERecord:sculptSet(r, z, v) for _ in next, NOJIT do end self:sculpt()[r][z] = U.f32(v) end                  -- 0x49C770
function FERecord:sculptCopy(r) for _ in next, NOJIT do end local o = {}; for z = 0, 10 do for _ in next, NOJIT do end o[z] = self:sculpt()[r][z] end; return o end   -- 0x49C860
function FERecord:sculptRegion(r, vals) for _ in next, NOJIT do end local s = self:sculpt(); for z = 0, 10 do for _ in next, NOJIT do end s[r][z] = vals[z] end end    -- 0x49C7D0
-- ---- vinyl layers (record +2, top layer first; the JS's node format)
function FERecord:vinyl() for _ in next, NOJIT do end if not self.extra.vinyl then self.extra.vinyl = {} end return self.extra.vinyl end
function FERecord:vinylCount() for _ in next, NOJIT do end local n = #self:vinyl(); if n < 0x2BC then return n end return 0 end        -- 0x4AE670
function FERecord:vinylNode(i) for _ in next, NOJIT do end if i >= 0 and i < 0x2BC then return self:vinyl()[i + 1] end return nil end  -- 0x4AE5C0
function FERecord:vinylPart(i) for _ in next, NOJIT do end local L = self:vinylNode(i); return L and L.part or nil end                 -- 0x4AE570
local function newColours() for _ in next, NOJIT do end local c = {}; for i = 1, 4 do for _ in next, NOJIT do end c[i] = { part = nil, b1 = 0, b2 = 0 } end; return c end
function FERecord:vinylInsert(p) for _ in next, NOJIT do end                           -- 0x4AE460 -> 0x4ADF50
    if p == nil or p < 0 or p >= 0x7FFF then return end
    table.insert(self:vinyl(), 1, { part = p, x = 0, y = 0, a = 0, b = 0, sx = 0, sy = 0, mirror = 0, colours = newColours() })
end
function FERecord:vinylRemove(i) for _ in next, NOJIT do end local V = self:vinyl(); if i >= 0 and i < #V then table.remove(V, i + 1) end end   -- 0x4AE900
function FERecord:vinylSwap(up, i) for _ in next, NOJIT do end                         -- 0x4BACD0 -> 0x4B80F0
    local V = self:vinyl()
    local j = up and i - 1 or i + 1
    if i < 0 or j < 0 or i >= #V or j >= #V then error("0x4B80F0: layer position outside the list (" .. i .. ", " .. j .. ")") end
    V[i + 1], V[j + 1] = V[j + 1], V[i + 1]
end
function FERecord:vinylSetPart(i, p) for _ in next, NOJIT do end                       -- 0x4AE3E0
    if p == nil or p < 0 or p >= 0x7FFF then return end
    local L = self:vinylNode(i)
    if L then L.part = p end
end
function FERecord:vinylSetColour(i, c, b1, b2, p) for _ in next, NOJIT do end          -- 0x4AE490
    local L = self:vinylNode(i)
    if not L then return end
    local C = L.colours[c + 1]
    C.b1 = band(b1, 0xFF); C.b2 = band(b2, 0xFF)
    if p == nil then C.part = nil elseif p >= 0 and p < 0x7FFF then C.part = p end
end
function FERecord:vinylColour(i, c, out) for _ in next, NOJIT do end                   -- 0x4AE5F0
    local L = self:vinylNode(i)
    if not L then out.part = nil; return out end
    local C = L.colours[c + 1]
    out.b1 = C.b1; out.b2 = C.b2; out.part = C.part
    return out
end
function FERecord:vinylClearColours(i) for _ in next, NOJIT do end local L = self:vinylNode(i); if L then for _, C in ipairs(L.colours) do for _ in next, NOJIT do end C.part = nil; C.b1 = 0; C.b2 = 0 end end end   -- 0x4AE510
function FERecord:vinylResetTransform(i) for _ in next, NOJIT do end local L = self:vinylNode(i); if L then L.x = 0; L.y = 0; L.a = 0; L.b = 0; L.sx = 0; L.sy = 0 end end            -- 0x4AE820
function FERecord:vinylSetMirror(i, m) for _ in next, NOJIT do end local L = self:vinylNode(i); if L then L.mirror = band(m, 1) end end                                               -- 0x4AE870
function FERecord:vinylMirror(i) for _ in next, NOJIT do end local L = self:vinylNode(i); if L then return band(L.mirror, 1) end return 0 end                                         -- 0x4AE8C0
function FERecord:vinylClear() for _ in next, NOJIT do end self.extra.vinyl = {} end                                                                                                   -- 0x4AEE50
function FERecord:vinylSnapshot() for _ in next, NOJIT do end return U.deepCopy(self:vinyl()) end                                                                                      -- 0x4BAE30
function FERecord:vinylCopyFrom(list) for _ in next, NOJIT do end self.extra.vinyl = U.deepCopy(list) end                                                                              -- 0x4BAEB0
function FERecord:setFlag46C(b) for _ in next, NOJIT do end self.extra.f46C = band(b, 0xFF) end                                                                                        -- 0x49C620
-- 0x4C47F0(ride): parts of slots 0..0x69 except 0x55, the vinyl layers, the paint (the JS's notes)
function FERecord.fromRide(db, cartype, partOf, paintOf, vinylOf) for _ in next, NOJIT do end
    local r = FERecord.new(db, cartype)
    local f32 = U.f32
    for slot = 0, 0x69 do for _ in next, NOJIT do end if slot ~= 0x55 then r:set0(cartype, slot, partOf(slot)) end end
    if vinylOf then
        local K = 0.003921568859368563
        local L = vinylOf() or {}
        local n = #L
        r:vinylClear()
        local k = n - 1
        for pos = 0, n - 1 do for _ in next, NOJIT do end
            local R = L[k + 1]
            if R.part ~= nil then r:vinylInsert(R.part) end
            local N = r:vinylNode(pos)
            if N then
                local d40, d44 = u32(R.d40), u32(R.d44)
                N.x = arshift(lshift(d40, 16), 16); N.y = arshift(d40, 16)
                N.a = band(d44, 0xFF); N.b = band(rshift(d44, 8), 0xFF); N.sx = band(rshift(d44, 16), 0xFF); N.sy = rshift(d44, 24)
                N.mirror = (R.mirror and R.mirror ~= 0) and 1 or 0
                for i = 1, 4 do for _ in next, NOJIT do end
                    local c = R.colours[i] or { nil, 0, 0 }
                    local b1 = U.trunc(f32(f32(1.0 - f32((c[2] or 0) * K)) * 14.0))
                    local b2 = U.trunc(f32(f32(1.0 - f32((c[3] or 0) * K)) * 9.0))
                    local cp = c[1]
                    if cp == nil or cp < 0 or cp >= 0x7FFF then cp = nil end
                    N.colours[i] = { part = cp, b1 = band(b1, 0xFF), b2 = band(b2, 0xFF) }
                end
            end
            k = k - 1
        end
    end
    if paintOf then
        for n = 0, 1 do for _ in next, NOJIT do end
            local q = paintOf(n)
            if q then
                r:setPaint(n, { swatch = q.swatch, group = q.group, b4 = U.trunc(f32(f32(1.0 - q.t3) * 14.0)), b5 = U.trunc(f32(f32(1.0 - q.t4) * 9.0)) })
            end
        end
    end
    return r
end
M.FERecord = FERecord
return M
