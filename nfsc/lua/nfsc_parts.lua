--@name NFSC parts
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The car's customization on the chip body: what the web page's showCar applies through its panels (web/index.html
-- rebuildCar, rimApi, the window decals, genericVinyl, applyTables; SPEC 20.4, 23):
--   parts:      the record's slots -> 0x4AE930's slot map (nfsc_sculpt.lua rebuild) -> the managed slots' part files
--               swapped into the body's model set and part list;
--   Autosculpt: the record's values (+0xCC) -> ride -> the load pass 0x7DC7F0 / morph pass 0x7D8990 on the parts'
--               solids (nfsc_sculpt.lua Sculpt): morphed base solids get new vertices (their draws' morphD) and markers;
--   rims:       slot 0x54's table records (options.rims), its textures and light materials (rims/<part>.dat), the
--               DUMMY_WHEEL composite (0x7D18E0 -> 0x7B2E80, made by the exporter) and the rim material CRI +0x40C
--               (STOCK_MATERIAL, or paint record 1 = record paint entry 1 when the rim's upgrade level > 0 or with
--               ExtendedCustomization's AllowStockRimsPaint);
--   decals:     records +0xC78 / +0xC84 = the slot-0x64 / 0x65 part's texture when slot 0x58 / 0x59 is filled
--               (options.decals; textures in decals.dat), else the default texture;
--   generic vinyl: slot 0x5E's table records and GENERIC_<TEXTURE> skin (vinyl/<car>.json, generic/<hash>.dat);
--   layered vinyls: the record's layers (+2) -> ride (0x4AE930) -> the compositor (nfsc_vinyl.lua, 1024 x 1024 canvas,
--               PORT_EXCEPTIONS 29) -> a PNG (nfsc_png.lua) as ride +0x48's skin (DUMMY_SKIN<n>) and the skin records
--               of the tables (0x7CE880 [0xEA], layers present); index.html vinylApply. The compositor runs as a job
--               over frames (tick); the car keeps its last skin until the new one is made.
-- The CarRenderInfo tables are rebuilt from the stock ones in the page's order (rim, layers, generic, decals, EC's tyres and plate).
-- Files download as they are needed; the car keeps its current look until every file of the new one has arrived (a
-- file that fails is left out, as the page goes on without it).
local U = require("nfsc_util.lua")
local Body = require("nfsc_body.lua")
local SC = require("nfsc_sculpt.lua")
local CUST = require("nfsc_custom.lua")
local DR = require("nfsc_draw.lua")
local VINYL = require("nfsc_vinyl.lua")
local PNG = require("nfsc_png.lua")
local SKIN = 1024                                          -- the chip's compositor canvas (PORT_EXCEPTIONS 29)
local f32 = U.f32

local M = {}
M.__index = M

-- body: the car's Body; car: its name (parts/<car>/); want(file) -> the file's bytes, nil while it downloads, false
-- when it failed
function M.new(body, car, want) for _ in next, NOJIT do end
    local self = setmetatable({ body = body, car = string.lower(car), want = want, srcs = {}, files = {} }, M)
    local B = body.body
    -- the stock part list, model set and tables (the rebuild starts from them, as the page's stockParts / stockModels /
    -- _baseTables)
    self.stockParts = {}
    for i, e in ipairs(B.parts) do for _ in next, NOJIT do end local c = {}; for k, v in pairs(e) do for _ in next, NOJIT do end c[k] = v end; self.stockParts[i] = c end
    self.stockModels = {}
    for k, v in pairs(B.models) do for _ in next, NOJIT do end self.stockModels[k] = v end
    self.baseTables = U.deepCopy(B.tables or {})
    self.baseMaterials = {}
    for k, v in pairs(B.materials) do for _ in next, NOJIT do end self.baseMaterials[k] = v end
    self.baseCri40c = U.key(B.cri_materials, "40c")
    self.pending = true                                    -- the stock look first (the page's load: rebuildCar)
    return self
end

-- a file as a source (cached): the source, nil while it downloads, false when it failed
local function sourceOf(self, file, tag) for _ in next, NOJIT do end
    local s = self.srcs[file]
    if s ~= nil then return s end
    local dat = self.want(file)
    if dat == nil then return nil end
    if dat == false then self.srcs[file] = false; return false end
    s = Body.source(dat, tag)
    self.srcs[file] = s
    return s
end
-- a JSON file decoded (cached), nil / false as sourceOf
local function jsonOf(self, file) for _ in next, NOJIT do end
    local j = self.files[file]
    if j ~= nil then return j end
    local s = self.want(file)
    if s == nil then return nil end
    if s and #s > 4096 then
        if not U.mayBig("json", #s) then return nil end      -- (the callers wait a frame, as for a download)
        j = U.big("json", #s, json.decode, s, true) or false
    else
        j = s and json.decode(s, true) or false
    end
    self.files[file] = j
    return j
end

-- the slot tables (car.dat), once; nil while it downloads, false when the car has no part file
function M:meta() for _ in next, NOJIT do end
    if self.M ~= nil then return self.M end
    local src = sourceOf(self, "parts/" .. self.car .. "/car.dat", "p" .. self.car)
    if src == nil then return nil end
    if src == false then self.M = false; return false end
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
    self.M = { opts = opts, managed = managed, slots = slots, stock = stock, slotsRaw = meta.slots, meta = meta,
        allow = src.head.allow_stock_rims_paint == true }
    self.sculpt = SC.Sculpt.new(meta)
    return self.M
end

-- a part's file as a source (cached; nil while it downloads, false when it failed)
function M:part(stem) for _ in next, NOJIT do end
    local s = self.srcs[stem .. ".dat"]
    if s ~= nil then return s end
    s = sourceOf(self, stem .. ".dat", string.gsub(stem, "[^%w]", "_"))
    if s then for _, md in pairs(s.head.models) do for _ in next, NOJIT do end for _, d in ipairs(md.draws) do for _ in next, NOJIT do end d.src = s end end end
    return s
end

-- the record's look asked for (nfsc_menucl.lua lookOf: slots, sculpt values, paint entry 1); frame() applies it
-- a, b the same look but for the layered vinyls (a vinyl editor step)
local function sameButVinyl(a, b) for _ in next, NOJIT do end
    if not a or not b or not a.slots or not b.slots then return false end
    local sa, sb = a.slots, b.slots
    for s = 0, 0x69 do for _ in next, NOJIT do end if sa[s] ~= sb[s] then return false end end
    local p, q = a.paint1, b.paint1
    if (p == nil) ~= (q == nil) then return false end
    if p and (p.swatch ~= q.swatch or p.group ~= q.group or p.b4 ~= q.b4 or p.b5 ~= q.b5) then return false end
    local x, y = a.sculpt, b.sculpt
    if (x == nil) ~= (y == nil) then return false end
    if x then
        for r = 0, 20 do for _ in next, NOJIT do end
            local u, v = x[r], y[r]
            if (u == nil) ~= (v == nil) then return false end
            if u then for z = 0, 10 do for _ in next, NOJIT do end if u[z] ~= v[z] then return false end end end
        end
    end
    return true
end
function M:set(L) for _ in next, NOJIT do end
    local was = self.wanted
    self.wanted = L
    -- only the layers changed since the look last applied: straight to the compositor (no look pass: the parts, tables
    -- and materials are as they were)
    if not self.pending and was and self.applied == was and sameButVinyl(was, L) then
        self.applied = L
        self:vinylStep(L)
        return
    end
    self.pending = true
end
-- the car's vinyl file (vinyl/<car>.json: preset layers, generic list, skin tables): nil while it downloads, false
-- when the car has none
function M:vinylMeta() for _ in next, NOJIT do end return jsonOf(self, "vinyl/" .. self.car .. ".json") end
-- the FE car's Autosculpt state (page.sculptState): the Sculpt of the shown car's parts (nil before car.dat)
function M:sculptState() for _ in next, NOJIT do end
    local A = self:meta()
    return A and self.sculpt or nil
end

-- ------------------------------------------------------------------ the pieces of a look
local function optionOf(list, part) for _ in next, NOJIT do end
    if part == nil or not list then return nil end
    for _, o in ipairs(list) do for _ in next, NOJIT do end if o.part == part then return o end end
    return nil
end
local function tableKey(T, k) for _ in next, NOJIT do end                              -- the tables' own key for k ("588" may decode as 588)
    if T[k] ~= nil then return k end
    local n = tonumber(k)
    if n and T[n] ~= nil then return n end
    return k
end

-- every file the look needs: true when all are here (or failed)
local function filesReady(self, A, slots, L) for _ in next, NOJIT do end
    local ready = true
    local function need(v) for _ in next, NOJIT do end if v == nil then ready = false end end
    for s = 0, 0x69 do for _ in next, NOJIT do end
        local p = slots[s]
        if A and A.managed[s] and p then
            local o = A.opts[p]
            if o and o.bundle then need(self:part(o.bundle)) end
        end
    end
    local B = self.body.body
    local O = B.options or {}
    local rim = O.rims and optionOf(O.rims.parts, L.slots[0x54])
    if rim and rim.own_lods == nil then need(sourceOf(self, "rims/" .. rim.part .. ".dat", "r" .. rim.part)) end
    if O.decals then
        for _, side in ipairs({ "front", "rear" }) do for _ in next, NOJIT do end
            local D = O.decals[side]
            if D and L.slots[D.tex_slot] ~= nil then need(sourceOf(self, "decals.dat", "decals")) end
        end
    end
    if (L.vinyl and #L.vinyl > 0) or self.vinylState then
        need(jsonOf(self, "vinyl/" .. self.car .. ".json"))
        need(sourceOf(self, "vinyl/lib.dat", "vlib"))
    end
    local gv = L.slots[0x5E]
    if gv ~= nil then
        local V = jsonOf(self, "vinyl/" .. self.car .. ".json")
        need(V)
        local g = V and optionOf(V.generic, gv)
        if g and g.texture then need(sourceOf(self, "generic/" .. g.texture .. ".dat", "g" .. g.texture)) end
    end
    return ready
end

-- the rim (index.html selectRim / rimMaterial / recomposite): table records, textures, materials, CRI +0x40C
local function applyRim(self, L, st) for _ in next, NOJIT do end
    local B = self.body.body
    local O = B.options or {}
    local RIM = O.rims
    if not RIM then return end
    local o = optionOf(RIM.parts, L.slots[0x54])
    if not o then o = optionOf(RIM.parts, RIM.current) end
    if not o then return end
    st.rim = o.tables or {}
    local src = o.own_lods == nil and sourceOf(self, "rims/" .. o.part .. ".dat", "r" .. o.part) or nil
    local allow = self.M and self.M.allow or false
    if src then
        self.body:addTextures(src)
        for k, m in pairs(src.head.materials or {}) do for _ in next, NOJIT do end B.materials[k] = m end
    end
    -- the composite into the car's DUMMY_WHEEL (0x7C3E20: the dest loaded, of the source's class and size)
    local dest
    for k, t in pairs(self.body.head.tex) do for _ in next, NOJIT do end
        if t.name == "DUMMY_WHEEL1" then dest = tostring(k); break end
    end
    if not dest and self.wheelDest then dest = self.wheelDest end
    if dest then
        self.wheelDest = dest
        local d = self.body.texOwn and self.body.texOwn[dest]
        if d == nil then d = U.key(self.body.head.tex, dest) end
        local w = src and src.head.wheel and U.key(src.head.tex, src.head.wheel)
        if w and d and d.format == "D3DFMT_21" and d.w == w.w and d.h == w.h then
            self.body:replaceTexture(dest, src, src.head.wheel)
        else
            self.body:replaceTexture(dest, nil)
        end
    end
    -- CRI +0x40C: STOCK_MATERIAL 0..2, or paint record 1 (record paint entry 1) with the rim's level > 0 or EC's
    -- AllowStockRimsPaint (nops the jle at 0x7E5FB2)
    -- (the page runs this rule once a rim other than the stock one was chosen or a rim paint arrived: until then the
    -- car keeps its exported +0x40C)
    local e = L.paint1
    local rec1 = e and e.swatch and e.swatch >= 0 and e.group and e.group >= 0
    if o.part ~= RIM.current or rec1 then self.rimTouched = true end
    if not self.rimTouched then return end
    local a = o.attrs or {}
    local lvl = bit.band(bit.rshift(a.PARTID_UPGRADE_GROUP or 0, 5), 7)
    local sm = a.STOCK_MATERIAL or 0
    B.cri_materials["40c"] = (sm >= 0 and sm <= 2) and RIM.stock_materials[sm + 1] or nil
    if rec1 and (lvl > 0 or allow) then
        local t3, t4 = f32(1.0 - f32(e.b4 * 0.0714285746216774)), f32(1.0 - f32(e.b5 * 0.1111111119389534))
        local r = CUST.paintRecord(B, e.group, e.swatch, t3, t4)
        if r then
            B.ride_paint1 = { constants = CUST.constants(r, B.lightmat_k) }
            B.cri_materials["40c"] = "ride+0x380"
        end
    end
end

-- window decals (records +0xC78 / +0xC84)
local function applyDecals(self, L, st) for _ in next, NOJIT do end
    local B = self.body.body
    local O = B.options or {}
    if not O.decals then return end
    local src = nil
    for _, side in ipairs({ "front", "rear" }) do for _ in next, NOJIT do end
        local D = O.decals[side]
        if D then
            local p = L.slots[D.tex_slot]
            local o = optionOf(D.parts, p)
            local tex = (o and D.filled) and o.texture or B.default_texture
            if o and D.filled then
                src = src or sourceOf(self, "decals.dat", "decals")
                if src then self.body:addTextures(src) end
            end
            st.decals[#st.decals + 1] = { D.table, tex }
        end
    end
end

-- the generic vinyl (slot 0x5E): its table records and texture
local function applyGeneric(self, L, st) for _ in next, NOJIT do end
    local gv = L.slots[0x5E]
    if gv == nil then return end
    local V = jsonOf(self, "vinyl/" .. self.car .. ".json")
    local g = V and optionOf(V.generic, gv)
    if not g then return end
    if g.texture then
        local src = sourceOf(self, "generic/" .. g.texture .. ".dat", "g" .. g.texture)
        if src then self.body:addTextures(src) end
    end
    st.generic = g.tables or {}
end

-- the layered vinyls (index.html vinylApply): a new layer list (or edited layer) starts a compositor job
local function layerKey(L) for _ in next, NOJIT do end
    local t = { tostring(L.edit or -1) }
    for _, Ly in ipairs(L.vinyl or {}) do for _ in next, NOJIT do end
        t[#t + 1] = table.concat({ tostring(Ly.part), Ly.x, Ly.y, Ly.a, Ly.b, Ly.sx, Ly.sy, Ly.mirror }, ":")
        for _, c in ipairs(Ly.colours) do for _ in next, NOJIT do end t[#t + 1] = tostring(c.part) .. "/" .. c.b1 .. "/" .. c.b2 end
    end
    return table.concat(t, ",")
end
local VPATCH_MAX = 24                                       -- patches on one picture before a whole one is made again
local VPATCH_MOST = 0.75                                    -- a step's boxes past this share of the canvas: a whole picture
local VIDLE = 1                                             -- s after the last patch: the whole picture is made (temp files go)
local VRELEASE = 10                                         -- s after the last vinyl work: the compositor's buffers are let go
local function startVinyl(self, L, force) for _ in next, NOJIT do end
    local has = L.vinyl and #L.vinyl > 0
    if not has and not self.vinylState and not self.vjob then return end   -- (the page: no context yet, no layers)
    local key = layerKey(L)
    if key == self.vinylKey and not force then self.vnext = nil; return end
    -- a running job finishes (a held key still shows steps); the newest look follows it
    if self.vjob then self.vnext = L; return end
    local meta = jsonOf(self, "vinyl/" .. self.car .. ".json")
    local libSrc = sourceOf(self, "vinyl/lib.dat", "vlib")
    if not meta or not libSrc then return end
    self.vinylKey = key
    if not meta.skin.dest or not meta.skin.texture then return end   -- no composite skin (ride +0x48 = 0, 0x7C2A10)
    if not self.vlib then self.vlib = VINYL.library(libSrc.dat) end
    if not self.comp then self.comp = VINYL.Compositor.new(self.vlib, meta) end
    local list, edit = L.vinyl or {}, L.edit
    self.vLastL = L
    self.vBufs = true
    local job
    job = coroutine.create(function() for _ in next, NOJIT do end
        local ride = VINYL.rideFromRecord(list, meta, edit, self.vlib.consts)
        local canvas, note = nil, nil
        local ser = VINYL.serial()
        if #ride.layers > 0 then canvas, note = self.comp:run(ride, SKIN, SKIN) end
        local out = canvas and self.comp.out
        local res = { co = job, ser = ser, on = #ride.layers > 0, note = note, dest = meta.skin.dest, list = meta.skin.tables_with_layers }
        -- the picture shown is this stream's (self.vSer: the last run applied): only the boxes changed since go up
        local since = self.vSer
        local boxes = out and since and (self.vPatches or 0) < VPATCH_MAX and self.vinylState and self.vinylState.on
            and self.vinylState.list == res.list and VINYL.changedBoxes(out, since, VPATCH_MOST)
        if boxes then
            res.patches = {}
            for i, b in ipairs(boxes) do for _ in next, NOJIT do end
                res.patches[i] = { png = PNG.encodeRect(canvas, SKIN, b.x, b.y, b.w, b.h), x = b.x, y = b.y, w = b.w, h = b.h }
            end
        else
            res.png = out and PNG.encode(canvas, SKIN, SKIN, out.png, out.rows) or nil
        end
        self.vjobResult = res
    end)
    self.vjob = job
end
function M:vinylStep(L) for _ in next, NOJIT do end startVinyl(self, L) end
-- the patched picture made whole again (VIDLE after the last patch): the canvas still holds the last run applied
-- (no run since), so only the PNG is made; else the look runs again
local function vinylWhole(self) for _ in next, NOJIT do end
    local L = self.vLastL
    if not L then return end
    if VINYL.lastSerial() ~= self.vSer or not self.comp or not self.comp.out then
        self.vSer = nil; startVinyl(self, L, true); return
    end
    local out, meta = self.comp.out, jsonOf(self, "vinyl/" .. self.car .. ".json")
    if not meta then return end
    local ser = self.vSer
    local job
    job = coroutine.create(function() for _ in next, NOJIT do end
        local png = PNG.encode(out.px, SKIN, SKIN, out.png, out.rows)
        self.vjobResult = { co = job, ser = ser, on = true, png = png, dest = meta.skin.dest, list = meta.skin.tables_with_layers }
    end)
    self.vjob = job
end
-- a slice of the compositor job (cl think, every frame while there is one): load = the chip's CPU share
local VJOB_SLICE = 0.004
local VJOB_DEBOUNCE = 0.15                                  -- one picture swap (a sheet upload) per this many seconds while keys are held
local function vinylApply(self, res) for _ in next, NOJIT do end
    if res.patches then
        -- the changed boxes painted over the picture shown (no new whole picture, no repaint of the rest)
        local ok = true
        for _, p in ipairs(res.patches) do for _ in next, NOJIT do end ok = ok and self.body:imagePatch(res.dest, p.png, p.x, p.y, p.w, p.h) end
        if ok then
            self.vSer, self.vApplied = res.ser, timer.systime()
            self.vPatches = (self.vPatches or 0) + #res.patches
            return
        end
        -- (the picture can't take patches: a whole one is made)
        self.vSer = nil
        if self.vLastL and not self.vjob then startVinyl(self, self.vLastL, true) else self.vForce = true end
        return
    end
    self.vSer = res.png and res.ser or nil
    self.vPatches = 0
    -- the composite in place: ride +0x48's texture and the tables with / without layers
    if res.png then self.body:imageTexture(res.dest, res.png, SKIN, SKIN) else self.body:imageTexture(res.dest, nil) end
    local prev = self.vinylState
    self.vinylState = { on = res.on, list = res.list }
    self.vApplied = timer.systime()
    -- layers still on, only the picture changed: the body's pieces take the new texture, no rebuild (and the tables are
    -- as they were: no look pass)
    if not (prev and prev.on and res.on and prev.list == res.list and self.body:recolour()) then
        self.vinylVer = (self.vinylVer or 0) + 1
        self.pending = true
    end
end
function M:tick(load) for _ in next, NOJIT do end
    local held = self.vHeld                                -- a finished result waiting out the debounce
    if held and timer.systime() - (self.vApplied or -1) >= VJOB_DEBOUNCE then self.vHeld = nil; vinylApply(self, held) end
    local co = self.vjob
    if not co and not self.vHeld then
        if self.vForce and self.vLastL then self.vForce = nil; self.vSer = nil; startVinyl(self, self.vLastL, true)
        elseif (self.vPatches or 0) > 0 and timer.systime() - (self.vApplied or 0) >= VIDLE then self.vPatches = 0; vinylWhole(self)
        elseif self.vBufs and (self.vPatches or 0) == 0 and (not self.menuOpen or timer.systime() - (self.vApplied or 0) >= VRELEASE) then
            -- (the canvas goes with them: the next step makes a whole picture)
            self.vBufs, self.vSer = nil, nil
            VINYL.release()
        end
        co = self.vjob
    end
    if not co then return end
    local slice = U.slice(VJOB_SLICE)
    if slice <= 0 or U.hot() then return end
    local from = timer.systime()
    VINYL.deadline(from + slice)
    PNG.deadline(from + slice)
    while timer.systime() - from < slice and not U.hot() do for _ in next, NOJIT do end
        coroutine.resume(co)                               -- (Starfall's resume is unprotected: an error goes up)
        if coroutine.status(co) == "dead" then
            self.vjob = nil
            local res = self.vjobResult
            if res and res.co == co then
                self.vjobResult = nil
                if timer.systime() - (self.vApplied or -1) >= VJOB_DEBOUNCE then self.vHeld = nil; vinylApply(self, res) else self.vHeld = res end
            end
            local nxt = self.vnext
            self.vnext = nil
            if nxt then startVinyl(self, nxt) end
            return
        end
    end
end

-- index.html applyTables: the stock tables, then the rim's records, the layers', the generic vinyl's, the window decals'
local function applyTables(self, st) for _ in next, NOJIT do end
    local B = self.body.body
    local T = U.deepCopy(self.baseTables)
    local function put(k, i, rec) for _ in next, NOJIT do end
        local kk = tableKey(T, k)
        if T[kk] then T[kk][i + 1] = { rec[1], rec[2] } end
    end
    for _, r in ipairs(st.rim or {}) do for _ in next, NOJIT do end put(r[1], r[2], r[3]) end
    local VS = self.vinylState
    if VS then for _, r in ipairs(VS.list or {}) do for _ in next, NOJIT do end put(r[1], r[2], VS.on and r[4] or r[3]) end end
    for _, r in ipairs(st.generic or {}) do for _ in next, NOJIT do end put(r[1], r[2], r[3]) end
    for _, d in ipairs(st.decals or {}) do for _ in next, NOJIT do end
        local kk = tableKey(T, d[1])
        if T[kk] and T[kk][1] then T[kk][1] = { T[kk][1][1], d[2] } end
    end
    B.tables = T
end

-- the morphed base solids into the model set: their draws read the offsets (Body addDraw d.morphD), their markers move
local function applyMorph(self, models) for _ in next, NOJIT do end
    local S = self.sculpt
    for h, s in pairs(S.solids) do for _ in next, NOJIT do end
        local md = models[h]
        if md and s.table then
            local G = S:geometry(s)
            local c = {}
            for k, v in pairs(md) do for _ in next, NOJIT do end c[k] = v end
            c.draws = {}
            for i, d in ipairs(md.draws) do for _ in next, NOJIT do end
                local dc = d
                if G and d.prov and d.group then
                    dc = {}
                    for k, v in pairs(d) do for _ in next, NOJIT do end dc[k] = v end
                    dc.morphD = G[d.group]
                end
                c.draws[i] = dc
            end
            local mk = {}
            for i, m in ipairs(s.markers) do for _ in next, NOJIT do end mk[i] = { hash = m.hash, matrix = { unpack(m.matrix) } } end
            c.markers = mk
            models[h] = c
        end
    end
end

-- ------------------------------------------------------------------ per frame
-- true when the body's parts / shapes changed (the caller makes a new draw info; the body rebuilds its sets)
function M:frame() for _ in next, NOJIT do end
    if not self.pending then return false end
    local A = self:meta()
    if A == nil then return false end
    -- no record yet: the car's stock slots (car.dat meta.record; options' current parts without one)
    local L = self.wanted
    if not L then
        L = { slots = {} }
        if A then for s, p in pairs(A.stock) do for _ in next, NOJIT do end L.slots[s] = p end end
    end
    local slots = {}
    if A then
        -- the record the rebuild reads: the car's stock slots, the FE lists' slots from the record (index.html sculptApi)
        local record = {}
        for s, p in pairs(A.stock) do for _ in next, NOJIT do end record[s] = p end
        for _, s in ipairs(A.slots) do for _ in next, NOJIT do end record[s] = L.slots[s] end
        slots = SC.rebuild(record, function(p) for _ in next, NOJIT do end return A.opts[p] end)
    end
    if not filesReady(self, A, slots, L) then
        return false
    end
    local key = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end if A and A.managed[s] and slots[s] then key[#key + 1] = s .. "=" .. slots[s] end end
    key = table.concat(key, ",")
    local B = self.body.body
    local changed = false
    if key ~= self.key then
        local models, parts = {}, {}
        for k, v in pairs(self.stockModels) do for _ in next, NOJIT do end models[k] = v end
        for _, e in ipairs(self.stockParts) do for _ in next, NOJIT do end
            if not (A and A.managed[e.slot]) then local c = {}; for k, v in pairs(e) do for _ in next, NOJIT do end c[k] = v end; parts[#parts + 1] = c end
        end
        local loaded = {}
        for s = 0, 0x69 do for _ in next, NOJIT do end
            local p = slots[s]
            if A and A.managed[s] and p then
                local o = A.opts[p]
                local src = o and o.bundle and self:part(o.bundle)
                if not src then
                    parts[#parts + 1] = { slot = s, part = p, managed = true, present = false, lods = {}, attrs = (o and o.attrs) or {} }
                else
                    loaded[p] = src
                    local h = src.head
                    for k, md in pairs(h.models) do for _ in next, NOJIT do end models[k] = md end
                    local model
                    for i = 1, 5 do for _ in next, NOJIT do end if h.lods[i] then model = h.lods[i]; break end end
                    -- 0x7D5500: the carbon hood's table, none for the window decal slots
                    local attrs = o.attrs or {}
                    local tb
                    if s == 0x4E and (attrs.CARBONFIBRE or 0) ~= 0 then tb = { "900", 0x4A }
                    elseif s ~= 0x58 and s ~= 0x59 then tb = { "588", 0x4A } end
                    parts[#parts + 1] = { slot = s, part = p, managed = true, present = h.lods[1] ~= nil, lods = h.lods, model = model,
                        attrs = attrs, table = tb }
                end
            end
        end
        self.models, self.parts = models, parts
        -- Autosculpt: the car build's solids, the record's values, the load pass
        if A then
            local S = self.sculpt
            S:load(slots, loaded)
            if L.sculpt then S:setRecord(L.sculpt) end
            S:recordToRide()
            S:loadPass()
        end
        self.key = key
        changed = true
    elseif A and L.sculpt then
        -- the same parts: the values only (the FE's 0x7C8E70 + the morph pass)
        local S = self.sculpt
        S:setRecord(L.sculpt)
        S:recordToRide()
        if S:morphPass(true) then changed = true end
    end
    -- the look's materials, textures and tables
    local st = { rim = {}, generic = {}, decals = {} }
    for k, v in pairs(self.baseMaterials) do for _ in next, NOJIT do end B.materials[k] = v end
    B.cri_materials["40c"] = self.baseCri40c
    B.ride_paint1 = nil
    applyRim(self, L, st)
    startVinyl(self, L)
    applyGeneric(self, L, st)
    applyDecals(self, L, st)
    applyTables(self, st)
    local e = L.paint1
    local lookKey = table.concat({ tostring(L.slots[0x54]), tostring(L.slots[0x5E]), tostring(L.slots[0x64]),
        tostring(L.slots[0x65]), tostring(L.slots[0x46]), tostring(L.slots[0x56]), e and (e.swatch .. ":" .. e.group .. ":" .. e.b4 .. ":" .. e.b5) or "-", tostring(self.vinylVer) }, ",")
    local lookChanged = lookKey ~= self.lookKey
    if lookChanged then self.lookKey = lookKey; self.body:invalidate() end
    if changed and self.models then
        local models = {}
        for k, v in pairs(self.models) do for _ in next, NOJIT do end models[k] = v end
        if A then applyMorph(self, models) end
        B.models, B.parts = models, self.parts
        self.body.geomVer = (self.body.geomVer or 0) + 1
    end
    -- ExtendedCustomization's texture records (the tyre and plate textures of the 588 table), last as index.html applyTables
    -- does: they read the parts just set
    local ec = DR.ecRender(B, self.body.head.ec)
    if ec then DR.ecTables(B, ec) end
    self.pending = false
    self.applied = L
    return changed or lookChanged
end

return M
