--@name NFSC parts
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The car's option parts on the chip body (the page's rebuildCar in web/index.html, SPEC 23): the record's slots ->
-- 0x4AE930's slot map (nfsc_sculpt.lua rebuild) -> the managed slots' part files swapped into the body's model set and
-- part list. Files (tools/export_chip_parts.py): parts/<car>/car.dat (the slot tables and the option parts' extra
-- textures), parts/<car|shared>/<part>.dat (a part's models). They download as they are needed; the car keeps its
-- current parts until every file of the new set has arrived.
local U = require("nfsc_util.lua")
local Body = require("nfsc_body.lua")
local SC = require("nfsc_sculpt.lua")

local M = {}
M.__index = M

-- body: the car's Body; car: its name (parts/<car>/); want(file) -> the file's bytes or nil (still downloading,
-- nfsc_cl.lua want: errors after its tries)
function M.new(body, car, want) for _ in next, NOJIT do end
    local self = setmetatable({ body = body, car = string.lower(car), want = want, srcs = {} }, M)
    local B = body.body
    -- the stock part list and model set (the rebuild starts from them, as the page's stockParts / stockModels)
    self.stockParts = {}
    for i, e in ipairs(B.parts) do for _ in next, NOJIT do end local c = {}; for k, v in pairs(e) do for _ in next, NOJIT do end c[k] = v end; self.stockParts[i] = c end
    self.stockModels = {}
    for k, v in pairs(B.models) do for _ in next, NOJIT do end self.stockModels[k] = v end
    return self
end

-- the slot tables (car.dat), once
function M:meta() for _ in next, NOJIT do end
    if self.M then return self.M end
    local dat = self.want("parts/" .. self.car .. "/car.dat")
    if not dat then return nil end
    local src = Body.source(dat, "p" .. self.car)
    self.body:addTextures(src)
    local meta = src.head.meta
    local opts, managed, slots = {}, {}, {}
    for _, v in pairs(meta.slots) do for _ in next, NOJIT do end
        managed[v.slot] = true
        if not (v.slot >= 0x32 and v.slot <= 0x37) then slots[#slots + 1] = v.slot end
        for _, o in ipairs(v.options) do for _ in next, NOJIT do end opts[o.part] = o end
    end
    for s = 0x32, 0x37 do for _ in next, NOJIT do end managed[s] = true end
    local stock = {}
    for k, p in pairs(meta.record or {}) do for _ in next, NOJIT do end stock[tonumber(k)] = p end
    self.M = { opts = opts, managed = managed, slots = slots, stock = stock, slotsRaw = meta.slots }
    return self.M
end

-- a part's file as a source (cached; nil while it downloads)
function M:part(stem) for _ in next, NOJIT do end
    local s = self.srcs[stem]
    if s then return s end
    local dat = self.want(stem .. ".dat")
    if not dat then return nil end
    s = Body.source(dat, string.gsub(stem, "[^%w]", "_"))
    for _, md in pairs(s.head.models) do for _ in next, NOJIT do end for _, d in ipairs(md.draws) do for _ in next, NOJIT do end d.src = s end end
    self.srcs[stem] = s
    return s
end

-- the record's slots (slot -> part, nil = empty; Menu.lookOf's L.slots) asked for; frame() applies them
function M:set(recSlots) for _ in next, NOJIT do end self.wanted = recSlots; self.pending = true end

-- per frame: true when the body's parts changed (the caller makes a new draw info)
function M:frame() for _ in next, NOJIT do end
    if not self.pending then return false end
    local A = self:meta()
    if not A then return false end
    -- the record the rebuild reads: the car's stock slots, the FE lists' slots from the record (index.html sculptApi)
    local record = {}
    for s, p in pairs(A.stock) do for _ in next, NOJIT do end record[s] = p end
    for _, s in ipairs(A.slots) do for _ in next, NOJIT do end record[s] = self.wanted[s] end
    local function info(p) for _ in next, NOJIT do end return A.opts[p] end
    local slots = SC.rebuild(record, info)
    local key = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end if A.managed[s] and slots[s] then key[#key + 1] = s .. "=" .. slots[s] end end
    key = table.concat(key, ",")
    if key == self.key then self.pending = false; return false end
    -- every file first: the car keeps its parts until the whole set is here
    local missing = false
    for s = 0, 0x69 do for _ in next, NOJIT do end
        local p = slots[s]
        if A.managed[s] and p then
            local o = A.opts[p]
            if o and o.bundle and not self:part(o.bundle) then missing = true end
        end
    end
    if missing then return false end
    local models, parts = {}, {}
    for k, v in pairs(self.stockModels) do for _ in next, NOJIT do end models[k] = v end
    for _, e in ipairs(self.stockParts) do for _ in next, NOJIT do end
        if not A.managed[e.slot] then local c = {}; for k, v in pairs(e) do for _ in next, NOJIT do end c[k] = v end; parts[#parts + 1] = c end
    end
    for s = 0, 0x69 do for _ in next, NOJIT do end
        local p = slots[s]
        if A.managed[s] and p then
            local o = A.opts[p]
            local src = o and o.bundle and self:part(o.bundle)
            if not src then
                parts[#parts + 1] = { slot = s, part = p, present = false, lods = {}, attrs = (o and o.attrs) or {} }
            else
                local h = src.head
                for k, md in pairs(h.models) do for _ in next, NOJIT do end models[k] = md end
                local model
                for i = 1, 5 do for _ in next, NOJIT do end if h.lods[i] then model = h.lods[i]; break end end
                -- 0x7D5500: the carbon hood's table, none for the window decal slots
                local attrs = o.attrs or {}
                local tb
                if s == 0x4E and (attrs.CARBONFIBRE or 0) ~= 0 then tb = { "900", 0x4A }
                elseif s ~= 0x58 and s ~= 0x59 then tb = { "588", 0x4A } end
                parts[#parts + 1] = { slot = s, part = p, present = h.lods[1] ~= nil, lods = h.lods, model = model,
                    attrs = attrs, table = tb }
            end
        end
    end
    local B = self.body.body
    B.models, B.parts = models, parts
    self.key, self.pending = key, false
    return true
end

return M
