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

-- the tables every opening shares (decoded once per session of the chip). The decodes are the menu's biggest costs, so
-- they run as steps of a coroutine: M.loader(dat) gives a stepper the client runs one step a frame (CPU allowing),
-- sharedOf runs whatever is left at once.
local shared, building = nil, nil
local PIECE_BYTES = 128 * 1024                            -- fe_parts JSON decoded per loader step (menu.dat 2)
local EARLY_PACKAGES = { "FeCustomizeMain.fng", "FeCustomizeParts.fng" }
local SPARE_PACKAGES = { "FeCustomizeParts.fng" }         -- copied ahead of their opens (S.spareStep)
local SPARE_SLICE = 100                                   -- objects copied per step
local function blob(dat, base, b) for _ in next, NOJIT do end return string.sub(dat, base + b.at + 1, base + b.at + b.size) end
local function build(dat) for _ in next, NOJIT do end
    local n = tonumber(string.sub(dat, 1, 8))
    local head = json.decode(string.sub(dat, 9, 8 + n), true)
    coroutine.yield()
    local base = 8 + n
    local J = {}
    for k, b in pairs(head.json) do for _ in next, NOJIT do end J[k] = b end
    local S = { dat = dat, head = head, base = base }
    local parts
    local F = J.fe_parts
    if F.split then
        -- menu.dat 2: fe_parts as pieces {path, at, size}, each {"v": value}; decoded about PIECE_BYTES a step
        parts = {}
        local done = 0
        for _, pc in ipairs(F.split) do for _ in next, NOJIT do end
            local v = json.decode(blob(dat, base, pc), true).v
            local t, path = parts, pc.path
            for i = 1, #path - 1 do for _ in next, NOJIT do end
                local k = path[i]
                if t[k] == nil then t[k] = {} end
                t = t[k]
            end
            t[path[#path]] = v
            done = done + pc.size
            if done >= PIECE_BYTES then done = 0; coroutine.yield() end
        end
    else
        parts = json.decode(blob(dat, base, F), true)
    end
    coroutine.yield()
    S.db = FP.PartsDB.new(parts)
    coroutine.yield()
    S.perf = json.decode(blob(dat, base, J.perf), true)
    S.feCam = json.decode(blob(dat, base, J.fe_camera), true)
    coroutine.yield()
    S.ecData = json.decode(blob(dat, base, J.ec), true)
    coroutine.yield()
    -- the packages: decoded when the engine first opens one, or ahead of it in quiet frames (M:prefetch); menu.dat 2
    -- keeps each as pieces (everything but the objects, then slices of objects) so the decode can go a piece at a time
    local partial = {}                                     -- name -> {j, i (the next piece)}
    local function advance(name, budget) for _ in next, NOJIT do end                   -- decodes pieces of name (about budget bytes; nil: all)
        local b = U.key(head.packages, name)
        if not b then return nil, true end
        if not b.split then return json.decode(blob(dat, base, b), true), true end
        local P = partial[name] or { i = 1 }
        partial[name] = P
        local used = 0
        while P.i <= #b.split and (not budget or used < budget) do for _ in next, NOJIT do end
            local pc = b.split[P.i]
            local v = json.decode(blob(dat, base, pc), true).v
            if pc.append then
                local O = P.j.objects; for _, o in ipairs(v) do for _ in next, NOJIT do end O[#O + 1] = o end
                if budget then FE.warmRaw(v) end           -- ahead of an open: the objects' words parsed too
            else P.j = v; P.j.objects = P.j.objects or {} end
            used = used + pc.size
            P.i = P.i + 1
        end
        if P.i > #b.split then partial[name] = nil; return P.j, true end
        return nil, false
    end
    S.packages = setmetatable({}, { __index = function(t, name) for _ in next, NOJIT do end
        local j = advance(name, nil)
        if j then rawset(t, name, j) end
        return j
    end })
    -- prefetch(budget): about budget bytes of the next package not decoded yet; false once all are
    S.packageNames = {}
    for _, name in ipairs(head.packageOrder or {}) do for _ in next, NOJIT do end S.packageNames[#S.packageNames + 1] = name end
    if #S.packageNames == 0 then
        for name in pairs(head.packages) do for _ in next, NOJIT do end S.packageNames[#S.packageNames + 1] = tostring(name) end
        table.sort(S.packageNames)
    end
    local nextI = 1
    function S.prefetch(budget) for _ in next, NOJIT do end
        while nextI <= #S.packageNames do for _ in next, NOJIT do end
            local name = S.packageNames[nextI]
            if rawget(S.packages, name) ~= nil then nextI = nextI + 1
            else
                local j, done = advance(name, budget)
                if done then rawset(S.packages, name, j); nextI = nextI + 1 end
                return true
            end
        end
        return false
    end
    -- the packages the menu opens first, decoded here a piece a step (the loader runs before the menu opens): the main
    -- menu (open at once) and the parts package (CAR SELECT, the first option, and every part list: 684 KB, a spike of
    -- its own when decoded whole in the frame a list opens)
    for _, name in ipairs(EARLY_PACKAGES) do for _ in next, NOJIT do end
        while rawget(S.packages, name) == nil do for _ in next, NOJIT do end
            local j, done = advance(name, 1)                 -- (one piece a step)
            if done then if j then rawset(S.packages, name, j) end; break end
            coroutine.yield()
        end
        coroutine.yield()
    end
    -- the spare copies (the engine copies a package at every open: 684 KB of tables for the parts package, opened by
    -- every list): copied ahead a slice of objects a step, here and in the menu's quiet frames (M:frame)
    S.spares, S.spareJobs = {}, {}
    function S.spareStep() for _ in next, NOJIT do end                                 -- one slice of the next missing copy; false when none
        for _, name in ipairs(SPARE_PACKAGES) do for _ in next, NOJIT do end
            local j = rawget(S.packages, name)
            if j and not S.spares[name] then
                local J = S.spareJobs[name]
                if not J then
                    local top = {}
                    for k, v in pairs(j) do for _ in next, NOJIT do end if k ~= "objects" then top[k] = U.deepCopy(v) end end
                    top.objects = {}
                    J = { out = top, i = 1, src = j }
                    S.spareJobs[name] = J
                    return true
                end
                local O, n = J.src.objects, #J.src.objects
                local last = math.min(n, J.i + SPARE_SLICE - 1)
                for i = J.i, last do for _ in next, NOJIT do end J.out.objects[i] = U.deepCopy(O[i]) end
                J.i = last + 1
                if J.i > n then S.spares[name] = J.out; S.spareJobs[name] = nil end
                return true
            end
        end
        return false
    end
    for _ = 1, 10000 do for _ in next, NOJIT do end if not S.spareStep() then break end; coroutine.yield() end
    S.ec = SC.ExtCustom.new(S.ecData, S.db)
    shared = S
end
-- a stepper for dat's shared tables: step() runs one part, returns true once they're ready
function M.loader(dat) for _ in next, NOJIT do end
    if shared and shared.dat == dat then return { step = function() for _ in next, NOJIT do end return true end } end
    if not building or building.dat ~= dat then
        building = { dat = dat, co = coroutine.create(function() for _ in next, NOJIT do end build(dat) end) }
    end
    local B = building
    return { step = function() for _ in next, NOJIT do end
        if shared and shared.dat == dat then return true end
        coroutine.resume(B.co)                             -- (Starfall's resume is unprotected: an error goes up)
        if coroutine.status(B.co) == "dead" then building = nil; return shared ~= nil and shared.dat == dat end
        return false
    end }
end
local function sharedOf(dat) for _ in next, NOJIT do end
    if shared and shared.dat == dat then return shared end
    local L = M.loader(dat)
    while not L.step() do for _ in next, NOJIT do end end
    return shared
end
M.sharedOf = sharedOf

-- the FE record of the session's car (0x4C47F0 from the ride): kept by the client across openings (ctx.record)
-- (the ride's vinyl layers: the stock ride's preset layers from vinyl/<car>.json, no mirror bits (0x7D6EE0))
function M.recordOf(db, body, presetLayers) for _ in next, NOJIT do end
    local function rideOf(slot) for _ in next, NOJIT do end for _, x in ipairs(body.parts) do for _ in next, NOJIT do end if x.slot == slot then return x.part end end return nil end
    return FP.FERecord.fromRide(db, body.cartype, rideOf, function(n) for _ in next, NOJIT do end
        local c = n == 0 and body.options and body.options.paint and body.options.paint.current
        if c then return { swatch = c.swatch, group = c.group, t3 = c.t3, t4 = c.t4 } end
        return nil
    end, function() for _ in next, NOJIT do end
        local out = {}
        for i, L in ipairs(presetLayers or {}) do for _ in next, NOJIT do end out[i] = { part = L.part, colours = L.colours, d40 = L.d40, d44 = L.d44, mirror = 0 } end
        return out
    end)
end

local PREVIEW_REST, PREVIEW_LOAD = 0.25, 0.8
local SCULPT_REST = 0.06                -- a sculpt value change (no download): its shorter rest
-- ctx: {dat, body (body.json), phys (the car data), carName, record, show(record, edit) (the preview), sculptState(),
-- presetLayers (vinyl/<car>.json preset_layers), feSounds, onSound(i), cars ({names, current}: the car list),
-- introPlayed (reopened after a car change: no intro sound)}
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
    E.cull = true                                          -- off-screen text gets no glyphs (nfsc_fengine.lua textOff)
    E.spareCopy = function(name, j) for _ in next, NOJIT do end                        -- a copy made ahead (S.spareStep), used once
        local c = S.spares and S.spares[name]
        if c and S.packages[name] == j then S.spares[name] = nil; return c end
        return nil
    end
    E.padSource = function() for _ in next, NOJIT do end return self.mask end
    -- the mouse (index.html feMouse: the game's mouse object 0xB1F634): the cursor on the 640 x 480 FE screen, the
    -- buttons held (or clicked) since the last FE frame, the wheel turned since then (120 a notch, + = away)
    self.ms = { x = 320, y = 240, left = false, right = false, wheel = 0 }
    self.wheelAcc, self.btn = 0, 0
    E.mouseSource = function() for _ in next, NOJIT do end return self.ms end
    self.E = E
    local body = ctx.body
    if not ctx.record then ctx.record = M.recordOf(S.db, body, ctx.presetLayers) end
    -- the record's performance pairs follow the car's (installed as 0x4C4760 does)
    local key = string.lower(ctx.carName)
    local page = { db = S.db, feCamera = S.feCam, perfTable = S.perf }
    page.upgrades = function() for _ in next, NOJIT do end return ctx.phys.upgrades end
    page.savedRecord = function() for _ in next, NOJIT do end return ctx.record end
    page.carType = function() for _ in next, NOJIT do end return body.cartype end
    -- the car preview waits until the selection has rested PREVIEW_REST s (scrolling through a list rebuilds the body once)
    page.showCar = function(rec, edit) for _ in next, NOJIT do end self.showRec, self.showEdit = rec, edit; self.showAt = timer.realtime() end
    page.carLoaded = function() for _ in next, NOJIT do end return true end
    -- the FE car's Autosculpt state (nfsc_parts.lua: the shown car's nfsc_sculpt.lua Sculpt)
    page.sculptState = function() for _ in next, NOJIT do end return ctx.sculptState and ctx.sculptState() or nil end
    -- after the FE copies a record's sculpt values into the shown ride (0x85EA20 with [0xB74DB2]): the morph pass runs
    -- on the preview (index.html sculptChanged)
    page.sculptChanged = function(rec) for _ in next, NOJIT do end                     -- values only (no download): a shorter rest
        self.showRec, self.showEdit = rec, self.showEdit; self.showAt = timer.realtime() - PREVIEW_REST + SCULPT_REST
    end
    page.clock = function() for _ in next, NOJIT do end return timer.realtime() end
    page.carKey = function() for _ in next, NOJIT do end return FP.vltHash(key) end
    self.page = page
    local vars = { t = { [7000] = 0 } }
    function vars:get(k) for _ in next, NOJIT do end return self.t[k] end
    function vars:set(k, v) for _ in next, NOJIT do end self.t[k] = v end
    self.session = SC.CustomizeSession.new(page)
    -- the car list (CAR SELECT, PORT_EXCEPTIONS 24; index.html ctx.cars): ctx.cars = {names, current (0-based)};
    -- choosing closes the menu with chooseCar set (the client loads that car, then opens the menu again)
    local cars
    if ctx.cars then
        cars = { list = function() for _ in next, NOJIT do end local o = {}; for i, n in ipairs(ctx.cars.names) do for _ in next, NOJIT do end o[i] = string.upper(n) end; return o end,
            current = function() for _ in next, NOJIT do end return ctx.cars.current end,
            choose = function(i) for _ in next, NOJIT do end self.chooseCar = i; self.exitRequested = true end }
    end
    self.host = SC.Host.new(E, { ec = S.ec, vars = vars, session = self.session, clock = page.clock, cars = cars,
        introPlayed = ctx.introPlayed,
        onExit = function() for _ in next, NOJIT do end self.exitRequested = true end, feSounds = ctx.feSounds, onSound = ctx.onSound })
    -- the drawer: the HUD's, on this poly list (its textures are this set's)
    self.draw = setmetatable({ head = head, dat = S.dat, base = S.base, tag = "menu", mats = {}, polys = {} }, HudCl)
    self.host:enterCustomize(0xE)
    return self
end

-- the pad mask from the keys held (0x584160's pad 0), gathered over the frames between two FE frames
function M:readKeys() for _ in next, NOJIT do end
    local m = 0
    for _, k in ipairs(self.E.data.index.exe.input.keys) do for _ in next, NOJIT do end
        for _, d in ipairs(k.dik) do for _ in next, NOJIT do end
            local ks = DIK[d]
            if ks then for _, gk in ipairs(ks) do for _ in next, NOJIT do end if gk and input.isKeyDown(gk) then m = bor(m, k.mask) end end end
        end
    end
    self.held = bor(self.held or 0, m)
    -- CHIP: input.enableCursor (gui.EnableScreenClicker) needs the HUD connected; tried again each second until it takes
    if not self.cursorOn and timer.realtime() - (self.cursorTry or -1) >= 1 then
        self.cursorTry = timer.realtime()
        self.cursorOn = pcall(input.enableCursor, true)
    end
    if self.cursorOn then
        local cx, cy = input.getCursorPos()
        local w, h = self.scrW or 1920, self.scrH or 1080
        self.cx, self.cy = math.floor(cx * 640 / w), math.floor(cy * 480 / h)
        self.btn = bor(self.btn, input.isMouseDown(MOUSE.LEFT) and 1 or 0, input.isMouseDown(MOUSE.RIGHT) and 2 or 0)
    end
end
-- the mouseWheeled hook (GMod: +1 a notch away from the user)
function M:wheel(d) for _ in next, NOJIT do end self.wheelAcc = self.wheelAcc + d * 120 end

-- CHIP DEVIATION (cost): the FE frame runs at most FE_RATE times a second, fewer as the chip's CPU load rises (the FE
-- clock gets the time that passed, at most FE_MAX_DT); the keys held in between count as held; the camera is blended
-- between the last two FE frames, so it moves smoothly at any rate.
local FE_RATES = { { 0.5, 1 / 60 }, { 0.65, 1 / 30 }, { 0.8, 1 / 20 } }
local FE_SLOW, FE_MAX_DT = 1 / 10, 0.1
local PREFETCH_EVERY, PREFETCH_LOAD, PREFETCH_BYTES = 0, 0.45, 64 * 1024   -- a frame, under this load, per frame
local function feStep(load) for _ in next, NOJIT do end
    for _, r in ipairs(FE_RATES) do for _ in next, NOJIT do end if load < r[1] then return r[2] end end
    return FE_SLOW
end
-- think: the FE frame (0x5BB510) and the poly list; load = the chip's CPU share (0..1)
function M:frame(dt, load) for _ in next, NOJIT do end
    load = load or 0
    self:readKeys()
    self.acc = (self.acc or 0) + dt
    local step = feStep(load)
    if self.acc >= step then
        local fdt = math.min(self.acc, FE_MAX_DT)
        self.acc = 0
        self.mask = u32(self.held)
        self.held = 0
        if self.mask ~= 0 then self.touched = true end   -- keys used: the record may have changed (nfsc_cl.lua saves it)
        local ms = self.ms
        ms.x, ms.y = self.cx or ms.x, self.cy or ms.y
        ms.left, ms.right, ms.wheel = band(self.btn, 1) ~= 0, band(self.btn, 2) ~= 0, self.wheelAcc
        if self.btn ~= 0 or self.wheelAcc ~= 0 then self.touched = true end
        self.btn, self.wheelAcc = 0, 0
        self.host:frame(fdt)
        self.draw.polys = self.E:render()
        self.draw:layout()
        self.camPrev, self.camCur, self.camStep = self.camCur, self:camLocal(), step
    end
    local now = timer.realtime()
    if self.showRec and now - self.showAt >= PREVIEW_REST and U.left() > 0 then
        local rec, edit = self.showRec, self.showEdit
        self.showRec = nil
        if self.ctx.show then self.ctx.show(rec, edit) end
    elseif load < PREFETCH_LOAD and now - (self.prefetchAt or 0) >= PREFETCH_EVERY then
        self.prefetchAt = now
        if not (self.S.spareStep and self.S.spareStep()) then self:prefetch() end
    end
end
-- about PREFETCH_BYTES of the packages decoded ahead of the screens that open them
function M:prefetch() for _ in next, NOJIT do end if self.S.prefetch then self.S.prefetch(PREFETCH_BYTES) end end
function M:offscreen() for _ in next, NOJIT do end self.draw:offscreen() end
function M:drawHud() for _ in next, NOJIT do end self.scrW, self.scrH = render.getResolution(); self.draw:draw() end
-- the preview still waiting (the client applies it with the record when the menu closes)
function M:pendingPreview() for _ in next, NOJIT do end return self.showRec end

-- the FE camera on the car: the camera's view (car-centred W metres) placed in the world by the car's draw pose
-- {p (W), f, l, u} (nfsc_cl.lua poseOf). p is the model's origin, just above the road, not the physics body's centre.
-- the camera in the car's frame (eye, forward: W metres, the turntable applied) and its field of view, per FE frame
function M:camLocal() for _ in next, NOJIT do end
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
    local vs = trunc(cam.fov16 * 0.75 * self.ctx.phys.camera.exe.consts.PROJ_PLAYER * 0.5)    -- 0x71B780
    local t = CAM.sin16(vs) / CAM.cos16(vs)
    return { eye = rot(eye), fwd = rot(fwd), fov = 2 * math.atan(t * 4 / 3) * 180 / math.pi }
end
function M:view(pose, worldOf) for _ in next, NOJIT do end
    local C, Pv = self.camCur, self.camPrev
    if not C then return nil end
    local eye, fwd, fov = C.eye, C.fwd, C.fov
    if Pv then
        local k = U.clamp((self.acc or 0) / (self.camStep or 1), 0, 1)
        local function lerp3(p, q) for _ in next, NOJIT do end return { p[1] + (q[1] - p[1]) * k, p[2] + (q[2] - p[2]) * k, p[3] + (q[3] - p[3]) * k } end
        eye, fwd, fov = lerp3(Pv.eye, C.eye), lerp3(Pv.fwd, C.fwd), Pv.fov + (C.fov - Pv.fov) * k
    end
    local P, F, L, Up = pose.p, pose.f, pose.l, pose.u
    local function toWorld(v, isPoint) for _ in next, NOJIT do end
        local x, y, z = v[1], v[2], v[3]
        local w = { F[1] * x + L[1] * y + Up[1] * z, F[2] * x + L[2] * y + Up[2] * z, F[3] * x + L[3] * y + Up[3] * z }
        if isPoint then w = { w[1] + P[1], w[2] + P[2], w[3] + P[3] } end
        return w
    end
    local ew, fw = toWorld(eye, true), toWorld(fwd, false)
    return { origin = worldOf(ew), angles = Vector(fw[1], fw[2], fw[3]):getAngle(), fov = fov, drawviewer = false, znear = 3 }
end

function M:destroy() for _ in next, NOJIT do end
    if self.draw then self.draw:destroy() end
    if self.cursorOn then pcall(input.enableCursor, false); self.cursorOn = false end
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
-- entry 0 -> 0x7D2E60 -> ride +0x280), the ride height (record +0x468 -> ride +0x480), the performance pairs (the
-- vehicle rebuilt from 0x6CD770's attributes), the installed part of every slot (nfsc_parts.lua: body parts, rims,
-- decals, generic vinyl), paint entry 1 (the rim paint record) and the Autosculpt values (record +0xCC). The layered
-- vinyls are not drawn on the chip: the record keeps them and travels whole with the look.
-- The look needs no parts table, so every client applies it as it arrives (only the menu's user decodes the record).
function M.lookOf(rec, edit) for _ in next, NOJIT do end
    local e = rec:paint(0)
    local L = { tint = rec:installed(0x66) or -1, swatch = e.swatch or -1, group = e.group or -1, b4 = e.b4, b5 = e.b5,
        h468 = rec.extra.h468 or 0, pairs = {} }
    for t = 0, 6 do for _ in next, NOJIT do end L.pairs[t] = rec:perfPair(t) end
    -- the installed part of every slot 0..0x69 (nfsc_parts.lua: the body's parts)
    L.slots = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end L.slots[s] = rec:installed(s) end
    local e1 = rec:paint(1)
    L.paint1 = { swatch = e1.swatch or -1, group = e1.group or -1, b4 = e1.b4, b5 = e1.b5 }
    local v = rec:sculpt()
    L.sculpt = {}
    for r = 0, 20 do for _ in next, NOJIT do end local t = {}; for z = 0, 10 do for _ in next, NOJIT do end t[z] = v[r][z] end; L.sculpt[r] = t end
    -- the layered vinyls (record +2: the layer nodes, top first) and, for the menu's own preview, the edited layer
    -- (0x85EBE0's i: the compositor's LOWER path while a layer is edited)
    L.vinyl = rec:vinylSnapshot()
    L.edit = edit
    return L
end
-- 1178 bytes + the layers: i32 tint part, i32 swatch, i32 group, u8 b4, u8 b5, f32 ride height, 7 x (u8 level, u8 code),
-- 106 x u16 part per slot 0..0x69 (0xFFFF = none), paint entry 1 (i32 swatch, i32 group, u8 b4, u8 b5),
-- 21 x 11 f32 Autosculpt values; u8 layer count, per layer as M.encode writes it (37 bytes)
local NONE = 0xFFFF
function M.encodeLook(L) for _ in next, NOJIT do end
    local o = { i32(L.tint), i32(L.swatch), i32(L.group), u8(L.b4), u8(L.b5), fl(L.h468) }
    for t = 0, 6 do for _ in next, NOJIT do end o[#o + 1] = u8(L.pairs[t][1]); o[#o + 1] = u8(L.pairs[t][2]) end
    for s = 0, 0x69 do for _ in next, NOJIT do end local p = L.slots and L.slots[s]; o[#o + 1] = u16(p or NONE) end
    local e = L.paint1 or { swatch = -1, group = -1, b4 = 0, b5 = 0 }
    o[#o + 1] = i32(e.swatch); o[#o + 1] = i32(e.group); o[#o + 1] = u8(e.b4); o[#o + 1] = u8(e.b5)
    for r = 0, 20 do for _ in next, NOJIT do end for z = 0, 10 do for _ in next, NOJIT do end o[#o + 1] = fl(L.sculpt and L.sculpt[r][z] or 0) end end
    local V = L.vinyl or {}
    o[#o + 1] = u8(#V)
    for _, Ly in ipairs(V) do for _ in next, NOJIT do end
        o[#o + 1] = i32(Ly.part or -1); o[#o + 1] = u16(Ly.x); o[#o + 1] = u16(Ly.y)
        o[#o + 1] = u8(Ly.a); o[#o + 1] = u8(Ly.b); o[#o + 1] = u8(Ly.sx); o[#o + 1] = u8(Ly.sy); o[#o + 1] = u8(Ly.mirror)
        for _, c in ipairs(Ly.colours) do for _ in next, NOJIT do end o[#o + 1] = i32(c.part or -1); o[#o + 1] = u8(c.b1); o[#o + 1] = u8(c.b2) end
    end
    return table.concat(o)
end
function M.decodeLook(s) for _ in next, NOJIT do end
    local L = { tint = U.i32(s, 0), swatch = U.i32(s, 4), group = U.i32(s, 8), b4 = string.byte(s, 13), b5 = string.byte(s, 14),
        h468 = U.rf32(s, 14), pairs = {}, slots = {} }
    for t = 0, 6 do for _ in next, NOJIT do end L.pairs[t] = { string.byte(s, 19 + 2 * t), string.byte(s, 20 + 2 * t) } end
    for k = 0, 0x69 do for _ in next, NOJIT do end local p = U.u16(s, 32 + 2 * k); if p ~= NONE then L.slots[k] = p end end
    L.paint1 = { swatch = U.i32(s, 244), group = U.i32(s, 248), b4 = string.byte(s, 253), b5 = string.byte(s, 254) }
    L.sculpt = {}
    local o = 254
    for r = 0, 20 do for _ in next, NOJIT do end local t = {}; for z = 0, 10 do for _ in next, NOJIT do end t[z] = U.rf32(s, o); o = o + 4 end; L.sculpt[r] = t end
    L.vinyl = {}
    if #s > o then
        local nl = string.byte(s, o + 1); o = o + 1
        local function opt(v) for _ in next, NOJIT do end if v < 0 then return nil end return v end
        for k = 1, nl do for _ in next, NOJIT do end
            local Ly = { part = opt(U.i32(s, o)), x = U.i16(s, o + 4), y = U.i16(s, o + 6), a = string.byte(s, o + 9),
                b = string.byte(s, o + 10), sx = string.byte(s, o + 11), sy = string.byte(s, o + 12), mirror = string.byte(s, o + 13), colours = {} }
            o = o + 13
            for c = 1, 4 do for _ in next, NOJIT do end Ly.colours[c] = { part = opt(U.i32(s, o)), b1 = string.byte(s, o + 5), b2 = string.byte(s, o + 6) }; o = o + 6 end
            L.vinyl[k] = Ly
        end
    end
    return L
end
-- the look onto the body (body.json of the chip body): returns colours changed, ride height changed
function M.applyLook(body, L, custom) for _ in next, NOJIT do end
    local changed, recoloured = false, false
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
                if body.cri_materials["400"] ~= "ride+0x280" or not body.ride_paint then changed = true end   -- (another source: a rebuild)
                body.ride_paint = body.ride_paint or {}
                body.ride_paint.constants = custom.constants(r, body.lightmat_k)
                body.cri_materials["400"] = "ride+0x280"
                recoloured = true
            end
        end
    end
    local rideChanged = (body.ride480 or 0) ~= L.h468
    body.ride480 = L.h468
    return changed, rideChanged, recoloured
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
