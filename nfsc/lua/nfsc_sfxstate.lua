--@name NFSC sound state
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sfxstate.js (SPEC.md 26.12): Attrib instances over data/sound/attrib.json, the car
-- struct's Attrib part (0x51DC80) and the car state S (EAXTunerCar). f32 per op; the JS's comments cite every rule.
-- A layout / table element is a byte string read through View (the JS's DataView, little-endian).

local U = require("nfsc_util.lua")
local f32 = U.f32
local band, arshift, lshift = bit.band, bit.arshift, bit.lshift

local M = {}
local function hex(n) for _ in next, NOJIT do end return string.format("%08x", U.u32(n)) end
local function bytes(h) for _ in next, NOJIT do end
    local t = {}
    for i = 1, #h - 1, 2 do for _ in next, NOJIT do end t[#t + 1] = string.char(tonumber(string.sub(h, i, i + 1), 16)) end
    return table.concat(t)
end
M.hex, M.bytes = hex, bytes

-- a little-endian byte view (reads past the end give 0, as the zero block's)
local View = {}
View.__index = View
function M.View(s) for _ in next, NOJIT do end return setmetatable({ s = s }, View) end
local function byteAt(s, o) for _ in next, NOJIT do end return string.byte(s, o + 1) or 0 end
function View:u8(o) for _ in next, NOJIT do end return byteAt(self.s, o) end
function View:u16(o) for _ in next, NOJIT do end return byteAt(self.s, o) + byteAt(self.s, o + 1) * 256 end
function View:s16(o) for _ in next, NOJIT do end local v = self:u16(o); if v >= 32768 then return v - 65536 end return v end
function View:u32(o) for _ in next, NOJIT do end local s = self.s; return byteAt(s, o) + byteAt(s, o + 1) * 256 + byteAt(s, o + 2) * 65536 + byteAt(s, o + 3) * 16777216 end
function View:i32(o) for _ in next, NOJIT do end local v = self:u32(o); if v >= 2147483648 then return v - 4294967296 end return v end
function View:f32(o) for _ in next, NOJIT do end return U.bitsF32(self:u32(o)) end
local ZERO_BLOCK = M.View(string.rep("\0", 0x200))
M.ZERO_BLOCK = ZERO_BLOCK

-- an Attrib instance (collection cls:key)
local I = {}
I.__index = I
M.Instance = I
function I.new(db, cls, key) for _ in next, NOJIT do end
    local self = setmetatable({ db = db, cls = U.u32(cls), key = U.u32(key), F = {} }, I)
    local c = U.key(db.coll, hex(cls) .. ":" .. hex(key))
    self.c = (c and not c.missing) and c or nil
    self.null = self.c == nil
    self.ckey = self.c and self.key or 0
    self.L = self.c and M.View(bytes(self.c.layout)) or ZERO_BLOCK
    return self
end
function I:f32(o) for _ in next, NOJIT do end return self.L:f32(o) end
function I:i32(o) for _ in next, NOJIT do end return self.L:i32(o) end
function I:u32(o) for _ in next, NOJIT do end return self.L:u32(o) end
function I:u16(o) for _ in next, NOJIT do end return self.L:u16(o) end
function I:s16(o) for _ in next, NOJIT do end return self.L:s16(o) end
function I:u8(o) for _ in next, NOJIT do end return self.L:u8(o) end
function I:ref(o) for _ in next, NOJIT do end return { cls = self:u32(o), key = self:u32(o + 4) } end
function I:str(o) for _ in next, NOJIT do end
    if not self.c then return nil end
    local v = U.key(self.c.strs, string.format("%x", o))
    return v
end
local function fieldOf(self, fk) for _ in next, NOJIT do end return self.c and U.key(self.c.fields, hex(fk)) or nil end
function I:count(fk) for _ in next, NOJIT do end local f = fieldOf(self, fk); return f and #f.elems or 0 end
function I:name(fk, i) for _ in next, NOJIT do end
    i = i or 0
    local f = fieldOf(self, fk)
    if f and f.names and i >= 0 and i < #f.names then return f.names[i + 1] end
    return nil
end
function I:field(fk, i) for _ in next, NOJIT do end
    i = i or 0
    local f = fieldOf(self, fk)
    if not f or i < 0 or i >= #f.elems then return ZERO_BLOCK end
    local id = hex(fk) .. "/" .. i
    local v = self.F[id]
    if not v then v = M.View(bytes(f.elems[i + 1])); self.F[id] = v end
    return v
end

local DB = {}
DB.__index = DB
M.AttribDB = DB
function DB.new(json) for _ in next, NOJIT do end return setmetatable({ cars = json.cars, coll = json.coll, classes = json.classes }, DB) end
function DB:inst(cls, key) for _ in next, NOJIT do end return I.new(self, cls, key) end
function DB:fromRef(r) for _ in next, NOJIT do end return I.new(self, r.cls, r.key) end

-- the pvehicle instance C+0x1DC as the sound side reads it; levels / maxLevels: 0-based per upgrade type
local PV = {}
PV.__index = PV
M.PVehicleSnd = PV
function PV.new(db, car, levels, maxLevels) for _ in next, NOJIT do end
    local r = U.key(db.cars, car)
    if not r then error("no sound attrib for " .. tostring(car)) end
    local self = setmetatable({ r = r }, PV)
    local function g(t, k) for _ in next, NOJIT do end return U.toi32(t[k] or 0) end
    self.lv = { eng = g(levels, 4), trans = g(levels, 3), ind = g(levels, 5) }
    self.max = { x38 = g(maxLevels, 4), x44 = g(maxLevels, 3), x3C = g(maxLevels, 5) }
    self.truck = r.truck or 0
    return self
end
function PV:arr(nm) for _ in next, NOJIT do end return self.r[nm] or {} end
function PV:count(nm) for _ in next, NOJIT do end return #self:arr(nm) end
-- element i (0-based) as a 1-based triple {cls, key, byte}; out of range: the zero block {0, 0, 0}
function PV:elem(nm, i) for _ in next, NOJIT do end
    local a = self:arr(nm)
    if i >= 0 and i < #a then local e = a[i + 1]; return { e[1], e[2], e[3] or 0 } end
    return { 0, 0, 0 }
end

-- 0x53B570(C, n)
function M.tuneIndex(C, pv, arg, raceFlag) for _ in next, NOJIT do end
    local n = pv.lv.eng
    local mx = pv.max.x38
    local cnt = pv:count("tune")
    local bl = raceFlag and 1 or 0
    if C.x21C == 1 then
        local e = arg > 0 and arg or 0
        if mx < e then e = mx end
        n = e
    end
    local idx = 0
    if not (C.x21C ~= 0 and bl ~= 0) then
        local c = 0
        if n >= 1 then c = mx == 1 and 1 or n - 1 end
        if c < 0 then c = 0 end
        idx = cnt - 1 < c and cnt - 1 or c
    end
    local e = bl ~= 0 and pv:elem("race", 0) or pv:elem("tune", idx)
    return { cls = 0xBD259E63, key = U.u32(e[2]), idx = idx }
end
-- 0x6C2FC0: the first strictly largest TORQUE value (start 0.0)
function M.peakTorque(torque) for _ in next, NOJIT do end
    local mx = 0
    for _, v in ipairs(torque) do for _ in next, NOJIT do end v = f32(v); if v > mx then mx = v end end
    return mx
end
-- the Attrib part of the car struct (0x51DC80)
function M.carStructAttrib(db, C, pv, eng, trans, opts) for _ in next, NOJIT do end
    opts = opts or {}
    C.x1D8 = (trans.GEAR_RATIO and #trans.GEAR_RATIO or 0) - 1
    local a8dd24 = U.toi32(opts.a8dd24 or 0)
    if C.x21C == 0 then a8dd24 = pv.lv.eng end
    local t = M.tuneIndex(C, pv, a8dd24, opts.raceFlag)
    C.x20C = db:inst(t.cls, t.key)
    C.x1DC = pv
    C.x1EC = db:inst(0x50EAB0E6, db:fromRef(C.x20C:ref(0)).ckey)
    C.x1FC = db:fromRef(C.x20C:ref(0xC))
    C.x00 = M.peakTorque(eng.TORQUE or {})
    C.x04 = f32(eng.MAX_RPM); C.x08 = f32(eng.IDLE); C.x0C = f32(eng.RED_LINE)
    return { a8dd24 = a8dd24, tune = t }
end
function M.newGlobals() for _ in next, NOJIT do end return { a8e150 = nil, a8e154 = nil } end

-- the car state S (EAXTunerCar)
local CS = {}
CS.__index = CS
M.CarState = CS
function CS.new(db, kind, index) for _ in next, NOJIT do end
    local self = setmetatable({ db = db }, CS)
    self.x10 = index; self.x14 = kind; self.x20 = {}; self.x24 = {}; self.x34 = nil; self.x3C = 0; self.x40 = 0
    self.x44 = 0; self.x58 = nil; self.x70 = 0; self.x74 = 0; self.x78 = 0; self.x7C = 0
    self.x5C = 0; self.x60 = 0; self.x64 = 0; self.x68 = 0; self.x6C = 0
    self.x98 = 0; self.x9C = 2; self.xA0 = 2; self.xA4 = 0; self.xA8 = 0; self.xAC = 0; self.xB0 = 0
    self.xB4 = 0; self.xB8 = 0; self.xBC = 0
    self.xC0 = db:inst(0, 0); self.xD0 = db:inst(0, 0); self.xE0 = db:inst(0, 0)
    self.xF0 = db:inst(0, 0); self.x100 = db:inst(0, 0); self.x110 = db:inst(0, 0)
    self.x128 = 0; self.x130 = 0; self.x134 = 0; self.x138 = 0; self.x139 = 1
    return self
end
function CS:vf40() for _ in next, NOJIT do end return self.xA0 end
function CS:vf4C() for _ in next, NOJIT do end self.xBC = 0; return 0 end
function CS:vf48(mover) for _ in next, NOJIT do end
    if not mover then self.xB8 = 0; return end
    self.xB8 = mover.kind == 1 and 1 or 0
    self.xB4 = self.xB8 ~= 0 and arshift(lshift(mover.view, 16), 16) or 5
end
-- attach vf0C 0x53B270(C)
function CS:attach(C, G) for _ in next, NOJIT do end
    local db = self.db
    self.x34 = C
    local function any(mask) for _ in next, NOJIT do end for _, o in ipairs(self.x24) do for _ in next, NOJIT do end if band(o.x1C, 0x7F0) == mask then return true end end return false end
    self.x98 = any(0x20) and 2 or (any(0x10) and 1 or 0)
    self.xC0 = db:inst(0xBD259E63, C.x20C.ckey)
    self.xD0 = db:inst(0x50EAB0E6, C.x1EC.ckey)
    if not self.xD0.null then
        self.x110 = db:fromRef(self.xD0:ref(0x10))
        self.xE0 = db:inst(0x50EAB0E6, C.x1FC.ckey)
    end
    local pv = C.x1DC
    local function pick(nm, lvl, mx) for _ in next, NOJIT do end
        local n = pv:count(nm)
        local lim = lvl - mx + n
        local k = 0
        for i = 0, n - 1 do for _ in next, NOJIT do end if not (pv:elem(nm, i)[3] < lim) then break end; k = i end
        return pv:elem(nm, k)
    end
    local sp = pick("shift", pv.lv.trans, pv.max.x44)
    self.xF0 = db:inst(sp[1], sp[2])
    if not G.a8e150 then G.a8e150 = self end
    if not G.a8e154 then
        local ts = pick("turbo", pv.lv.ind, pv.max.x3C)
        self.x100 = db:inst(ts[1], ts[2])
        G.a8e154 = self
    else
        self.x100 = db:inst(0x55624A85, G.a8e154.x100.ckey)
    end
    self.x1C = C
    self.x38 = 1
    for _, o in ipairs(self.x20) do for _ in next, NOJIT do end o:vf1C() end
    for _, o in ipairs(self.x24) do for _ in next, NOJIT do end o:vf18() end
end
return M
