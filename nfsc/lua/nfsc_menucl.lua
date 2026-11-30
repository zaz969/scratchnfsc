--@name NFSC customize menu (client)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The G menu on the chip: the game's customize flow (nfsc_fescreens.lua on nfsc_fengine.lua, bit-identical to the web
-- port: tools/parity_fe.py) entered as the web page's toggleMenu does (web/index.html), drawn with the HUD's FE drawer
-- (nfsc_hudcl.lua: H.layout / H.offscreen / H.draw on this poly list), seen through the FE camera (nfsc_fescr_j.lua
-- CarView) placed on the car.
-- Data: menu.dat (tools/export_chip_fe.py menu): the 21 menu packages (each JSON decoded when first opened), their
-- textures and the screens' tables (fe_parts, perf_ratings, fe_camera, ec, fe_sounds).
-- The keys: the game's PC bindings (index.exe.input.keys: DirectInput codes) on GMod's keys; Backspace also cancels
-- (DEVIATION: Escape opens GMod's own menu).
-- DEVIATIONS (Starfall / the world car): the FE car stays where it is in the world (the menu camera's frame is the car's
-- render matrix, as the web page places it); the turntable (+0x78) turns the camera the other way instead of the car;
-- the camera's field of view uses the chase camera's projection rule with the FE camera's angle.

local U = require("nfsc_util.lua")
local FE = require("nfsc_fengine.lua")
local FP = require("nfsc_feparts.lua")
local SC = require("nfsc_fescreens.lua")
local CAM = require("nfsc_camera.lua")
local HudCl = require("nfsc_hudcl.lua")
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor = bit.band, bit.bor

local M = {}
M.__index = M

-- DirectInput codes (index.exe.input.keys) -> GMod keys
local DIK = { [200] = { KEY.UP }, [208] = { KEY.DOWN }, [203] = { KEY.LEFT }, [205] = { KEY.RIGHT }, [28] = { KEY.ENTER, KEY.PAD_ENTER },
    [1] = { KEY.ESCAPE, KEY.BACKSPACE }, [57] = { KEY.SPACE }, [50] = { KEY.M }, [20] = { KEY.T }, [2] = { KEY["1"] }, [3] = { KEY["2"] },
    [4] = { KEY["3"] }, [5] = { KEY["4"] }, [10] = { KEY["9"] }, [11] = { KEY["0"] }, [59] = { KEY.F1 }, [60] = { KEY.F2 } }

-- the tables every opening shares (decoded once per session of the chip)
local shared = nil
local function blob(dat, base, b) for _ in next, NOJIT do end return string.sub(dat, base + b.at + 1, base + b.at + b.size) end
local function sharedOf(dat) for _ in next, NOJIT do end
    if shared and shared.dat == dat then return shared end
    local n = tonumber(string.sub(dat, 1, 8))
    local head = json.decode(string.sub(dat, 9, 8 + n), true)
    local base = 8 + n
    local J = {}
    for k, b in pairs(head.json) do for _ in next, NOJIT do end J[k] = b end
    shared = { dat = dat, head = head, base = base }
    shared.db = FP.PartsDB.new(json.decode(blob(dat, base, J.fe_parts), true))
    shared.perf = json.decode(blob(dat, base, J.perf), true)
    shared.feCam = json.decode(blob(dat, base, J.fe_camera), true)
    shared.ecData = json.decode(blob(dat, base, J.ec), true)
    -- the packages: decoded when the engine first opens one
    local P = {}
    shared.packages = setmetatable({}, { __index = function(t, name) for _ in next, NOJIT do end
        local b = U.key(head.packages, name)
        if not b then return nil end
        local j = json.decode(blob(dat, base, b), true)
        rawset(t, name, j)
        return j
    end })
    shared.ec = SC.ExtCustom.new(shared.ecData, shared.db)
    return shared
end
M.sharedOf = sharedOf

-- the FE record of the session's car (0x4C47F0 from the ride): kept by the client across openings (ctx.record)
function M.recordOf(db, body) for _ in next, NOJIT do end
    local function rideOf(slot) for _ in next, NOJIT do end for _, x in ipairs(body.parts) do for _ in next, NOJIT do end if x.slot == slot then return x.part end end return nil end
    return FP.FERecord.fromRide(db, body.cartype, rideOf, function(n) for _ in next, NOJIT do end
        local c = n == 0 and body.options and body.options.paint and body.options.paint.current
        if c then return { swatch = c.swatch, group = c.group, t3 = c.t3, t4 = c.t4 } end
        return nil
    end)
end

-- ctx: {dat, body (body.json), phys (the car data), carName, record, show(record) (the preview), feSounds, onSound(i)}
function M.new(ctx) for _ in next, NOJIT do end
    local self = setmetatable({ ctx = ctx, mask = 0, open = true }, M)
    local S = sharedOf(ctx.dat)
    self.S = S
    local head = S.head
    FE.init(head.index, CAM)
    local data = { index = head.index, packages = S.packages, fonts = head.fonts, strings = head.strings, tex = head.tex,
        languageSlots = { "Global", "Frontend" } }
    local E = FE.Engine.new(data)
    E.input = 1
    E.padSource = function() for _ in next, NOJIT do end return self.mask end
    self.E = E
    local body = ctx.body
    if not ctx.record then ctx.record = M.recordOf(S.db, body) end
    -- the record's performance pairs follow the car's (installed as 0x4C4760 does)
    local key = string.lower(ctx.carName)
    local page = { db = S.db, feCamera = S.feCam, perfTable = S.perf }
    page.upgrades = function() for _ in next, NOJIT do end return ctx.phys.upgrades end
    page.savedRecord = function() for _ in next, NOJIT do end return ctx.record end
    page.carType = function() for _ in next, NOJIT do end return body.cartype end
    page.showCar = function(rec) for _ in next, NOJIT do end if ctx.show then ctx.show(rec) end end
    page.carLoaded = function() for _ in next, NOJIT do end return true end
    page.sculptState = function() for _ in next, NOJIT do end return nil end           -- Autosculpt geometry is not on the chip yet (ride values kept)
    page.clock = function() for _ in next, NOJIT do end return timer.realtime() end
    page.carKey = function() for _ in next, NOJIT do end return FP.vltHash(key) end
    self.page = page
    local vars = { t = { [7000] = 0 } }
    function vars:get(k) for _ in next, NOJIT do end return self.t[k] end
    function vars:set(k, v) for _ in next, NOJIT do end self.t[k] = v end
    self.session = SC.CustomizeSession.new(page)
    self.host = SC.Host.new(E, { ec = S.ec, vars = vars, session = self.session, clock = page.clock,
        onExit = function() for _ in next, NOJIT do end self.exitRequested = true end, feSounds = ctx.feSounds, onSound = ctx.onSound })
    -- the drawer: the HUD's, on this poly list (its textures are this set's)
    self.draw = setmetatable({ head = head, dat = S.dat, base = S.base, tag = "menu", mats = {}, polys = {} }, HudCl)
    self.host:enterCustomize(0xE)
    return self
end

-- the pad mask from the keys held (0x584160's pad 0)
function M:readKeys() for _ in next, NOJIT do end
    local m = 0
    for _, k in ipairs(self.E.data.index.exe.input.keys) do for _ in next, NOJIT do end
        for _, d in ipairs(k.dik) do for _ in next, NOJIT do end
            local ks = DIK[d]
            if ks then for _, gk in ipairs(ks) do for _ in next, NOJIT do end if gk and input.isKeyDown(gk) then m = bor(m, k.mask) end end end
        end
    end
    self.mask = u32(m)
end

-- think: the FE frame (0x5BB510) and the poly list
function M:frame(dt) for _ in next, NOJIT do end
    self:readKeys()
    self.host:frame(dt)
    self.draw.polys = self.E:render()
    self.draw:layout()
end
function M:offscreen() for _ in next, NOJIT do end self.draw:offscreen() end
function M:drawHud() for _ in next, NOJIT do end self.draw:draw() end

-- the FE camera on the car: the camera's view (car-centred W metres) placed in the world by the car's draw pose
-- {p (W), f, l, u} (nfsc_cl.lua poseOf). p is the model's origin, just above the road, not the physics body's centre.
function M:view(pose, worldOf) for _ in next, NOJIT do end
    local cam = self.session.view.cam
    local V = cam.view
    if not V then return nil end
    local K = CAM.M
    local Vi = K.invRigid(V)
    local eye = { Vi[13], Vi[14], Vi[15] }
    local fwd = { Vi[9], Vi[10], Vi[11] }
    -- the turntable: the camera turned the other way about the car's up
    local a = -(self.session.view.turn or 0) / 65536 * 2 * math.pi
    local ca, sa = math.cos(a), math.sin(a)
    local function rot(v) for _ in next, NOJIT do end return { v[1] * ca - v[2] * sa, v[1] * sa + v[2] * ca, v[3] } end
    eye = rot(eye); fwd = rot(fwd)
    local P, F, L, Up = pose.p, pose.f, pose.l, pose.u
    local function toWorld(v, isPoint) for _ in next, NOJIT do end
        local x, y, z = v[1], v[2], v[3]
        local w = { F[1] * x + L[1] * y + Up[1] * z, F[2] * x + L[2] * y + Up[2] * z, F[3] * x + L[3] * y + Up[3] * z }
        if isPoint then w = { w[1] + P[1], w[2] + P[2], w[3] + P[3] } end
        return w
    end
    local ew, fw = toWorld(eye, true), toWorld(fwd, false)
    local vs = trunc(cam.fov16 * 0.75 * self.ctx.phys.camera.exe.consts.PROJ_PLAYER * 0.5)    -- 0x71B780
    local t = CAM.sin16(vs) / CAM.cos16(vs)
    return { origin = worldOf(ew), angles = Vector(fw[1], fw[2], fw[3]):getAngle(), fov = 2 * math.atan(t * 4 / 3) * 180 / math.pi,
        drawviewer = false, znear = 3 }
end

function M:destroy() for _ in next, NOJIT do end
    if self.draw then self.draw:destroy() end
    self.open = false
end

-- ------------------------------------------------------------------ the record on the wire (nfsc_rec)
-- u16 node count, u16 nodes; 7 x (u8 level, u8 tune code); 2 paint entries x (i32 swatch, i32 group, u8 b4, u8 b5) (-1
-- = none); f32 ride height (record +0x468); 231 x f32 Autosculpt values; u8 layers, per layer i32 part, i16 x, y, u8 a,
-- b, sx, sy, mirror, 4 x (i32 part, u8 b1, u8 b2)
local function u8(v) for _ in next, NOJIT do end return string.char(band(v, 255)) end
local function u16(v) for _ in next, NOJIT do end return string.char(band(v, 255), band(bit.rshift(v, 8), 255)) end
local function i32(v) for _ in next, NOJIT do end v = bit.tobit(v); return string.char(band(v, 255), band(bit.rshift(v, 8), 255), band(bit.rshift(v, 16), 255), band(bit.rshift(v, 24), 255)) end
local function fl(v) for _ in next, NOJIT do end return i32(U.f32Bits(v)) end
function M.encode(R) for _ in next, NOJIT do end
    local o = {}
    o[#o + 1] = u16(#R.nodes)
    for _, v in ipairs(R.nodes) do for _ in next, NOJIT do end o[#o + 1] = u16(v) end
    for t = 0, 6 do for _ in next, NOJIT do end local p = R:perfPair(t); o[#o + 1] = u8(p[1]); o[#o + 1] = u8(p[2]) end
    for n = 0, 1 do for _ in next, NOJIT do end local p = R:paint(n); o[#o + 1] = i32(p.swatch or -1); o[#o + 1] = i32(p.group or -1); o[#o + 1] = u8(p.b4); o[#o + 1] = u8(p.b5) end
    o[#o + 1] = fl(R.extra.h468 or 0)
    local s = R:sculpt()
    for r = 0, 20 do for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end o[#o + 1] = fl(s[r][z]) end end
    local V = R:vinyl()
    o[#o + 1] = u8(#V)
    for _, L in ipairs(V) do for _ in next, NOJIT do end
        o[#o + 1] = i32(L.part or -1); o[#o + 1] = u16(L.x); o[#o + 1] = u16(L.y)
        o[#o + 1] = u8(L.a); o[#o + 1] = u8(L.b); o[#o + 1] = u8(L.sx); o[#o + 1] = u8(L.sy); o[#o + 1] = u8(L.mirror)
        for _, c in ipairs(L.colours) do for _ in next, NOJIT do end o[#o + 1] = i32(c.part or -1); o[#o + 1] = u8(c.b1); o[#o + 1] = u8(c.b2) end
    end
    return table.concat(o)
end
function M.decode(s, db, cartype) for _ in next, NOJIT do end
    local R = FP.FERecord.new(db, cartype)
    local pos = 0
    local function r8() for _ in next, NOJIT do end pos = pos + 1; return string.byte(s, pos) end
    local function r16() for _ in next, NOJIT do end local v = U.u16(s, pos); pos = pos + 2; return v end
    local function ri16() for _ in next, NOJIT do end local v = U.i16(s, pos); pos = pos + 2; return v end
    local function r32() for _ in next, NOJIT do end local v = U.i32(s, pos); pos = pos + 4; return v end
    local function rf() for _ in next, NOJIT do end local v = U.rf32(s, pos); pos = pos + 4; return v end
    local function opt(v) for _ in next, NOJIT do end if v < 0 then return nil end return v end
    local n = r16()
    for i = 1, n do for _ in next, NOJIT do end R.nodes[i] = r16() end
    for t = 0, 6 do for _ in next, NOJIT do end local l = r8(); local c = r8(); if l ~= 0 or c ~= 0 then R:setPerf(t, { l, c }) end end
    for k = 0, 1 do for _ in next, NOJIT do end
        local sw, gr = opt(r32()), opt(r32())
        local b4, b5 = r8(), r8()
        if sw ~= nil or gr ~= nil then R:setPaint(k, { swatch = sw, group = gr, b4 = b4, b5 = b5 }) end
    end
    R.extra.h468 = rf()
    for r = 0, 20 do for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end R:sculptSet(r, z, rf()) end end
    local nl = r8()
    for _ = 1, nl do for _ in next, NOJIT do end
        local p = opt(r32())
        local L = { part = p, x = ri16(), y = ri16(), a = r8(), b = r8(), sx = r8(), sy = r8(), mirror = r8(), colours = {} }
        for c = 1, 4 do for _ in next, NOJIT do end L.colours[c] = { part = opt(r32()), b1 = r8(), b2 = r8() } end
        local V = R:vinyl()
        V[#V + 1] = L
    end
    return R
end

-- ------------------------------------------------------------------ the record on the car (web/index.html showCar, applyRecordPerf)
-- What the chip shows of a record (its "look"): the window tint (slot 0x66 -> CRI +0x408), the body paint (record +0xC0
-- entry 0 -> 0x7D2E60 -> ride +0x280), the ride height (record +0x468 -> ride +0x480) and the performance pairs (the
-- vehicle rebuilt from 0x6CD770's attributes). Body kits / rims / Autosculpt / vinyls / decals need their geometry and
-- textures on the chip (not exported yet): the record keeps them and travels whole with the look.
-- The look needs no parts table, so every client applies it as it arrives (only the menu's user decodes the record).
function M.lookOf(rec, phys) for _ in next, NOJIT do end
    local e = rec:paint(0)
    local L = { tint = rec:installed(0x66) or -1, swatch = e.swatch or -1, group = e.group or -1, b4 = e.b4, b5 = e.b5,
        h468 = rec.extra.h468 or 0, pairs = {} }
    for t = 0, 6 do for _ in next, NOJIT do end L.pairs[t] = rec:perfPair(t) end
    return L
end
-- 32 bytes: i32 tint part, i32 swatch, i32 group, u8 b4, u8 b5, f32 ride height, 7 x (u8 level, u8 code)
function M.encodeLook(L) for _ in next, NOJIT do end
    local o = { i32(L.tint), i32(L.swatch), i32(L.group), u8(L.b4), u8(L.b5), fl(L.h468) }
    for t = 0, 6 do for _ in next, NOJIT do end o[#o + 1] = u8(L.pairs[t][1]); o[#o + 1] = u8(L.pairs[t][2]) end
    return table.concat(o)
end
M.LOOK_BYTES = 32
function M.decodeLook(s) for _ in next, NOJIT do end
    local L = { tint = U.i32(s, 0), swatch = U.i32(s, 4), group = U.i32(s, 8), b4 = string.byte(s, 13), b5 = string.byte(s, 14),
        h468 = U.rf32(s, 14), pairs = {} }
    for t = 0, 6 do for _ in next, NOJIT do end L.pairs[t] = { string.byte(s, 19 + 2 * t), string.byte(s, 20 + 2 * t) } end
    return L
end
-- the look onto the body (body.json of the chip body): returns colours changed, ride height changed
function M.applyLook(body, L, custom) for _ in next, NOJIT do end
    local changed = false
    local T = body.options and body.options.tint
    if T and L.tint >= 0 then
        for _, o in ipairs(T.parts) do for _ in next, NOJIT do end
            if o.part == L.tint then
                if U.key(body.cri_materials, "408") ~= o.material then body.cri_materials["408"] = o.material; changed = true end
                break
            end
        end
    end
    if L.swatch >= 0 and L.group >= 0 and body.options and body.options.paint then
        local k = L.group .. ":" .. L.swatch .. ":" .. L.b4 .. ":" .. L.b5
        if body._paintKey ~= k then
            local t3, t4 = f32(1.0 - f32(L.b4 * 0.0714285746216774)), f32(1.0 - f32(L.b5 * 0.1111111119389534))
            local r = custom.paintRecord(body, L.group, L.swatch, t3, t4)
            if r then
                body._paintKey = k
                body.ride_paint = body.ride_paint or {}
                body.ride_paint.constants = custom.constants(r, body.lightmat_k)
                body.cri_materials["400"] = "ride+0x280"
                changed = true
            end
        end
    end
    local rideChanged = (body.ride480 or 0) ~= L.h468
    body.ride480 = L.h468
    return changed, rideChanged
end
-- the pairs differ from the ones the car was built with
function M.samePairs(a, b) for _ in next, NOJIT do end
    for t = 0, 6 do for _ in next, NOJIT do end
        local x, y = a and a[t] or { 0, 0 }, b and b[t] or { 0, 0 }
        if x[1] ~= y[1] or x[2] ~= y[2] then return false end
    end
    return true
end

return M
