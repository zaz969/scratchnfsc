--@name NFSC car draw
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_draw.js: which models the game draws for a car, at which lod, with which matrix
-- and draw flags (SPEC.md 21 'Car draw 0x7DE460'). The JS is the reference (tools/parity.py --draw).
--  - CarDrawInfo.new(body, data, opts): the CarRenderInfo state the draw reads (RideInfo 0x7DA590, lod range CRI
--    ctor 0x7E5954, models per slot and lod 0x7D5500, bbox, tyre sizes and markers 0x7D9E20, per-wheel offset /
--    width / radius 0x7CB6F0, +0x14F8 / +0x325D / +0x3EC).
--  - draw(info, view, rend): 0x7DE460 for one view after CarRender:update (nfsc_render.lua) built the conn block.
--    Returns the draw list {slot, lod, model, matrix, flags, swaps, table, wheel, tip, dual} in the game's order
--    (1-based list; flags as unsigned 32-bit numbers), with list.shadows the shadow passes.
-- Game state [0xA99BBC] (GameFlow): 3 = in front end (0x699FA0), 6 = racing (0x6B6A21); opts.game picks one.
-- Frames: W (x forward, y left, z up), D3D row-vector 16-arrays, 1-based (translation [13..15]), as nfsc_render.lua.
-- Slot, lod, zone and wheel numbers are the game's (0-based) and so are the keys of info.model / info.parts /
-- info.zone / info.X / info.W / info.Z.

local U = require("nfsc_util.lua")
local R_ = require("nfsc_render.lua")
local f32, trunc = U.f32, U.trunc
local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max
local band, bor, bxor, lshift, rshift, arshift, tobit = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift, bit.arshift, bit.tobit
local mmul = R_.mmul                                       -- 0x70E040 = D3DXMatrixMultiply(out, a, b) = a*b
local ident = R_.ident
local function copy16(m) for _ in next, NOJIT do end local o = {}; for i = 1, 16 do for _ in next, NOJIT do end o[i] = m[i] end; return o end
local function set(list) for _ in next, NOJIT do end local s = {}; for _, v in ipairs(list) do for _ in next, NOJIT do end s[v] = true end; return s end

-- 0x7B0480(slot, &lo, &hi, game == 3): model lod range per slot; nil = unchanged (jump table 0x7B05AC)
local function lodClamp(slot, ride, D, GAME) for _ in next, NOJIT do end
    if slot == 0x2D then
        if D.OPT_13D3 == 0 then                            -- 0x712CA0 == 0
            if ride.b47C == 2 then return 0, 0 end
            if ride.b47C == 1 then return 0, 2 end         -- hi = (slot != 0x2D)*2 + 2
            return (GAME == 3 and 0 or 1) + 1, 2
        end
        if ride.lod8 == 0 then return 0, 0 end
        return 2, 2
    end
    if slot >= 0x32 and slot <= 0x37 then return 1, 1 end
    if slot == 0x58 or slot == 0x59 then return 0, 0 end
    return nil
end

-- 0x7DA590(cartype, kind, 0, 0, lodflag): the RideInfo fields the draw reads (slotByte 0-based keys)
local function rideInit(kind, lodflag, D) for _ in next, NOJIT do end
    local o = D.OPT_13D3_MAX - D.OPT_13D3                  -- [0xA653E0] - [0xA65378]
    local r = { kind = kind, lod8 = o, lodC = 4, lod10 = 0, lod14 = 4, cap18 = 3, cap28 = 1, cap2C = 3, cap30 = 1, cap34 = 4,
        cap38 = 4, b47C = 0, ride480 = 0, slotByte = {} }
    for s = 0, 0x69 do for _ in next, NOJIT do end r.slotByte[s] = 1 end               -- bytes +0x1FC.. = 1 (0x7CE290 too)
    if lodflag ~= 0 then r.lod8 = o; r.lodC = 4; r.lod10 = o; r.lod14 = 4 end
    if kind == 3 then r.lodC = 3; r.lod14 = 3
    elseif kind == 6 then r.lod8 = 0; r.lodC = 0; r.cap2C = 0; r.b47C = 2 end
    return r
end

-- bRandom 0x46DB30 (own seed for the draw: the game's shared seed [0xA4D3D0] and its earlier calls are not reproduced)
local rseed = 0x12345678
local function bRandom(n) for _ in next, NOJIT do end
    if n == 0 then return 0 end
    local r = U.u32(rseed) % n
    local a = U.u32(bxor(rseed, 0x1D872B41))
    local b = U.u32(bxor(rshift(a, 5), a))
    rseed = U.u32(bxor(bxor(lshift(b, 0x1B), b), a))
    return r
end
local ecPulse = { f = 0, d = 0 }                          -- [0x1004FFD8] / [0x1004FFD4]

local function findMarker(markers, key) for _ in next, NOJIT do end
    for _, x in ipairs(markers) do for _ in next, NOJIT do end if x.hash == key then return x end end
    return nil
end

local CarDrawInfo = {}
CarDrawInfo.__index = CarDrawInfo
-- body: <car>.body.json (export_body.py); data: <car>.json (export_car.py)
function CarDrawInfo.new(body, data, opts) for _ in next, NOJIT do end
    opts = opts or {}
    local self = setmetatable({}, CarDrawInfo)
    local D = data.render.draw
    self.D = D
    local GAME = opts.game == nil and 6 or opts.game
    self.game = GAME
    self.allZones = opts.allZones and true or false
    self.fixedLod = opts.fixedLod and true or false
    self.body = body
    local parts = {}
    for _, p in ipairs(body.parts) do for _ in next, NOJIT do end parts[p.slot] = p end
    self.parts = parts
    -- DrawRaceCar factory 0x70AAF0: kind 0 for driver class 0 (AIVehicleHuman); lodflag = PVehicle +0x1AC bit 3
    self.ride = rideInit(opts.kind or 0, opts.lodflag or 0, D)
    local ride = self.ride
    -- ExtendedCustomization render patches (SPEC 25.28): opts.ec = {camber, track, tireWidth, attr(slot, name), ...};
    -- 0x1001BB10 reads an attribute with 0 for absent and sets ride +0x478 (the kind) to 0
    local ec = opts.ec
    self.ec = ec
    self.ecF = function(slot, name) for _ in next, NOJIT do end ride.kind = 0; local v = ec.attr(slot, name); if v == nil then return 0 end return f32(v) end
    -- CRI +0x3F8, the shadow texture (ctor 0x7E5A6A); EC's Neon hook 0x7E5A6A -> 0x1001AA70 (the JS's notes)
    self.shadowTex = "CARSHADOW"
    if ec and ec.neon then
        local np = ec.part(0x47)
        self.shadowTex = (np ~= nil and not ec.stock(np)) and "CARSHADOW_NEON_CUT" or "CARSHADOW"
        if GAME == 3 and ecPulse.f ~= 0 then self.pulse = { f = ecPulse.f, d = ecPulse.d }
        else self.pulse = { f = f32(((bRandom(0x65) % 0x64) + 0x1E) / 100.0), d = 1.0 } end
    end
    -- a ride built from an FE record (0x4AE930): +0x480 = record +0x468 (0x4AEDC3), the ride height drop
    if body.ride480 ~= nil then ride.ride480 = f32(body.ride480) end
    self.ct94 = body.cartype_0x94                          -- car-type record +0x94 (CRI +0x3F4)
    self.cartype = body.cartype
    -- CRI +0x44C (car types 0x54, 0x57..0x5E): 23 per-slot damage records, states 0 without collisions
    self.damageObj = self.cartype == 0x54 or (self.cartype >= 0x57 and self.cartype <= 0x5E)
    -- CRI ctor 0x7E5954: lods from ride +0x10/+0x14 in the front end (state 3), +8/+0xC otherwise
    self.lodMin = GAME == 3 and ride.lod10 or ride.lod8
    self.lodMax = GAME == 3 and ride.lod14 or ride.lodC
    -- 0x7D5500: models per slot 0..0x59 and lod; model[s][L] = {hash, hidden} or nil
    self.model = {}
    for s = 0, 0x59 do for _ in next, NOJIT do end
        local row = {}
        local p = parts[s]
        if p then
            for L = self.lodMin, self.lodMax do for _ in next, NOJIT do end
                local l = L
                local c0, c1 = lodClamp(s, ride, D, GAME)
                if c0 then if L <= c0 then l = c0 end; if c1 < l then l = c1 end end
                -- ExtendedCustomization ForceLodA (call hook 0x7CDC85): the name-path model with the lod character 'A'
                local h
                if ec and ec.forceLodA and p.lods_a then h = p.lods_a[l + 1] else h = p.lods[l + 1] end
                if h then row[L] = { hash = h, hidden = 0 } end   -- dropped when the solid is missing
            end
        end
        self.model[s] = row
    end
    for L = self.lodMin, self.lodMax do for _ in next, NOJIT do end                    -- fallbacks after the slot loop
        if self.model[0x54][L] and not self.model[0x55][L] then self.model[0x55][L] = { hash = self.model[0x54][L].hash, hidden = 0 } end
        if self.model[0x18][L] and not self.model[0x23][L] then self.model[0x23][L] = { hash = self.model[0x18][L].hash, hidden = 0 } end
    end
    local function Mo(s, L) for _ in next, NOJIT do end return self.model[s][L == nil and self.lodMin or L] end
    local function solid(h) for _ in next, NOJIT do end return body.models[h] end
    -- bbox +0x370/+0x380 (0x46FE40 init, 0x470000 union of the listed slots' lod-min models)
    self.bbMin = { 3.4028234663852886e38, 3.4028234663852886e38, 3.4028234663852886e38 }
    self.bbMax = { -3.4028234663852886e38, -3.4028234663852886e38, -3.4028234663852886e38 }
    for _, s in ipairs({ 0, 2, 3, 0xA, 0xB, 0xC, 0xF, 0x10, 0x17, 0x22, 0x2C, 0x30, 0x4C, 0x4D, 0x4E }) do for _ in next, NOJIT do end
        if parts[s] and Mo(s) then
            local b = solid(Mo(s).hash).bbox
            for k = 1, 3 do for _ in next, NOJIT do end
                if b[k] < self.bbMin[k] then self.bbMin[k] = b[k] end
                if self.bbMax[k] < b[4 + k] then self.bbMax[k] = b[4 + k] end
            end
        end
    end
    -- 0x7D9E20: tyre sizes from the lod-min tyre bboxes; defaults [0xA73000]/[0xA73004] (ctor 0x7E58CE)
    self.tyreW = { [0] = f32(D.TYRE_W0), f32(D.TYRE_W0) }  -- +0x470 front / +0x474 rear: |dy|
    self.tyreR = { [0] = f32(D.TYRE_R0), f32(D.TYRE_R0) }  -- +0x478 / +0x47C: 0.5|dx|
    for k, s in ipairs({ 0x54, 0x55 }) do for _ in next, NOJIT do end
        local m = Mo(s)
        if m then
            local b = solid(m.hash).bbox
            self.tyreW[k - 1] = f32(abs(b[6] - b[2]))
            self.tyreR[k - 1] = f32(abs(b[5] - b[1]) * D.HALF)
        end
    end
    -- markers (0x7D9E20): 0x558D90 on the part's lod-min model 0x7CDA40(part, 0, +0x30C8, 0)
    local function marker(slot, key) for _ in next, NOJIT do end
        local p = parts[slot]
        if not p then return nil end
        local h = p.lods[self.lodMin + 1]
        if not h then return nil end
        local r = findMarker(solid(h).markers, key)
        return r and r.matrix or nil
    end
    local function attr(slot, k, d) for _ in next, NOJIT do end
        local p = parts[slot]
        if p and p.attrs and p.attrs[k] ~= nil then return p.attrs[k] end
        return d or 0
    end
    self.K = attr(0x17, "KIT_796C0CB0")                    -- CRI +0x14F8 (ctor 0x7E5A53)
    local tipSlot = (ec and not parts[0x4A]) and 0x17 or 0x4A
    local plateR
    if self.K ~= 0 and parts[0x17] then plateR = marker(0x17, "c805f7e0") elseif parts[0x4A] then plateR = marker(0x4A, "c805f7e0") end
    self.mk = {
        plateF = marker(0x48, "aa35c17f"),                 -- +0x440
        roof = marker(0x4C, "90c81258"), driver = marker(0x4C, "357e917f"), roof2 = marker(0x4C, "d1409dee"),
        plateR = plateR,
        -- +0x434..+0x43C from the rear bumper; EC's hook 0x7DA131 -> 0x10015C50 takes the body (slot 0x17) when there is
        -- no rear bumper. tips[0..2] (0-based keys: a missing marker leaves a hole)
        tips = { [0] = marker(tipSlot, "94cec8a1"), [1] = marker(tipSlot, "bd7cf15e"), [2] = marker(tipSlot, "bcf8a18b") },
        spoiler = marker(0, "c93b73fd"), spoiler2 = marker(0, "f0a9f3cf"),   -- +0x420 / +0x424
    }
    -- slot 0x31 hidden unless the spoiler part's upgrade level != 0 (0x7D9E20)
    local function lvl(slot) for _ in next, NOJIT do end return band(arshift(attr(slot, "PARTID_UPGRADE_GROUP"), 5), 7) end   -- 0x7C28C0
    self.lvl = lvl
    -- the exhaust-tip test (0x7DEFC8 / 0x7DF2EE): 0x7C28C0(part) > 0; with EC: 1 for a non-stock part, else
    -- EXHAUST_MARKER != 0. The caller has checked the part exists.
    if ec then
        self.tipOn = function() for _ in next, NOJIT do end
            local id = ec.part(0x2F)
            if id == nil then return 0 end
            if not ec.stock(id) then return 1 end
            return ec.int(id, "EXHAUST_MARKER") ~= 0 and 1 or 0
        end
    else
        self.tipOn = function() for _ in next, NOJIT do end return lvl(0x2F) > 0 and 1 or 0 end
    end
    -- emission points (SPEC 29.5): 0x7CC670 list 10 = every EXHAUST_FX (0x66A4A9DE) marker of the slot models at lod
    -- +0x30C8, slots in order; skipped for a non-STOCK rear bumper unless EC's ExhaustFX; EC's hook 0x7BEBFB adds no
    -- point when any tip marker is set (the JS's notes)
    self.fx = {}
    do for _ in next, NOJIT do end
        local rb = (parts[0x4A] and ec) and ec.part(0x4A) or nil
        local skip = parts[0x4A] and not (ec and ec.exhaustFX) and (ec and not ec.stock(rb) or false)
        local anyTip = self.mk.tips[0] ~= nil or self.mk.tips[1] ~= nil or self.mk.tips[2] ~= nil
        if not skip then
            for s = 0, 0x59 do for _ in next, NOJIT do end
                local m = self.model[s] and self.model[s][self.lodMin]
                if m then
                    for _, r in ipairs(solid(m.hash).markers) do for _ in next, NOJIT do end
                        if r.hash == "66a4a9de" and not (ec and ec.exhaustFX and anyTip) then
                            self.fx[#self.fx + 1] = { slot = s, model = m.hash, matrix = copy16(r.matrix) }
                        end
                    end
                end
            end
        end
    end
    if lvl(0x30) == 0 then for L = 0, 4 do for _ in next, NOJIT do end local m = self.model[0x31][L]; if m then m.hidden = 1 end end end
    -- 0x7ADA60(0, 0x32, 0x37) at the end of 0x7D9E20: every model of the damage slots hidden (no collisions)
    for s = 0x32, 0x37 do for _ in next, NOJIT do end for L = self.lodMin, self.lodMax do for _ in next, NOJIT do end if self.model[s][L] then self.model[s][L].hidden = 1 end end end
    self.useMarker2 = attr(0x30, "USEMARKER2")
    self.carbonHood = (attr(0x4E, "CARBONFIBRE") ~= 0 and parts[0x4E]) and 1 or 0   -- CRI +0x3EC (0x7D572A)
    -- 0x7CB6F0: +0x460 X, +0x480 W, +0x490 Z per wheel (CRI +0x3F4 is the car-type record, never 0)
    local lay = U.hexBytes(data.ecar.layout_hex)
    local function F(o) for _ in next, NOJIT do end return U.rf32(lay, o) end
    local function U8(o) for _ in next, NOJIT do end return U.u8(lay, o) end
    local function I8(o) for _ in next, NOJIT do end local v = U.u8(lay, o); if v >= 128 then return v - 256 end return v end
    local function cnt(o) for _ in next, NOJIT do end return U.u16(lay, o + 2) end     -- 0x461B40: header +2
    self.E = { F = F, U8 = U8 }
    self.X, self.W, self.Z = {}, {}, {}
    local K = self.K
    for j = 0, 3 do for _ in next, NOJIT do end
        local rear = j >= 2 and 1 or 0
        local X = f32(-(j < cnt(0) and F(0x10 + 16 * j + 4) or 0))
        local n
        if rear == 0 then n = D.B74C44 ~= 0 and D.B74C44 or (K < cnt(0x12E) and U8(0x136 + K) or 0)
        else n = D.B74C48 ~= 0 and D.B74C48 or (K < cnt(0x120) and U8(0x128 + K) or 0) end
        local off = n * D.TRACK_K
        if ec and ec.track then
            -- TrackWidth hook 0x7CB85F -> 0x1001BCE0 / 0x1001BBC0(ride, rear, n) (the JS's notes; SSE, binary32 per op)
            local v = f32(n * 0.0010000000474974513)
            local a = ec.attr(0x17, rear == 1 and "REAR_TIRE_OFFSET" or "FRONT_TIRE_OFFSET")
            if a ~= nil then v = f32(a) end
            v = f32(self.ecF(rear == 1 and 0x4B or 0x49, "TIRE_OFFSET") + v)
            v = f32(self.ecF(0x45, "TIRE_OFFSET") + v)
            v = f32(f32(self.ecF(0x44, "ANGLE") / 30.0) + v)
            off = v
        end
        if not (D.ZERO < X) then off = -off end            -- fcomp X, 0; je skips fchs when X > 0
        X = f32(off + X)
        local ws, rs = self.tyreW[rear], self.tyreR[rear]
        local pw = j < cnt(0xE4) and F(0xEC + 4 * j) or 0
        if ec and ec.tireWidth then
            -- TireWidth hook 0x7CB8C8 -> 0x1001BD70 / 0x1001BD00(ride, w, j): w x the tyres' (slot 0x46) width factor
            local fct = self.ecF(0x46, j < 2 and "FRONT_TIRE_WIDTH" or "REAR_TIRE_WIDTH")
            if fct == 0 then fct = 1.0 end
            pw = f32(pw * fct)
        end
        local p8 = K < cnt(0x60) and F(0x68 + 8 * K + 4 * rear) or 0
        local prod = f32(p8 * pw)
        local W = (D.ZERO < ws and D.ZERO < prod) and f32(prod / ws) or 1
        local wr = F(0x10 + 16 * j + 12)
        local Z = (D.ZERO < rs and D.ZERO < wr) and f32(wr / rs) or 1
        self.X[j] = X; self.W[j] = W; self.Z[j] = Z
    end
    -- CRI +0x325D (ctor 0x7E5867); ExtendedCustomization FixWheelMirror writes "mov al,0; nop" over the setl at 0x7E585D
    self.mirrorLeft = (ec and ec.fixWheelMirror) and 0 or (I8(0x13C) < 0 and 1 or 0)
    self.r = data.render.bound and data.render.bound.radius or nil   -- CRI +0x30D8
    if self.r == nil then error("no collision bound: CRI +0x30D8 not exported for this car") end
    local dr = U.key(data.ecar.table, "b1304fde")
    self.dualRear = dr ~= nil and dr or 0                  -- 0x463A80
    self.camberF = f32(F(0x10C)); self.camberR = f32(F(0x114))
    -- zone origins CRI +0x30E0 + 0x20r (ctor 0x7E5B26.. -> 0x7ACBB0): zones 0..3 and 4..7 = ecar wheels 0..3, 8 =
    -- wheel 0, 9 = wheel 2, 10 = ((w1+w2)/2 + (w0+w3)/2)/2
    local w = {}
    for j = 0, 3 do for _ in next, NOJIT do end w[j] = { F(0x10 + 16 * j), F(0x10 + 16 * j + 4), F(0x10 + 16 * j + 8) } end
    local function mid(a, b) for _ in next, NOJIT do end return { f32((a[1] + b[1]) * D.HALF), f32((a[2] + b[2]) * D.HALF), f32((a[3] + b[3]) * D.HALF) } end
    local m12, m03 = mid(w[1], w[2]), mid(w[0], w[3])
    self.zoneOrigin = { [0] = w[0], w[1], w[2], w[3], w[0], w[1], w[2], w[3], w[0], w[2], mid(m12, m03) }
    self.zone = {}
    for r = 0, 10 do for _ in next, NOJIT do end self.zone[r] = 1 end                  -- byte +0x18 of each record
    self.spoilerMarker = self.mk.spoiler                   -- CRI +0x420 (may be replaced by +0x424)
    -- car type 0x56 (CRI ctor 0x7E60AC): door poses from the body model's marker pairs (the JS's notes); the weights
    -- stay 0, so 0x7DF04D picks 0xB74F00 + 64i
    if self.cartype == 0x56 then
        local A1 = { "f91bca96", "8de14c29", "60989eca", "d0f2cd17" }
        local A2 = { "58a2a425", "8fe91dd8", "05c907d9", "7b3cd206" }
        self.doorPose = { [0] = ident(), ident(), ident(), ident() }
        local bm = self.model[0x17][self.lodMin]
        if bm then
            local mk = body.models[bm.hash].markers
            for i = 0, 3 do for _ in next, NOJIT do end
                local a, b = findMarker(mk, A1[i + 1]), findMarker(mk, A2[i + 1])
                if a and b then self.doorPose[i] = copy16(b.matrix) end
            end
        end
    end
    return self
end

-- 0x559C60(&pos, r) with ECX = view
local function lodMetric(view, pos, r) for _ in next, NOJIT do end
    local d = { pos[1] - view.camPos[1], pos[2] - view.camPos[2], pos[3] - view.camPos[3] }
    local dt = d[3] * view.camFwd[3] + d[2] * view.camFwd[2] + d[1] * view.camFwd[1]
    if not (-r <= dt) then return 0 end                    -- fcompp: -r vs dot, ah & 0x41
    local Dd = sqrt(d[3] * d[3] + d[2] * d[2] + d[1] * d[1]) - r
    if not (r * 0.5 < Dd) then return trunc(view.F + view.F) end   -- D <= 0.5r: _ftol(2F)
    return trunc(view.F / Dd * r)                          -- fdivr [ecx+0x10], fmul r
end

-- eView +0x10 = 0x70F2A0(camera +0xE4): (screen width >> 1) / tan(fov16 >> 1), 10.0 when the tangent is 0
local function viewScale(fov16, screenW) for _ in next, NOJIT do end
    local h = rshift(band(fov16, 0xffff), 1)
    local t = R_.sin16(h) / R_.cos16(h)
    if t ~= 0 then return arshift(screenW, 1) / t end
    return 10.0
end

-- 0x71B780: six frustum planes from VP's columns (D3D row vectors), each scaled by 1/|xyz| (the JS's notes).
-- 0x70F2F0(P, xs, ys, n, f): P = [xs,0,0,0; 0,-ys,0,0; 0,0,f/(f-n),1; 0,0,-n*f/(f-n),0].
local function frustumPlanes(V, xs, ys, near, far) for _ in next, NOJIT do end
    local P = ident()
    P[1] = f32(xs); P[6] = f32(-ys)
    local q = f32(far / (far - near))
    P[11] = q; P[12] = 1; P[15] = f32(-(q * near)); P[16] = 0
    local M = mmul(V, P)
    local function col(c) for _ in next, NOJIT do end return { M[c], M[4 + c], M[8 + c], M[12 + c] } end
    local c0, c1, c2, c3 = col(1), col(2), col(3), col(4)
    local function addk(a, b, k) for _ in next, NOJIT do end return { f32(a[1] + k * b[1]), f32(a[2] + k * b[2]), f32(a[3] + k * b[3]), f32(a[4] + k * b[4]) } end
    local pl = { addk(c3, c0, 1), addk(c3, c0, -1), addk(c3, c1, 1), addk(c3, c1, -1), { c2[1], c2[2], c2[3], c2[4] }, addk(c3, c2, -1) }
    for i, p in ipairs(pl) do for _ in next, NOJIT do end
        local k = f32(1 / sqrt(p[2] * p[2] + p[1] * p[1] + p[3] * p[3]))
        pl[i] = { f32(k * p[1]), f32(k * p[2]), f32(k * p[3]), f32(k * p[4]) }
    end
    return pl
end
-- 0x70F0B0(M, &min, &max) then 0x71B630: 0 outside, 2 when no plane cuts it, else 1
local function frustumTest(planes, bmin, bmax, M) for _ in next, NOJIT do end
    local lo, hi = { M[13], M[14], M[15] }, { M[13], M[14], M[15] }
    for i = 0, 2 do for _ in next, NOJIT do end
        for k = 1, 3 do for _ in next, NOJIT do end
            local a, b = bmin[i + 1] * M[4 * i + k], bmax[i + 1] * M[4 * i + k]
            lo[k] = f32(lo[k] + min(a, b)); hi[k] = f32(hi[k] + max(a, b))
        end
    end
    local c = { f32((hi[1] + lo[1]) * 0.5), f32((hi[2] + lo[2]) * 0.5), f32((hi[3] + lo[3]) * 0.5) }
    local cut = false
    for _, p in ipairs(planes) do for _ in next, NOJIT do end
        local r = abs(p[1]) * (hi[1] - c[1]) + abs(p[3]) * (hi[3] - c[3]) + abs(p[2]) * (hi[2] - c[2])
        local d = c[1] * p[1] + c[3] * p[3] + c[2] * p[2] + p[4]
        if d + r < 0 then return 0 end
        if d - r < 0 then cut = true end
    end
    return cut and 1 or 2
end

-- 0x7BDB60: per record r (static table 0xA7A228) visible = 1 when game == 3 or the flag; else the camera point p
-- against the record's planes (the JS's notes)
local function zoneTest(info, D, p, rend, flag, GAME) for _ in next, NOJIT do end
    -- opts.allZones (chip, PORT_EXCEPTIONS 26: the user asked for all four wheels always drawn): every zone visible
    if info.allZones then for r = 0, 10 do for _ in next, NOJIT do end info.zone[r] = 1 end; return end
    local A16 = rend:constsANG16()                         -- 10430.378 ([0x9C5838])
    local function u16(x) for _ in next, NOJIT do end return band(trunc(x * A16), 0xffff) end
    local aL, aR = u16(rend.steerVis[1]), u16(rend.steerVis[2])
    local function mag(x) for _ in next, NOJIT do end if x > 0x8000 then return band(0x10000 - x, 0xffff) end return x end
    local a = mag(aL) > mag(aR) and aL or aR
    local R = R_.rotZ(band(-a, 0xffff))
    local rot = { f32(p[1] * R[1] + p[2] * R[5] + p[3] * R[9]), f32(p[1] * R[2] + p[2] * R[6] + p[3] * R[10]),
                  f32(p[1] * R[3] + p[2] * R[7] + p[3] * R[11]) }
    for r = 0, 10 do for _ in next, NOJIT do end
        local vis = 1
        if GAME ~= 3 and not flag then
            local z = D.ZONES[r + 1]
            local q = (r == 4 or r == 5) and rot or p
            local o = info.zoneOrigin[r]
            local thr = {}
            for k, v in ipairs(z.thr) do for _ in next, NOJIT do end thr[k] = v end
            if r == 0 then thr[1] = f32(mag(a) / D.ZONE_STEER_K + thr[1]) end
            local dx, dy, dz = q[1] - o[1], q[2] - o[2], q[3] - o[3]
            local n = #z.planes
            if n > 0 then
                if z.mode == 0 then
                    local k = 1
                    while k <= n do for _ in next, NOJIT do end
                        local pl = z.planes[k]
                        if (dx * pl[1] + pl[2] * dy + pl[3] * dz) - thr[k] < 0 then break end
                        k = k + 1
                    end
                    if k == n + 1 then vis = 0 end
                elseif z.mode == 1 then
                    for k = 1, n do for _ in next, NOJIT do end
                        local pl = z.planes[k]
                        if 0 <= (pl[1] * dx + pl[2] * dy + pl[3] * dz) - thr[k] then vis = 0; break end
                    end
                end
            end
        end
        info.zone[r] = vis
    end
end

-- 0x55C910(M, k) with ECX = view: scale about the camera
local function pullToCamera(M, cam, k) for _ in next, NOJIT do end
    local S = ident()
    S[1] = k; S[6] = k; S[11] = k
    S[13] = (M[13] - cam[1]) * k + cam[1]; S[14] = (M[14] - cam[2]) * k + cam[2]; S[15] = (M[15] - cam[3]) * k + cam[3]
    local N = copy16(M)
    N[13] = 0; N[14] = 0; N[15] = 0; N[16] = 1
    return mmul(N, S)
end

local function rotKeepT(Q, a) for _ in next, NOJIT do end                              -- copy, t := 0, * Rx(a) (0x70E2F0), restore t
    if band(a, 0xffff) == 0 then return Q end
    local N = copy16(Q)
    local t1, t2, t3 = N[13], N[14], N[15]
    N[13] = 0; N[14] = 0; N[15] = 0; N[16] = 1
    local O = mmul(N, R_.rotX(a))
    O[13] = t1; O[14] = t2; O[15] = t3
    return O
end

local function bhs(str) for _ in next, NOJIT do end                                    -- 0x471050 bStringHash
    local h = 0xFFFFFFFF
    for i = 1, #str do for _ in next, NOJIT do end h = U.u32(U.imul(h, 33) + string.byte(str, i)) end
    return h
end

-- 0x7BE4C0: the car shadow grid (the JS's notes). Returns a20, pass (nil when nothing is drawn).
local function shadowGrid(info, D, pos, M, GAME, k, tex, colour) for _ in next, NOJIT do end
    local S = D.SHADOW
    local ground = GAME == 3 and pos[3] or 0               -- CRI +0x13D4
    local h = f32(pos[3] - ground)
    local a20 = 0
    if h > S.ZERO then if h < k.hMax then a20 = f32(h * k.hK) elseif h > k.hMax then a20 = S.ONE end end
    local sc = info.cartype == 0x55 and S.SCALE55 or S.ONE
    local minx, miny = f32(f32(info.bbMin[1] * sc) * k.minx), f32(f32(info.bbMin[2] * sc) * k.y)
    local maxx, maxy = f32(f32(info.bbMax[1] * sc) * k.maxx), f32(f32(info.bbMax[2] * sc) * k.y)
    local stepY, stepX = f32(f32(maxy - miny) * S.THIRD), f32(f32(maxx - minx) * S.THIRD)
    local verts, uvs, lost = {}, {}, { 0, 0, 0, 0 }
    local y, v = miny, 0
    for _ = 0, 3 do for _ in next, NOJIT do end
        local x, u = minx, 0
        for _ = 0, 3 do for _ in next, NOJIT do end
            verts[#verts + 1] = { f32(x * M[1] + y * M[5] + M[13]), f32(x * M[2] + y * M[6] + M[14]), f32(x * M[3] + y * M[7] + M[15]) }
            uvs[#uvs + 1] = { u, v }
            x = f32(x + stepX); u = f32(u + S.THIRD)
        end
        y = f32(y + stepY); v = f32(v + S.THIRD)
    end
    if GAME == 3 then
        -- page stand-in: the -0.25 relative to the car's position (as the FE camera's car-centred view, TECH_DEBT 50)
        for _, p in ipairs(verts) do for _ in next, NOJIT do end p[3] = f32(pos[3] + S.FE_Z) end
    else
        for n = 0, 15 do for _ in next, NOJIT do end
            local z = f32(0 + S.LIFT)
            if abs(f32(z - pos[3])) < S.DIST_MAX then verts[n + 1][3] = z
            elseif info.cartype == 0x55 then verts[n + 1][3] = S.LOST_Z; local r = arshift(n, 2) + 1; lost[r] = lost[r] + 1
            else verts[n + 1][3] = ground end
        end
    end
    local a = trunc(f32(f32(f32(f32(abs(M[11]) * f32(S.ONE - a20)) * k.aK) + k.aAdd) * 2))
    if a > 0 then if a > 0xFE then a = 0xFE end else a = 0 end
    if not tex or a <= 0 then return a20, nil end
    local strips = {}
    for r = 0, 2 do for _ in next, NOJIT do end if lost[r + 1] + lost[r + 2] < 4 then strips[#strips + 1] = r end end
    return a20, { tex = tex, colour = U.u32(colour(a * 16777216)), verts = verts, uvs = uvs, strips = strips }
end
-- the draw's call 0x7DECCD: the stock shadow, or ExtendedCustomization's Neon 0x1001A970 (the JS's notes)
local function shadowCall(info, D, pos, M, GAME, dt) for _ in next, NOJIT do end
    local S = D.SHADOW
    local ec = (info.ec and info.ec.neon) and info.ec or nil
    if not ec then
        local k = { hMax = S.H_MAX, hK = S.H_K, minx = S.EXT, maxx = S.EXT, y = S.EXT, aK = S.ALPHA_K, aAdd = S.ALPHA_ADD }
        local _, pass = shadowGrid(info, D, pos, M, GAME, k, bhs(info.shadowTex), function(c) for _ in next, NOJIT do end return bor(c, 0x808080) end)
        return pass and { pass } or {}
    end
    local k = { hMax = 2.0, hK = 0.5, minx = f32(1.2), maxx = f32(1.2), y = f32(1.05), aK = 70.0, aAdd = 0 }
    local np = ec.part(0x47)
    local ntex = np ~= nil and U.u32(ec.int(np, "TEXTURE_NAME")) or 0   -- 0x1001A650
    local function neonColour(c) for _ in next, NOJIT do end
        local R, G, B, f = 0, 0, 0, 1.0
        if np ~= nil and not ec.stock(np) then
            R = ec.int(np, "RED"); G = ec.int(np, "GREEN"); B = ec.int(np, "BLUE")
            if ec.int(np, "PULSE") ~= 0 then
                local P = info.pulse
                P.f = f32(f32(f32(P.d * f32(1.7)) * f32(dt)) + P.f)
                if P.f > 1.0 then P.f = 1.0; P.d = -1.0 end
                if f32(0.3) > P.f then P.f = f32(0.3); P.d = 1.0 end
                ecPulse.f = P.f; ecPulse.d = P.d
                f = P.f
            end
        end
        return bor(tobit(trunc(f32(R * f)) + lshift(trunc(f32(G * f)), 8) + lshift(trunc(f32(B * f)), 16)), c)
    end
    local out = {}
    local _, p1 = shadowGrid(info, D, pos, M, GAME, k, bhs(info.shadowTex), function(c) for _ in next, NOJIT do end return c end)   -- alpha only
    if p1 then out[#out + 1] = p1 end
    if ntex ~= 0 then
        local k2 = {}
        for kk, vv in pairs(k) do for _ in next, NOJIT do end k2[kk] = vv end
        k2.y = f32(1.2)
        local _, p2 = shadowGrid(info, D, pos, M, GAME, k2, ntex, neonColour)
        if p2 then out[#out + 1] = p2 end
    end
    return out
end

local SKIP_SLOTS = set({ 0x18, 0x19, 0x23, 0x24, 0x30, 0x4D, 0x54, 0x55, 0x56 })
local GATED_SLOTS = set({ 1, 0x11, 0x12, 0x13, 0x14, 0x1A, 0x1B, 0x1C, 0x25, 0x26, 0x27 })

-- 0x7DE460(view, &pos, R, M1, M2, M3, flags, 0, refl, 1.0)
-- view: {id (eView +8), camPos, camFwd (W), F (+0x10), min (+0x2C), planes, dt}; rend: CarRender after update()
local function draw(info, view, rend, flagsIn) for _ in next, NOJIT do end
    local D, B, out = info.D, rend.block, {}
    local GAME, NIS = info.game, 0                         -- [0xB4D964] = 0 (no NIS)
    local ride = info.ride
    local pos = { B.M[13], B.M[14], B.M[15] }
    local R = copy16(B.M)
    R[13] = 0; R[14] = 0; R[15] = 0; R[16] = 1             -- 0x7E1160: body rotation
    local refl = 0
    local m = lodMetric(view, pos, info.r)
    -- x0.7 (0x9EEF50) when [0xAB0A38] == 3 (two-player mode) and game != 3, and when refl and game != 3
    if refl ~= 0 and GAME ~= 3 then m = trunc(m * D.LOD_SCALE) end
    local T = view.min
    if m < T and view.id ~= 0x10 and view.id ~= 0x11 then return out end
    if D.A73008 == 0 then return out end
    local bVar = info.ct94 == 2
    local Mb = mmul(R, D.DRAW_BASE)
    Mb[13] = pos[1]; Mb[14] = pos[2]; Mb[15] = pos[3]; Mb[16] = 1
    -- frustum test 0x71B630(CRI +0x370, +0x380, Mb) against the render view's planes (0x71B780)
    if view.planes and frustumTest(view.planes, info.bbMin, info.bbMax, Mb) == 0 then return out end
    local fl = flagsIn or 0
    local L = (D.A63E10 == 0 or m < D.LOD_FLAG_MIN) and 1 or 0
    -- LOD (0x7DE7C0..0x7DE906)
    local i, jj = 0, 0
    if bVar then fl = 0x80000 end
    if bVar or info.lodMin == 2 then
        if m < D.LOD_FIRST_ALT then repeat for _ in next, NOJIT do end jj = jj + 1; i = i + 1 until not (m < D.LOD_TABLE_ALT[jj]) end
    else
        local tb = D.LOD_TABLE                             -- 0xA73084 needs [0xAB0A38] == 3
        while m < tb[i + 1] do for _ in next, NOJIT do end i = i + 1; jj = jj + 1 end
    end
    if refl ~= 0 and GAME ~= 3 then i = i + 1; jj = jj + 1 end
    if view.id == 3 then jj = jj + 1 end
    local A = min(info.lodMin + jj, info.lodMax)
    local Bl = min(info.lodMin + i, info.lodMax)
    if D.LOD_OVR ~= -1 then A = min(max(D.LOD_OVR, info.lodMin), info.lodMax) end
    if D.LOD2_OVR ~= -1 then Bl = min(max(D.LOD2_OVR, info.lodMin), info.lodMax) end
    -- opts.fixedLod (chip, DEVIATION for Starfall's CPU: every lod the draw picks is a whole mesh set to build there, far
    -- dearer than drawing the closest one): both lods held at the lod minimum
    if info.fixedLod then A = info.lodMin; Bl = info.lodMin end
    if A == -1 and Bl == -1 then return out end
    if info.ct94 ~= 0 then fl = bor(fl, 0x800); if NIS ~= 0 then fl = bor(fl, 0x80000) end end
    fl = bor(fl, 0x400000)
    if GAME ~= 3 then                                      -- jump table 0x7E0DA0 on ride +0x478
        local k = ride.kind
        if k == 1 or k == 2 then fl = bor(fl, 0x800) elseif k >= 3 and k <= 5 then fl = bor(fl, 0x400) elseif k == 7 then fl = bor(fl, 0x2000000) end
    end
    local camL = R_.invAffine(Mb)
    local cpos = view.camPos
    local lcRaw = { f32(cpos[1] * camL[1] + cpos[2] * camL[5] + cpos[3] * camL[9] + camL[13]),
                    f32(cpos[1] * camL[2] + cpos[2] * camL[6] + cpos[3] * camL[10] + camL[14]),
                    f32(cpos[1] * camL[3] + cpos[2] * camL[7] + cpos[3] * camL[11] + camL[15]) }   -- 0x46EFE0 (esp+0x190)
    local dx, dy, dz = view.camPos[1] - Mb[13], view.camPos[2] - Mb[14], view.camPos[3] - Mb[15]
    local dist = sqrt(dx * dx + dy * dy + dz * dz)         -- 0x46F610
    if A == 0 and dist < D.NEAR_DIST and view.id == 1 then
        local c = view.camPos
        local lc = { c[1] * camL[1] + c[2] * camL[5] + c[3] * camL[9] + camL[13],
                     c[1] * camL[2] + c[2] * camL[6] + c[3] * camL[10] + camL[14],
                     c[1] * camL[3] + c[2] * camL[7] + c[3] * camL[11] + camL[15] + D.HALF }
        local inside = true
        for k = 1, 3 do for _ in next, NOJIT do end if not (info.bbMin[k] <= lc[k] and lc[k] <= info.bbMax[k]) then inside = false end end   -- 0x4700B0
        if inside then return out end
    end
    if rend.b3258 == 1 and rend.t30DC > 0 then return out end   -- reset blink: CRI +0x3258 == 1 and +0x30DC > 0
    local Md = copy16(Mb)
    Md[15] = f32(Md[15] + D.DRAW_DZ)
    local k = (dist - D.PULL) / dist
    if GAME == 3 then Md = pullToCamera(Md, view.camPos, k) end
    -- zone visibility 0x7BDB60(CRI +0x30E0, camLocal, a, fl & 0x2000000)
    zoneTest(info, D, lcRaw, rend, band(fl, 0x2000000) ~= 0, GAME)
    fl = bor(fl, 0x80000000)
    local F8 = (GAME == 6 and NIS == 0 and view.id ~= 3) and 0x8000 or 0
    local function add(slot, lod, mdl, M, flags, extra) for _ in next, NOJIT do end
        local e = extra or {}
        e.slot = slot; e.lod = lod; e.model = mdl and mdl.hash or "DEBUG_LOD_CUBE"; e.matrix = M; e.flags = U.u32(flags)
        out[#out + 1] = e
    end
    local function skin(s) for _ in next, NOJIT do end return { d6d6080a = (s == 0x4E and info.carbonHood ~= 0) and "CRI+0x404" or "CRI+0x400", ["471a1dca"] = "CRI+0x408" } end
    -- the shadow 0x7BE4C0 (0x7DECCD) when ride +0x478 != 7, [0xA73010] and not refl; EC's Neon replaces the call
    if ride.kind ~= 7 and D.SHADOW and D.SHADOW.A73010 ~= 0 and refl == 0 then out.shadows = shadowCall(info, D, pos, Mb, GAME, view.dt or 0) end
    -- slot loop 0x7DEDB0..0x7DF2A0
    for s = 0, 0x59 do for _ in next, NOJIT do end
        local P = info.model[s][A]
        if P and P.hidden == 0 and not SKIP_SLOTS[s] then
            if s == 0x22 or s == 0x2C then                 -- mirrors
                add(s, A, P, Md, bor(F8, L, fl), { swaps = { d6d6080a = "CRI+0x400" } })
            elseif not (GATED_SLOTS[s] and D.A72FF8 == 0) then
                local v = ride.slotByte[s]
                local M = Md
                local skipIt = false
                if s == 0xD or s == 0xE or s == 0x15 or s == 0x16 then
                    if info.cartype == 0x56 then
                        local di = s == 0x15 and 0 or (s == 0xD and 1 or (s == 0xE and 2 or 3))   -- 0x7DF01C
                        M = mmul(info.doorPose[di], Md)    -- weight 0: 0xB74F00 + 64i (0x7DF063)
                    end
                elseif s == 0x1D then
                    if ride.kind ~= 7 then v = band(v, 1) end
                elseif s == 0x2D then
                    v = band(v, 1)
                    if GAME == 3 then v = 0 end            -- (car type 0x56: & [0xB74C08], .bss 0)
                    v = band(v, info.cartype == 0x56 and 0 or D.A72FF4)
                    if info.mk.driver then M = mmul(info.mk.driver, Md) end
                elseif s == 0x2F then
                    local e = info.model[0x2F][A]
                    if (e and e.hidden == 0 and info.K > 0) or (info.parts[0x2F] and info.tipOn() ~= 0) then skipIt = true end
                    v = band(v, 1)
                elseif s == 0x48 or s == 0x4A or s == 0x4F then
                    if info.K == 0 then v = band(v, 1) end
                else v = band(v, 1) end
                if not skipIt and v ~= 0 then              -- test edi, edi (0x7DEEE4)
                    if s ~= 0x2D and info.damageObj then
                        -- 0x7DF204: with CRI +0x44C, slots >= 0x17 are not drawn; else the record's matrix (= Md)
                        if s >= 0x17 then skipIt = true end
                        M = Md
                    end
                    if not skipIt then add(s, A, P, M, bor(F8, L, fl), { swaps = skin(s) }) end   -- 0x7AE210
                end
            end
        end
    end
    -- exhaust tips (A <= ride +0x28)
    if A <= ride.cap28 then
        for t = 0, 2 do for _ in next, NOJIT do end
            local mk = info.mk.tips[t]
            if info.parts[0x2F] and info.tipOn() ~= 0 and mk then
                local M, mir = nil, 0
                if t == 1 then M = mmul(mmul(D.MIRROR_TIP, mk), Md); mir = 0x40000 else M = mmul(mk, Md) end
                local P = info.model[0x2F][A]
                if P then add(0x2F, A, P, M, bor(mir, F8, L, fl), { tip = t }) end
            end
        end
    end
    -- plates (fl & 0x2000000 == 0, A <= ride +0x18)
    if band(fl, 0x2000000) == 0 and A <= ride.cap18 then
        local Rp = R_.rotY(D.PLATE_ANG)
        for _, mk in ipairs({ info.mk.plateF or false, info.mk.plateR or false }) do for _ in next, NOJIT do end
            if mk then
                local P = info.model[0x56][A]
                if P then add(0x56, A, P, mmul(mmul(Rp, mk), Md), bor(F8, L, fl)) end
            end
        end
    end
    -- spoiler (A <= ride +0x34)
    if A <= ride.cap34 then
        if info.parts[0x30] and info.useMarker2 ~= 0 and info.mk.spoiler2 then info.spoilerMarker = info.mk.spoiler2 end
        local P = info.model[0x30][A]
        if P then
            local sw = { d6d6080a = "CRI+0x400" }          -- +0x414 = 0 -> +0x400
            if info.spoilerMarker and info.parts[0x30] and info.lvl(0x30) >= 1 then add(0x30, A, P, mmul(info.spoilerMarker, Md), bor(L, fl), { swaps = sw })
            else add(0x30, A, P, Md, bor(L, fl), { swaps = sw }) end
        end
    end
    -- roof (A <= ride +0x38)
    if A <= ride.cap38 then
        local P = info.model[0x4D][A]
        if P then add(0x4D, A, P, info.mk.roof and mmul(info.mk.roof, Md) or Md, bor(F8, L, fl), { swaps = { d6d6080a = "CRI+0x400" } }) end
    end
    -- wheel transforms 0x7DF6D1..0x7DFA7A
    local function tyreAt(s) for _ in next, NOJIT do end return info.model[s][info.lodMin] end
    local function mkY(mdl, key) for _ in next, NOJIT do end
        if not mdl then return nil end
        local r = findMarker(info.body.models[mdl.hash].markers, key)
        return r and r.matrix[14] or nil
    end
    local yF0 = mkY(tyreAt(0x54), "a4ccd4ac")
    local yR0 = mkY(tyreAt(0x55), "b2e13a0d")
    local yF = yF0 == nil and 0 or yF0
    local yR = yR0 ~= nil and yR0 or (yF0 ~= nil and yF0 or 0)
    local cF, cR, zF, zR = 0, 0, 0, 0
    -- Camber hook 0x7DF765 -> 0x1001BBB0 / 0x1001BB90(ride): q = the camber part's (slot 0x44) ANGLE
    local qEC = (info.ec and info.ec.camber) and info.ecF(0x44, "ANGLE") or nil
    if A <= 1 then
        local q = qEC ~= nil and qEC or f32(ride.ride480 * D.RIDE_K)
        cF = trunc(trunc((q + info.camberF) * D.CAMBER_K) / D.CAMBER_DIV); zF = f32((q + info.camberF) * D.CAMBER_Z)
        cR = trunc(trunc((q + info.camberR) * D.CAMBER_K) / D.CAMBER_DIV); zR = f32((q + info.camberR) * D.CAMBER_Z)
    end
    local Am, Bm, Cm = {}, {}, {}
    for j = 0, 3 do for _ in next, NOJIT do end
        local W, Z, X = info.W[j], info.Z[j], info.X[j]
        local h = f32(W * info.tyreW[j >= 2 and 1 or 0] * D.WHEEL_H)
        local y = j < 2 and yF or yR
        local a = ident(); a[1] = Z; a[6] = W; a[11] = Z; a[14] = -h
        local b = ident(); b[14] = -(D.ZERO <= X and f32(X - h) or f32(h + X)); b[15] = f32(b[15] - (j < 2 and zF or zR))
        local c = ident(); if y ~= 0 then c[14] = f32(y * W - h) end
        Am[j] = a; Bm[j] = b; Cm[j] = c
        B.M1[j + 1][14] = 0; B.M2[j + 1][14] = 0; B.M3[j + 1][14] = 0   -- the conn block's wheel t.y := 0
    end
    local cam = { [0] = cF, -cF, -cR, cR }
    -- wheels (ride[0] != 0x55, ride byte +0x250, A <= ride +0x2C)
    if info.cartype ~= 0x55 and ride.slotByte[0x54] ~= 0 and A <= ride.cap2C then
        local Bw = min(Bl, ride.cap2C)
        local PF, PR = info.model[0x54][Bw], info.model[0x55][Bw]
        local tyreSw = { ["22719fa9"] = "CRI+0x40C", fd102a92 = "CRI+0x40C", ["12049251"] = "CRI+0x40C" }
        local S = info.mirrorLeft ~= 0 and D.MIRROR_WHEEL or R_.rotZ(D.WHEEL_TURN_ANG)   -- 0xB74EC0 / 0xB75000
        local mir = info.mirrorLeft ~= 0 and 0x40000 or 0
        local flat = rend.flatByte or { 0, 0, 0, 0 }
        local Fl = R_.rotX(D.FLAT_ANG)
        local outs = {}
        local PRuse = PR                                   -- a swap at j2 is kept for j3 and the duals
        for j = 0, 3 do for _ in next, NOJIT do end
            local Q = rotKeepT(B.M1[j + 1], cam[j])
            local Tm = Am[j]
            if j == 0 or j == 3 then Tm = mmul(Tm, S) end
            if flat[j + 1] ~= 0 then Tm = mmul(Tm, Fl) end
            Tm = mmul(mmul(Tm, Q), Bm[j])
            local o = mmul(Tm, Md)
            outs[j + 1] = o
            if info.zone[j] ~= 0 then
                local flags = bor((j == 0 or j == 3) and mir or 0, F8, L, fl)
                -- j2/j3 (0x7E0218 / 0x7E0470): the rear tyre at lod min + 1 when it faces away; EC (always) jumps over
                -- both tests (0x7E0216 / 0x7E0472): no swap
                if not info.ec and not info.fixedLod and j >= 2 and GAME ~= 3 and NIS == 0 and Bw == info.lodMin and info.lodMin + 1 <= info.lodMax then
                    local d = o[5] * view.camFwd[1] + o[6] * view.camFwd[2] + o[7] * view.camFwd[3]
                    if d < D.B74C78 then PRuse = info.model[0x55][info.lodMin + 1] end
                end
                local P = j < 2 and PF or PRuse
                add(j < 2 and 0x54 or 0x55, Bw, P, o, flags, { wheel = j, swaps = P and tyreSw or nil })
                if j >= 2 and info.dualRear ~= 0 then
                    local T2 = copy16(Tm)
                    T2[13] = f32(T2[13] + info.dualRear)
                    add(0x55, Bw, P, mmul(T2, Md), flags, { wheel = j, dual = 1, swaps = P and tyreSw or nil })
                end
            end
        end
        rend.wheelDrawM = outs                             -- CRI +0xC0 + 64k (effects)
    end
    -- brakes (A <= ride +0x30, lod-min slot 0x18 filled)
    if A <= ride.cap30 and info.model[0x18][info.lodMin] then
        local mm = D.MIRROR_WHEEL                          -- esp+0x130: diag(1, -1, 1, 1)
        for j = 0, 3 do for _ in next, NOJIT do end
            if info.zone[4 + j] ~= 0 then
                local Qc, Qr = rotKeepT(B.M2[j + 1], cam[j]), rotKeepT(B.M3[j + 1], cam[j])
                local Pc, Pr
                local flags = bor(F8, fl)
                if j == 1 or j == 2 then Pc = mmul(mmul(Cm[j], Qc), Bm[j]); Pr = mmul(mmul(Cm[j], Qr), Bm[j])
                else Pc = mmul(mmul(mmul(Cm[j], mm), Qc), Bm[j]); Pr = mmul(mmul(mmul(Cm[j], mm), Qr), Bm[j]); flags = bor(flags, 0x40000) end
                local tbl = (j == 0 or j == 3) and "c90" or "ca8"
                local cal, rot = info.model[j < 2 and 0x18 or 0x23][A], info.model[j < 2 and 0x19 or 0x24][A]
                local sw = { d6640dff = "CRI+0x410", a3186e2b = "CRI+0x410" }   -- +0x410 = 0: no swap
                if cal then add(j < 2 and 0x18 or 0x23, A, cal, mmul(Pc, Md), flags, { wheel = j, table = tbl, swaps = sw }) end
                if rot then add(j < 2 and 0x19 or 0x24, A, rot, mmul(Pr, Md), flags, { wheel = j, table = tbl, swaps = sw }) end
            end
        end
    end
    return out
end

-- ExtendedCustomization 0x1001B290(CRI) (hook 0x7D9E14), SPEC 25.28: records of the 0x588 texture table (the JS's
-- notes). Table records are 1-based here (record r at T[r + 1]).
local function hx(v) for _ in next, NOJIT do end return string.format("%08x", U.u32(v)) end
local function ecTables(body, ec) for _ in next, NOJIT do end
    local T = body.tables and U.key(body.tables, "588")
    if not T then return end
    if ec.tires then
        local p = ec.part(0x46)
        if p ~= nil then
            local t = ec.int(p, "TEXTURE_NAME")
            if t ~= 0 then T[6] = { hx(bhs("TIRE_STYLE01")), hx(t) }; T[12] = { hx(bhs("TIRE_STYLE02")), hx(t) } end
            local n = ec.int(p, "TEXTURE_NAME_N")
            if n ~= 0 then T[11] = { hx(bhs("TIRE_STYLE01_N")), hx(n) }; T[13] = { hx(bhs("TIRE_STYLE02_N")), hx(n) } end
        end
    end
    if ec.plate then
        local tex = 0
        local p = ec.part(0x56)
        if body.cartype_0x94 == 1 and (p == nil or ec.stock(p)) then tex = bhs("LP_COP") end
        if p ~= nil and tex == 0 then tex = ec.int(p, "TEXTURE_NAME") end
        if tex ~= 0 then T[8] = { hx(bhs("LICENSEPLATE")), hx(tex) } end
    end
end

-- index.html ecRender(body) for the chip: the flags come with the car's data (head.ec, tools/export_chip.py), the parts and
-- their attributes from body.parts (the options' attrs after a rebuild; tools/export_body.py ec_attrs). Floats are stored
-- as the binary32 value, ints as the raw int32. The lookups are built once per body.parts (a new draw info follows a change).
local function ecRender(body, flags) for _ in next, NOJIT do end
    if not flags or not body then return nil end
    local bySlot, byPart = {}, {}
    for _, e in ipairs(body.parts) do for _ in next, NOJIT do end
        if e.part ~= nil and bySlot[e.slot] == nil then bySlot[e.slot] = e end
        if e.part ~= nil and byPart[e.part] == nil then byPart[e.part] = e.attrs or {} end
    end
    local ec = {}
    for k, v in pairs(flags) do for _ in next, NOJIT do end ec[k] = v end
    function ec.part(slot) for _ in next, NOJIT do end local e = bySlot[slot]; return e and e.part or nil end
    function ec.int(p, name) for _ in next, NOJIT do end local a = byPart[p]; return a and a[name] or 0 end
    function ec.stock(p) for _ in next, NOJIT do end local a = byPart[p]; return a ~= nil and a.A_03B83203 == 1 end
    function ec.attr(slot, name) for _ in next, NOJIT do end local e = bySlot[slot]; local a = e and e.attrs; return a and a[name] or nil end
    return ec
end

return { CarDrawInfo = CarDrawInfo, ecRender = ecRender, draw = draw, lodMetric = lodMetric, viewScale = viewScale, rideInit = rideInit,
    frustumPlanes = frustumPlanes, frustumTest = frustumTest, ecTables = ecTables, bhs = bhs }
