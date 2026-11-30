--@name NFSC sculpt
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sculpt.js: the car's slot map rebuilt from a record (0x4AE930: 0x7D67A0 per slot
-- 0..0x69) and Autosculpt (the Sculpt class: load pass 0x7DC7F0, morph pass 0x7D8990, region defaults 0x7B9FB0 /
-- 0x49C8F0, slider count 0x7B9AE0, record -> ride 0x7C8E70), the state the FE's Autosculpt screens read
-- (page.sculptState). Weights, zone and split flags, the marker morph 0x5590B0 are as the JS (binary32 per operation).
-- The vertex morph 0x558E10 (base = T0 + sum_k w_k (T_k - T0)) runs on the part file's quantised deltas
-- (tools/export_chip_parts.py morph_head; CHIP DEVIATION, quantisation): Sculpt:geometry gives each morphed base solid's
-- per-vertex offsets from the part's own shape, nfsc_parts.lua turns them into the draws' vertices.
local U = require("nfsc_util.lua")
local f32 = U.f32

local M = {}

local function has(p) for _ in next, NOJIT do end return p ~= nil end

-- 0x7D67A0(slot, part, refresh) on a slot map S, with the FindPart results exported per option (o.dmg, keyed by the
-- slot in hex) and the signed MORPHTARGET_NUM (o.sc, 0x499550). info(part) -> the option record of that part.
function M.install(S, slot, part, info) for _ in next, NOJIT do end
    if (slot >= 0x32 and slot <= 0x37) or slot == 0x55 then return end      -- never set directly
    local function sc(p) for _ in next, NOJIT do end local o = has(p) and info(p) or nil; return o and (o.sc or 0) or 0 end
    local function put(s, v) for _ in next, NOJIT do end S[s] = v end                                   -- nil deletes
    local function dm(p, s) for _ in next, NOJIT do end
        local o = info(p)
        local d = o and o.dmg and U.key(o.dmg, string.format("%x", s))
        return d
    end
    if slot == 0x17 then
        local fb, rb, sk = S[0x48], S[0x4A], S[0x4F]
        if not has(part) then
            if not has(fb) or sc(fb) < 1 then S[0x32] = nil end
            if not has(rb) or sc(rb) < 1 then S[0x35] = nil end
            if not has(sk) or sc(sk) < 1 then for _, s in ipairs({ 0x33, 0x34, 0x36, 0x37 }) do for _ in next, NOJIT do end S[s] = nil end end
        else
            if not has(fb) or sc(fb) < 1 then put(0x32, dm(part, 0x32)) end
            if not has(rb) or sc(rb) < 1 then put(0x35, dm(part, 0x35)) end
            if not has(sk) or sc(sk) < 1 then for _, s in ipairs({ 0x33, 0x34, 0x36, 0x37 }) do for _ in next, NOJIT do end put(s, dm(part, s)) end end
        end
    elseif (slot == 0x48 or slot == 0x4A or slot == 0x4F) and has(part) and sc(part) > 0 then
        local tgt = slot == 0x48 and { 0x32 } or slot == 0x4A and { 0x35 } or { 0x33, 0x34, 0x36, 0x37 }
        for _, s in ipairs(tgt) do for _ in next, NOJIT do end put(s, dm(part, s)) end
    end
    put(slot, part)
end

-- 0x4BA580 -> 0x7DA590 (fresh ride) -> 0x4AE930: every record slot 0..0x69 installed in order
function M.rebuild(record, info) for _ in next, NOJIT do end
    local S = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end M.install(S, s, record[s], info) end
    return S
end


-- ------------------------------------------------------------------ Autosculpt
-- 0x471080: hash continued from a seed
local function hcat(str, seed) for _ in next, NOJIT do end
    local h = seed
    for i = 1, #str do for _ in next, NOJIT do end h = (U.imul(h, 33) + string.byte(str, i)) % 4294967296 end
    return h
end
M.hcat = hcat

local Sculpt = {}
Sculpt.__index = Sculpt
M.Sculpt = Sculpt

-- meta: car.dat's meta (the sculpt.json fields: regions, consts, remap, roof_copy, damage_copy, hood_split, slots with
-- each option's {part, sc, split, mt, ...})
function Sculpt.new(meta) for _ in next, NOJIT do end
    local self = setmetatable({ meta = meta, C = meta.consts, zone = {}, split = {}, hoodFlag = 0, regionSolid = {},
        ride = {}, record = {}, solids = {}, slots = {}, partInfo = {} }, Sculpt)
    for i = 0, 21 * 11 - 1 do for _ in next, NOJIT do end self.zone[i] = 0 end
    for r = 0, 20 do for _ in next, NOJIT do end
        self.split[r] = 0
        local v, rc = {}, {}
        for z = 0, 10 do for _ in next, NOJIT do end v[z] = 0; rc[z] = 0 end
        self.ride[r] = { v = v, dirty = 0 }
        self.record[r] = rc
    end
    for _, sl in pairs(meta.slots) do for _ in next, NOJIT do end for _, o in ipairs(sl.options) do for _ in next, NOJIT do end self.partInfo[o.part] = o end end
    return self
end

-- the region's slot / lod (meta.regions is a 0-based list in the JSON: 1-based here)
local function region(self, r) for _ in next, NOJIT do end return self.meta.regions[r + 1] end

-- Car build: the ride's parts (slot -> part) and the loaded part sources (part -> nfsc_body.lua source with
-- head.morph). Solids are fresh (weights 0, 0x55EED0): the bases show their own shape until the first morph.
function Sculpt:load(slots, sources) for _ in next, NOJIT do end
    self.slots = {}
    for k, v in pairs(slots) do for _ in next, NOJIT do end self.slots[k] = v end
    self.solids = {}
    for r = 0, 20 do for _ in next, NOJIT do end
        self.regionSolid[r] = nil
        local p = self.slots[region(self, r).slot]
        local src = p ~= nil and sources[p] or nil
        local Mh = src and src.head.morph
        if type(Mh) == "table" and Mh.lod == region(self, r).lod then      -- (older part files: morph = true)
            local base = self.solids[Mh.base]
            if not base then
                base = { hash = Mh.base, src = src, morph = Mh, markers = {}, applied = false }
                local sb = U.key(Mh.solids, Mh.base)
                for i, mk in ipairs(sb.markers) do for _ in next, NOJIT do end base.markers[i] = { hash = mk.hash, matrix = { unpack(mk.matrix) } } end
                -- 0x55EDE0: each entry's solid among the loaded ones, weight 0
                base.table = {}
                for k = 0, #Mh.entries - 1 do for _ in next, NOJIT do end
                    local h = Mh.entries[k + 1]
                    base.table[k] = { hash = h, present = Mh.present[k + 1], solid = U.key(Mh.solids, h), w = 0 }
                end
                self.solids[Mh.base] = base
            end
            self.regionSolid[r] = base
        end
    end
end

-- 0x7C8E70: FE record -> ride (copy where different, dirty)
function Sculpt:recordToRide() for _ in next, NOJIT do end
    for r = 0, 20 do for _ in next, NOJIT do end
        local R, rc = self.ride[r], self.record[r]
        for z = 0, 10 do for _ in next, NOJIT do end if rc[z] ~= R.v[z] then R.v[z] = rc[z]; R.dirty = 1 end end
    end
end
-- the record's values from an FE record (rec:sculpt(): [r][z], 0-based)
function Sculpt:setRecord(v) for _ in next, NOJIT do end for r = 0, 20 do for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end self.record[r][z] = v[r][z] end end end

-- 0x7DC7F0: zone flags, then 0x7D8990
function Sculpt:loadPass() for _ in next, NOJIT do end
    for i = 0, 21 * 11 - 1 do for _ in next, NOJIT do end self.zone[i] = 0 end
    for r = 0, 20 do for _ in next, NOJIT do end
        local s = self.regionSolid[r]
        if s and s.table then
            for k = 1, 10 do for _ in next, NOJIT do end local e = s.table[k]; if e and e.present then self.zone[r * 11 + (k - 1)] = 1 end end
        end
    end
    local i = 10
    while i ~= 0 do for _ in next, NOJIT do end if self.zone[11 + i] ~= 0 then break end; i = i - 1 end
    self.zone[11 + i] = 0
    self:morphPass(true)
end

-- 0x7B9AE0: sliders of a region
function Sculpt:zoneCount(r) for _ in next, NOJIT do end
    local n = 0
    for z = 0, 10 do for _ in next, NOJIT do end if self.zone[r * 11 + z] ~= 0 then n = n + 1 end end
    if self.split[r] ~= 0 then return n - 1 end
    return n
end

-- 0x7B9FB0 (via 0x7C8E00): default slider value
function Sculpt:defaultValue(r, z) for _ in next, NOJIT do end
    local C = self.C
    if self.split[r] == 0 then return C.zero end
    if r == 3 or r == 5 then return z == 5 and C.half or C.zero end
    if r == 4 then return (self.hoodFlag ~= 0 and z == 0) and C.half or C.zero end
    if r == 6 then return z == 3 and C.half or C.zero end
    return C.zero
end

-- 0x49C8F0: FE record region := defaults
function Sculpt:resetRegion(r) for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end self.record[r][z] = self:defaultValue(r, z) end end

-- 0x7BA010 (ECX = local copy): split zone `at` from the ride's values (table: 11 source zones, 0-based list)
local function splitZone(loc, rec, r, tbl, at, C) for _ in next, NOJIT do end
    for k = 0, 10 do for _ in next, NOJIT do end loc[k] = rec[tbl[k + 1]] end
    local v = loc[at]
    local a, b = C.zero, C.zero
    if not (v <= C.half) then
        local t = f32(f32(v - C.half) + f32(v - C.half))
        if not (t > C.zero) then a = C.zero elseif C.one < t then a = C.one else a = t end
    else
        local t = f32(v + v)
        if not (t > C.zero) then b = f32(C.one - C.zero)
        else b = f32(C.one - (C.one < t and C.one or t)) end
    end
    if r == 6 then loc[at] = a; loc[at + 1] = b else loc[at] = b; loc[at + 1] = a end
end

-- 0x7D2B10(local, ride record r, r, ride)
function Sculpt:regionSetup(loc, r) for _ in next, NOJIT do end
    local Mt = self.meta
    self.hoodFlag = Mt.hood_split == true and 1 or 0     -- 0x7BA170(ride)
    local p = self.slots[region(self, r).slot]
    local info = p ~= nil and self.partInfo[p] or nil
    local fl = (info and info.split) and 1 or 0
    if r == 4 and self.hoodFlag == 0 then fl = 0 end
    self.split[r] = fl
    if fl == 0 then return end
    local R = Mt.remap and U.key(Mt.remap, tostring(r))
    if not R then return end
    splitZone(loc, self.ride[r].v, r, R.table, R.at, self.C)
end

-- 0x7D27F0: the exhaust part's zone 0 drives the rear bumper's hidden last zone
function Sculpt:exhaustToRear() for _ in next, NOJIT do end
    local p = self.slots[0x2F]
    if p == nil then return end
    local info = self.partInfo[p]
    local mt = info and bit.band(info.mt or 0, 0xFF) or 0
    if mt >= 128 then mt = mt - 256 end
    if not (mt > 0) then return end
    local i = 10
    while i ~= 0 do for _ in next, NOJIT do end if self.zone[11 + i] ~= 0 then break end; i = i - 1 end
    local v = self.ride[8].v[0]
    if v ~= self.ride[1].v[i + 1] then self.ride[1].v[i + 1] = v; self.ride[1].dirty = 1 end
end

-- 0x7D8990(ride): returns true when a base solid's weights changed (its geometry / markers are new)
function Sculpt:morphPass(haveRide) for _ in next, NOJIT do end
    local C, Mt = self.C, self.meta
    local any = false
    for j = 0, 1 do for _ in next, NOJIT do end                                         -- 0x7C8FA0
        local src, dst = self.ride[Mt.damage_copy[j + 1]].v, self.ride[19 + j]
        for z = 0, 10 do for _ in next, NOJIT do end if src[z] ~= dst.v[z] then dst.v[z] = src[z]; dst.dirty = 1 end end
    end
    if haveRide ~= false then self:exhaustToRear() end
    for r = 0, 20 do for _ in next, NOJIT do end
        local loc = {}
        for z = 0, 10 do for _ in next, NOJIT do end loc[z] = self.ride[r].v[z] end
        self:regionSetup(loc, r)
        local s = self.regionSolid[r]
        if s and s.table then
            local changed = false
            for k = 1, 10 do for _ in next, NOJIT do end
                local e = s.table[k]
                if e then
                    local d = f32(loc[k - 1] - e.w)
                    if math.abs(d) >= C.eps then e.w = loc[k - 1]; changed = true end
                end
            end
            if changed then self:morphVertices(s); self:morphMarkers(s); any = true end
        end
        for j = 0, 20 do for _ in next, NOJIT do end
            if Mt.roof_copy[j + 1] == r then                    -- 0x7B9C00
                for z = 0, 10 do for _ in next, NOJIT do end self.ride[j].v[z] = self.ride[r].v[z] end
                self.ride[j].dirty = self.ride[r].dirty
            end
        end
    end
    return any
end

-- 0x558E10 (ECX = base solid): with T0 present the base takes T0 + the weighted targets from now on (s.applied);
-- the weights in force are recorded for Sculpt:geometry (the deltas live in the part file)
function Sculpt:morphVertices(s) for _ in next, NOJIT do end
    local t0 = s.table[0]
    if not (t0 and t0.present) then return end
    s.applied = true
    s.weights = {}
    for k = 1, 10 do for _ in next, NOJIT do end
        local e = s.table[k]
        if e and e.present and e.w > 0 then s.weights[k] = e.w end   -- fcomp 0.0: skip when w <= 0
    end
    s.geomVer = (s.geomVer or 0) + 1
end

-- 0x5590B0 (ECX = base solid)
function Sculpt:morphMarkers(s) for _ in next, NOJIT do end
    local T = s.table
    local t0 = T[0] and T[0].present and T[0].solid
    if not t0 then return end
    local function find(sol, h) for _ in next, NOJIT do end
        for _, m in ipairs(sol.markers) do for _ in next, NOJIT do end if tonumber(m.hash, 16) == h then return m end end
        return nil
    end
    for _, mk in ipairs(s.markers) do for _ in next, NOJIT do end
        local h = tonumber(mk.hash, 16)
        local m0 = find(t0, hcat("_T0", h))
        if m0 then
            local out = { unpack(m0.matrix) }
            local S0 = t0.matrix
            for k = 1, 10 do for _ in next, NOJIT do end
                local e = T[k]
                if e and e.present and e.w > 0 then
                    local mk2 = find(e.solid, hcat("_T" .. k, h))
                    if mk2 then
                        local Sk, w = e.solid.matrix, e.w
                        for j = 1, 16 do for _ in next, NOJIT do end
                            out[j] = f32(f32(w * f32(f32(mk2.matrix[j] - Sk[j]) - f32(m0.matrix[j] - S0[j]))) + out[j])
                        end
                    end
                end
            end
            mk.matrix = out
        end
    end
end

-- a morphed base solid's offsets from its part's own shape: {[group] = {[vertex (0-based)] = {dx, dy, dz (m), dnx, dny,
-- dnz, du, dv}}}; nil while the base shows its own shape. Reads the part file's sparse records (u32 vertex, 8 x int16
-- over the entry's scales q) of entry 0 (T0 - base) and each weighted entry.
function Sculpt:geometry(s) for _ in next, NOJIT do end
    if not s.applied then return nil end
    local Mh, src = s.morph, s.src
    local dat, base = src.dat, src.base
    local out = {}
    for g, G in pairs(Mh.groups) do for _ in next, NOJIT do end
        local D = {}
        local function addEntry(k, w) for _ in next, NOJIT do end
            local E = U.key(G.k, tostring(k))
            if not E or E.n == 0 then return end
            local p = base + E.at
            local k8 = {}
            for c = 1, 8 do for _ in next, NOJIT do end k8[c] = w / E.q[c] end
            for _ = 1, E.n do for _ in next, NOJIT do end
                local v = U.u32le(dat, p)
                local d = D[v]
                if not d then d = { 0, 0, 0, 0, 0, 0, 0, 0 }; D[v] = d end
                for c = 1, 8 do for _ in next, NOJIT do end d[c] = d[c] + k8[c] * U.i16(dat, p + 2 + 2 * c) end
                p = p + 20
            end
        end
        if G.t0 then
            addEntry(0, 1)
            for k, w in pairs(s.weights or {}) do for _ in next, NOJIT do end addEntry(k, w) end
        end
        out[tonumber(g)] = D
    end
    return out
end

return M
