--@name NFSC client
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The chip's client part (playbook Phase 3): every client loads the car's files, draws its own copy of the car and,
-- when it is the driver's, runs the physics.
--  - Physics on the driver's client only (server-side physics cost the server and jittered for watchers): the game's
--    fixed 1/60 step (0x761150) fed by its frame timer (0x6B4CB0) on the frame time, a snapshot every 2 steps.
--  - Everyone else draws the car about INTERP seconds behind the snapshots, through a proxy car: a Car of the same
--    data that is never stepped, whose fields the snapshots fill; the render state (nfsc_render.lua) and the car draw
--    (nfsc_draw.lua) read it as they read the driver's.
--  - The driver and riders see through the game's chase camera (nfsc_camera.lua) in calcview.
-- Frames: physics (x right, y up, z forward, metres) -> the game's W (x forward, y left, z up) = Source's axes;
-- world = origin + W * UNITS. The ground: Source's world by traces (DEVIATION from the game's 0x817090, CONFIG.GROUND).

return function(CONFIG) for _ in next, NOJIT do end
local U = require("nfsc_util.lua")
local NFSC = require("nfsc_chassis.lua")
local CAM = require("nfsc_camera.lua")
local R = require("nfsc_render.lua")
local DR = require("nfsc_draw.lua")
local Body = require("nfsc_body.lua")
local Parts = require("nfsc_parts.lua")
-- CPU (user 2026-12-06): what only the player at the wheel / the owner uses is loaded only on that client: the G menu
-- (menu + FE engine + screens, ~400 KB of Lua to compile) and the HUD. Everyone shares the small look module.
local Look = require("nfsc_look.lua")
local HudCl, Menu = nil, nil
local function hudMod() for _ in next, NOJIT do end if not HudCl then HudCl = require("nfsc_hudcl.lua") end return HudCl end
local function menuMod() for _ in next, NOJIT do end if not Menu then Menu = require("nfsc_menucl.lua") end return Menu end
local CUST = require("nfsc_custom.lua")
local Sound = require("nfsc_sound.lua")
local PERF = require("nfsc_perf.lua")
local Post = require("nfsc_post.lua")
local PX = require("nfsc_particles.lua")

local f32, trunc = U.f32, U.trunc
local sqrt, abs, floor, atan2, atan = math.sqrt, math.abs, math.floor, math.atan2, math.atan
local UNITS = CONFIG.UNITS
local RAD_DEG = 180 / math.pi
local INTERP = 0.083            -- seconds behind the newest snapshot that the watchers draw (playbook Phase 3)
local SNAP_EVERY = 2            -- sim steps per snapshot
local TRIES, TRY_AFTER = 3, 5   -- downloads (playbook 5.1)

local me = player()
local state = {
    car = nil, origin = nil, driver = nil, seats = {}, data = nil, dat = nil, phys = nil,
    sim = nil, timer = nil, proxy = nil, rend = nil, info = nil, body = nil, pivot = nil, cam = nil,
    snaps = {}, stepCount = 0, simTime = 0, failed = {}, fetching = {}, arrived = {}, jobs = {},
}

local function say(msg) for _ in next, NOJIT do end print("NFSC: " .. msg) end
if NFSC_MOCK then NFSC_MOCK.state = state end               -- the offline mock's scenarios (tools/sf_mock.py) only

-- ------------------------------------------------------------------ frames
local function toW(v) for _ in next, NOJIT do end return { v[3], -v[1], v[2] } end                -- physics -> W (0x484C10 / 0x46E340)
local function fromW(w) for _ in next, NOJIT do end return { -w[2], w[3], w[1] } end
local function worldOf(w) for _ in next, NOJIT do end local o = state.origin; return Vector(o[1] + w[1] * UNITS, o[2] + w[2] * UNITS, o[3] + w[3] * UNITS) end
-- Source's angles from axes: forward, left z, up z (MatrixAngles; playbook 5.10)
local function axesToAngle(fx, fy, fz, lz, uz) for _ in next, NOJIT do end
    return Angle(atan2(-fz, sqrt(fx * fx + fy * fy)) * RAD_DEG, atan2(fy, fx) * RAD_DEG, atan2(lz, uz) * RAD_DEG)
end

-- ------------------------------------------------------------------ the ground under a point (Source's world)
-- DEVIATION: the game queries its world collision (0x817090); the chip traces Source's world straight down (MASK_SOLID,
-- players and NPCs skipped: playbook Phase 8) and returns the hit plane as the physics reads it: n (physics frame) and
-- d = n . (hit - p), the signed height of the ground above p. Nothing under it: a plane far below.
local filterIdx = {}                                       -- entity indices from the server (the chip, the seats)
local function traceFilter(e) for _ in next, NOJIT do end
    if not e or not e:isValid() then return false end
    if filterIdx[e:entIndex()] then return false end
    if e:isPlayer() or e:isNPC() or e:isVehicle() then return false end
    return true
end
local TraceGround = {}
TraceGround.__index = TraceGround
function TraceGround:query(p) for _ in next, NOJIT do end
    if CONFIG.GROUND == "flat" then return { n = { 0, 1, 0 }, d = 0 - p[2] } end
    local w = toW(p)
    local from = worldOf({ w[1], w[2], w[3] + 1.0 })
    local to = worldOf({ w[1], w[2], w[3] - 6.0 })
    local tr = trace.line(from, to, traceFilter, MASK.SOLID)
    if not tr or not tr.Hit or tr.StartSolid then return { n = { 0, 1, 0 }, d = -100 } end
    local N = tr.HitNormal
    local n = fromW({ N[1], N[2], N[3] })
    local H = tr.HitPos
    local o = state.origin
    local hw = { (H[1] - o[1]) / UNITS, (H[2] - o[2]) / UNITS, (H[3] - o[3]) / UNITS }
    local hp = fromW(hw)
    return { n = n, d = n[1] * (hp[1] - p[1]) + n[2] * (hp[2] - p[2]) + n[3] * (hp[3] - p[3]) }
end
local ground = setmetatable({}, TraceGround)
-- W point -> ground height (W z), for the camera's 0x483440 clamp
local function groundW(posW) for _ in next, NOJIT do end
    if CONFIG.GROUND == "flat" then return 0 end
    local tr = trace.line(worldOf({ posW[1], posW[2], posW[3] + 1 }), worldOf({ posW[1], posW[2], posW[3] - 50 }), traceFilter, MASK.SOLID)
    if not tr or not tr.Hit then return -1000 end
    return (tr.HitPos[3] - state.origin[3]) / UNITS
end

-- ------------------------------------------------------------------ downloads and local files (playbook 5.1)
-- The chip owner reads data/sf_filedata/nfsc/<file>; everyone else downloads CONFIG.BASE .. <file> through the scheduler
-- (nfsc_dl.lua: packed chunks, every http slot busy, a temp-file cache; user 2026-12-06).
local DL = require("nfsc_dl.lua")
local dl = DL.new({ base = CONFIG.BASE, store = state.arrived, cache = function() for _ in next, NOJIT do end return me ~= owner() and hasPermission("file.writeTemp") end, say = say,
    mayBig = U.mayBig, big = U.big, tries = TRIES, retryAfter = TRY_AFTER,
    busy = function() for _ in next, NOJIT do end return state.snd ~= nil and (state.snd.pending or 0) > 0 end })
state.dl = dl
local DATA_DIR = (string.match(CONFIG.BASE, "/([^/]+)/$") or "") .. "/"   -- "data/" for .../nfsc/data/
if DATA_DIR == "/" then DATA_DIR = "" end
local function localFile(file_) for _ in next, NOJIT do end
    if me == owner() then
        -- data/sf_filedata/nfsc/<BASE's folder>/<file> (tools/sf_build.py --data), so a code version reads its own data;
        -- an unversioned copy in nfsc/ still works (this code reads every older layout)
        return file.read("nfsc/" .. DATA_DIR .. file_) or file.read("nfsc/" .. file_)
    end
end
-- file_ -> its bytes, nil while it downloads; an error once it failed
local function want(file_) for _ in next, NOJIT do end
    local got = state.arrived[file_]
    if got then return got end
    local s = localFile(file_)
    if s then state.arrived[file_] = s; return s end
    if dl:get(file_, 0) == false then error(file_ .. " didn't load (put it in data/sf_filedata/nfsc/" .. DATA_DIR .. " or check CONFIG.BASE)") end
    return nil
end
-- start downloading a file nothing needs yet (prio 1: this car's set, 2: background)
local function prefetch(file_, prio) for _ in next, NOJIT do end
    if state.arrived[file_] or dl.ent[file_] or dl.failed[file_] or localFile(file_) then return end
    dl:get(file_, prio)
end

-- ------------------------------------------------------------------ snapshots
-- 78 bytes: sim time f32, position 3 x f32 (physics, metres), orientation quaternion 4 x int16 (/32767), velocity
-- 3 x int16 (/100 m/s), per wheel comp int16 (/50000 m), wheel speed int16 (/50 rad/s), lateral speed int16
-- (/500 m/s), slip int16 (/200 m/s); Ackermann angles 2 x int16 (/10000 rad); display rpm u16; throttle, boost
-- (+1)/2, nitrous multiplier - 1, nitrous on, nitrous amount, brake, handbrake as u8 (/255); steer s8 (/127); gear
-- u8; grounded wheels u8.
local function q16(x, k) for _ in next, NOJIT do end local v = floor(x * k + 0.5); if v > 32767 then v = 32767 elseif v < -32767 then v = -32767 end return v end
local function q8(x) for _ in next, NOJIT do end local v = floor(x * 255 + 0.5); if v > 255 then v = 255 elseif v < 0 then v = 0 end return v end
local function writeSnap(c, t) for _ in next, NOJIT do end
    local b, e = c.body, c.engine
    net.writeFloat(t)
    net.writeFloat(b.pos[1]); net.writeFloat(b.pos[2]); net.writeFloat(b.pos[3])
    for i = 1, 4 do for _ in next, NOJIT do end net.writeInt(q16(b.q[i], 32767), 16) end
    for i = 1, 3 do for _ in next, NOJIT do end net.writeInt(q16(b.vel[i], 100), 16) end
    for i = 1, 4 do for _ in next, NOJIT do end
        local w = c.wheels[i]
        net.writeInt(q16(w.comp, 50000), 16); net.writeInt(q16(c:wSpeed(i - 1), 50), 16)
        net.writeInt(q16(w.vLat, 500), 16); net.writeInt(q16(w.slip, 200), 16)
    end
    net.writeInt(q16(c.ackL or 0, 10000), 16); net.writeInt(q16(c.ackR or 0, 10000), 16)
    net.writeUInt(U.clamp(floor(e.rpmDisp + 0.5), 0, 65535), 16)
    net.writeUInt(q8(e.throttle), 8); net.writeUInt(q8((e.boost + 1) * 0.5), 8); net.writeUInt(q8(e.nosMult - 1), 8)
    net.writeUInt(q8(e.nosOn), 8); net.writeUInt(q8(e.nosAmount), 8)
    net.writeUInt(q8(c.inp.brake), 8); net.writeUInt(q8(c.inp.handbrake), 8)
    net.writeInt(U.clamp(floor(c.inp.steer * 127 + 0.5), -127, 127), 8)
    net.writeUInt(e.gear, 8); net.writeUInt(c.wasGrounded, 8)
end
local SNAP_BYTES = 78
local function readSnap() for _ in next, NOJIT do end
    local s = { t = net.readFloat(), pos = { net.readFloat(), net.readFloat(), net.readFloat() }, q = {}, vel = {}, w = {} }
    for i = 1, 4 do for _ in next, NOJIT do end s.q[i] = net.readInt(16) / 32767 end
    for i = 1, 3 do for _ in next, NOJIT do end s.vel[i] = net.readInt(16) / 100 end
    for i = 1, 4 do for _ in next, NOJIT do end s.w[i] = { comp = net.readInt(16) / 50000, spin = net.readInt(16) / 50, vLat = net.readInt(16) / 500, slip = net.readInt(16) / 200 } end
    s.ackL, s.ackR = net.readInt(16) / 10000, net.readInt(16) / 10000
    s.rpm = net.readUInt(16)
    s.throttle = net.readUInt(8) / 255; s.boost = net.readUInt(8) / 255 * 2 - 1; s.nosMult = net.readUInt(8) / 255 + 1
    s.nosOn = net.readUInt(8) / 255; s.nosAmount = net.readUInt(8) / 255
    s.brake = net.readUInt(8) / 255; s.handbrake = net.readUInt(8) / 255; s.steer = net.readInt(8) / 127
    s.gear = net.readUInt(8); s.grounded = net.readUInt(8)
    return s
end

-- the proxy car takes a snapshot pair's blend (a, b, t in [0, 1])
local function lerp(a, b, t) for _ in next, NOJIT do end return a + (b - a) * t end
local function applySnap(c, a, b, t) for _ in next, NOJIT do end
    local B = c.body
    B.pos = { lerp(a.pos[1], b.pos[1], t), lerp(a.pos[2], b.pos[2], t), lerp(a.pos[3], b.pos[3], t) }
    -- nlerp of the quaternions (the shorter way round)
    local d = a.q[1] * b.q[1] + a.q[2] * b.q[2] + a.q[3] * b.q[3] + a.q[4] * b.q[4]
    local sg = d < 0 and -1 or 1
    local q = {}
    for i = 1, 4 do for _ in next, NOJIT do end q[i] = lerp(a.q[i], sg * b.q[i], t) end
    local n = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
    for i = 1, 4 do for _ in next, NOJIT do end q[i] = q[i] / n end
    B.q = q
    B.M = NFSC.quatToRows(q)
    B.vel = { lerp(a.vel[1], b.vel[1], t), lerp(a.vel[2], b.vel[2], t), lerp(a.vel[3], b.vel[3], t) }
    for i = 1, 4 do for _ in next, NOJIT do end
        local W, wa, wb = c.wheels[i], a.w[i], b.w[i]
        W.comp = lerp(wa.comp, wb.comp, t)
        -- wSpeed (vf50) returns w for a wheel that isn't locked and isn't in full traction
        W.w = lerp(wa.spin, wb.spin, t); W.locked = false; W.traction = 0
        W.vLat = lerp(wa.vLat, wb.vLat, t); W.slip = lerp(wa.slip, wb.slip, t)
    end
    c.ackL, c.ackR = lerp(a.ackL, b.ackL, t), lerp(a.ackR, b.ackR, t)
    local e = c.engine
    e.rpmDisp = lerp(a.rpm, b.rpm, t); e.throttle = lerp(a.throttle, b.throttle, t)
    e.boost = lerp(a.boost, b.boost, t); e.nosMult = lerp(a.nosMult, b.nosMult, t)
    e.nosOn = t < 0.5 and a.nosOn or b.nosOn; e.nosAmount = lerp(a.nosAmount, b.nosAmount, t)
    e.gear = t < 0.5 and a.gear or b.gear
    c.inp.brake = lerp(a.brake, b.brake, t); c.inp.handbrake = lerp(a.handbrake, b.handbrake, t); c.inp.steer = lerp(a.steer, b.steer, t)
    c.wasGrounded = t < 0.5 and a.grounded or b.grounded
    -- PVehicle +0x130 / +0x124 (0x6C0A60) for the camera: from the velocity as the game computes them
    local vb = { B.vel[1] * B.M[1][1] + B.vel[2] * B.M[1][2] + B.vel[3] * B.M[1][3], 0, B.vel[1] * B.M[3][1] + B.vel[2] * B.M[3][2] + B.vel[3] * B.M[3][3] }
    c.pvSlip = NFSC.angTurns(vb[1], abs(vb[3]))
    c.pvSpeed = sqrt(B.vel[1] * B.vel[1] + B.vel[2] * B.vel[2] + B.vel[3] * B.vel[3])
end

local function keepSnap(s) for _ in next, NOJIT do end
    local L = state.snaps
    if #L > 0 and s.t <= L[#L].t then return end           -- late or repeated (unreliable sends)
    L[#L + 1] = s
    while #L > 16 do for _ in next, NOJIT do end table.remove(L, 1) end
end
net.receive("nfsc_snap", function() for _ in next, NOJIT do end
    local s = readSnap()
    s.at = timer.realtime()
    keepSnap(s)
end)

-- ------------------------------------------------------------------ setup and who drives
-- the car (name, generation: the server counts each car change; a new generation is loaded even for the same name, as
-- the page's load() takes a fresh car)
net.receive("nfsc_setup", function() for _ in next, NOJIT do end
    local name, gen = net.readString(), net.readUInt(16)
    if state.car == nil then state.car, state.gen = name, gen end
    state.wantCar, state.wantGen = name, gen
    local o = net.readVector()
    state.origin = { o[1], o[2], o[3] }
    filterIdx = {}
    for _ = 1, net.readUInt(8) do for _ in next, NOJIT do end filterIdx[net.readUInt(16)] = true end
end)
net.receive("nfsc_driver", function() for _ in next, NOJIT do end
    state.driver = net.readBool() and net.readEntity() or nil
    state.controller = net.readBool() and net.readEntity() or nil
    state.seats = {}
    for _ = 1, net.readUInt(8) do for _ in next, NOJIT do end local i = net.readUInt(16); state.seats[#state.seats + 1] = i; filterIdx[i] = true end
    local id = net.readString()
    state.takerId = id ~= "" and id or nil
    -- just taken by this client (Take Ownership): think puts its saved setup on (perhaps its saved car first)
    if state.claiming and state.takerId then
        state.claiming = nil
        if state.takerId == me:getSteamID() then
            state.restoreClaim = true
            say("this car is yours: your setup saves to your computer and loads on this chip (G to customize)")
        end
    end
end)
local function riding() for _ in next, NOJIT do end
    local v = me:inVehicle() and me:getVehicle()
    if not v or not v:isValid() then return false end
    local i = v:entIndex()
    for _, s in ipairs(state.seats) do for _ in next, NOJIT do end if s == i then return true end end
    return false
end
local function driving() for _ in next, NOJIT do end return state.driver == me and riding() end
-- this client runs the physics: it drives, or drove last and nobody else drives since
local function controlling() for _ in next, NOJIT do end return state.controller == me end

-- ------------------------------------------------------------------ the car's objects
local function makeCar() for _ in next, NOJIT do end
    local data = state.phys
    state.timer = NFSC.FrameTimer.new(data.exe.consts)
    state.proxy = NFSC.Car.new(data, { ground = ground })
    state.rend = R.CarRender.new(data, state.proxy)
    state.rend.lite = true                                   -- watchers / passengers: place and wheels only
    state.info = DR.CarDrawInfo.new(state.body.body, data, { game = 6, allZones = CONFIG.ALL_WHEELS, fixedLod = true,
        ec = DR.ecRender(state.body.body, state.body.head.ec) })
    state.pivot = holograms.create(worldOf({ 0, 0, 0 }), Angle(), "models/hunter/blocks/cube025x025x025.mdl")
    state.pivot:setNoDraw(true)
end
local function drawInfo() for _ in next, NOJIT do end return DR.CarDrawInfo.new(state.body.body, state.phys, { game = 6, allZones = CONFIG.ALL_WHEELS, fixedLod = true,
        ec = DR.ecRender(state.body.body, state.body.head.ec) }) end

-- ------------------------------------------------------------------ lights (N; user 2026-12-07)
-- state.lightMode: a car cycles lights -> off; a police car lights -> lights + lightbar and siren -> lightbar and
-- siren -> off. Lightbar = the game's flash bits 0x1000 / 0x2000 / 0x4000 (nfsc_post.lua intensity).
local function isCop() for _ in next, NOJIT do end local n = string.lower(state.car or ""); return string.find(n, "^cop") ~= nil or string.find(n, "^player_cop") ~= nil end
local function lightModes() for _ in next, NOJIT do end return isCop() and 4 or 2 end
local function headOn() for _ in next, NOJIT do end local m = state.lightMode or 0; return m == 0 or (m == 1 and isCop()) end
local function barOn() for _ in next, NOJIT do end local m = state.lightMode or 0; return isCop() and (m == 1 or m == 2) end
net.receive("nfsc_lights", function() for _ in next, NOJIT do end state.lightMode = net.readUInt(8) end)

-- ------------------------------------------------------------------ sound (nfsc_sound.lua)
-- every client hears the car it draws: the driver and riders in 2D through the chase camera, everyone else in 3D at
-- the car within the fade distance. It needs bass (files and 2D: the HUD connection); without it the car is silent.
local function soundOK() for _ in next, NOJIT do end
    return hasPermission("bass.loadFile") and hasPermission("file.writeTemp")
end
state.snd = Sound.new({ want = function(f) for _ in next, NOJIT do end local ok, s = pcall(want, f); if ok then return s end return nil end, say = say,
    forget = function(f) for _ in next, NOJIT do end state.arrived[f] = nil end })
-- flares and vignette (nfsc_post.lua): materials only (PORT_EXCEPTIONS 21 / 30)
state.post = Post.new({ want = function(f) for _ in next, NOJIT do end local ok, s = pcall(want, f); if ok then return s end return nil end, units = UNITS })
local function levelsOf() for _ in next, NOJIT do end
    local up = state.stockPhys.upgrades
    if not up or not state.pairs then local z = {}; for i = 0, 6 do for _ in next, NOJIT do end z[i] = 0 end; return z end
    -- cached per pairs table (asked every frame by the sound and particle code; it changes only with a new setup)
    local c = state.levelsCache
    if c and c.up == up and c.pairs == state.pairs then return c.lv end
    local lv = PERF.installedLevels(up, state.pairs)
    state.levelsCache = { up = up, pairs = state.pairs, lv = lv }
    return lv
end
-- car particle effects (nfsc_particles.lua, SPEC 29; materials only, PORT_EXCEPTIONS 21): post/fx.json and its three
-- images (tools/export_chip_fx.py); one ParticleSystem per car, attached to both render states (driver / watcher)
local D3D2BLEND = { [1] = "ZERO", [2] = "ONE", [3] = "SRC_COLOR", [4] = "ONE_MINUS_SRC_COLOR", [5] = "SRC_ALPHA",
    [6] = "ONE_MINUS_SRC_ALPHA", [7] = "DST_ALPHA", [8] = "ONE_MINUS_DST_ALPHA", [9] = "DST_COLOR", [10] = "ONE_MINUS_DST_COLOR" }
state.fx = { mats = {} }
-- metallic-flake normal maps (tools/export_chip_flakes.py, one per strength level: paint/flakes<k>.png, the sparse
-- set, for FLAKE_STYLE "sparkle"; paint/flake<k>.png, the game's dense set, for "game"), one a frame;
-- the body takes each as it arrives (Body:refreshFlakes). "mips noclamp", no "smooth": tiled, point-sampled as the
-- game's VOLUMEMAP sampler, the mips flattening the flakes with distance
local FLAKE_LEVELS = 7
local FLAKE_FILE = CONFIG.FLAKE_STYLE == "game" and "paint/flake" or "paint/flakes"
state.flake = { tex = {} }
local function flakeTex(k) for _ in next, NOJIT do end return state.flake.tex[k] end
local function flakeLoad() for _ in next, NOJIT do end
    local F = state.flake
    if F.ready or (CONFIG.FLAKE or 0) <= 0 then return end
    for k = 0, FLAKE_LEVELS - 1 do for _ in next, NOJIT do end
        if not F.tex[k] then
            local ok, b = pcall(want, FLAKE_FILE .. k .. ".png")
            if not ok then F.ready = true; say("flake maps: " .. tostring(b)); return end   -- (flat paint, as before)
            if not b then return end
            local name = "nfsc_" .. string.match(FLAKE_FILE, "[^/]+$") .. k .. ".png"
            local path = file.existsTemp(name) or file.writeTemp(name, b)
            F.tex[k] = material.createFromImage(path, "mips noclamp"):getTexture("$basetexture")
            if state.body then state.body:refreshFlakes() end
            return
        end
    end
    F.ready = true
end
local function fxLoad() for _ in next, NOJIT do end
    local F = state.fx
    if F.ready then return true end
    local function get(f) for _ in next, NOJIT do end local ok, s = pcall(want, f); if ok then return s end return nil end
    if not F.data then
        local s = get("post/fx.json"); if not s then return false end
        F.data = json.decode(s, true); return false
    end
    for _, k in ipairs({ "fx.png", "fx_trail.png", "fx_trail3.png" }) do for _ in next, NOJIT do end
        if not F.mats[k] then
            local b = get("post/" .. k); if not b then return false end
            local path = file.existsTemp("nfsc_" .. k) or file.writeTemp("nfsc_" .. k, b)   -- both give the temp path
            F.mats[k] = material.createFromImage(path, "smooth nocull")
            return false
        end
    end
    F.blend = {}
    for k, w in pairs(F.data.trails) do for _ in next, NOJIT do end
        F.blend[k] = { BLEND[D3D2BLEND[bit.band(bit.rshift(w, 4), 0xF)] or "ONE"], BLEND[D3D2BLEND[bit.band(bit.rshift(w, 8), 0xF)] or "ZERO"] }
    end
    F.ready = true
    return true
end
-- fxAttach (index.html): the node lists from the draw info's exhaust markers; again for a new draw info
local function fxAttach() for _ in next, NOJIT do end
    local F = state.fx
    if not F.ready or not state.info or not state.phys then return end
    if not F.P then
        local keys = F.data.ecar[state.phys.ecar.collection]
        if not keys then F.off = true; return end
        F.P, F.keys = PX.ParticleSystem(F.data), keys
    end
    if F.off then return end
    local lv = levelsOf()
    local T
    for _, t in ipairs(state.stockPhys.upgrades and state.stockPhys.upgrades.types or {}) do for _ in next, NOJIT do end if t.type == 4 then T = t end end
    for _, rd in ipairs({ state.rend, state.rendDriver }) do for _ in next, NOJIT do end
        if rd and rd.fxInfo ~= state.info then
            rd:attachEffects(F.P, F.keys, state.info, { level = lv[4] or 0, max = T and T.max or 0 }, PX)
            rd.fxInfo = state.info
        end
    end
end
-- Starfall's errors are tables (SFError: message, traceback)
local function errText(e) for _ in next, NOJIT do end
    if type(e) == "table" then return tostring(e.message or e[1]) .. (e.traceback and ("\n" .. tostring(e.traceback)) or "") end
    return tostring(e)
end
-- 0x75B210 before the conns (0x75B2E0); a failure turns the effects off (they are not worth the chip)
local function fxUpdate(rd, dt) for _ in next, NOJIT do end
    local F = state.fx
    if F.off or not F.P or rd.particles ~= F.P then return end
    local ok, err = pcall(F.P.update, F.P, dt)
    if not ok then F.off = true; rd.particles = nil; say("particle effects stopped (update): " .. errText(err)) end
    if NFSC_MOCK and ok then state.fxMax = math.max(state.fxMax or 0, F.P:count()) end
end
local function soundTick(c, rend, cam, dt) for _ in next, NOJIT do end
    if not soundOK() then return end
    local snd = state.snd
    local M = rend.block.M
    local wp = worldOf({ M[13], M[14], M[15] })
    -- CPU (user 2026-12-06): a car out of earshot of a client that isn't in it builds no sound driver and fetches no sound
    -- files; one already built is silenced
    if not riding() and eyePos():getDistance(wp) >= 2500 then
        if snd.drv then snd:frame(dt, rend.wb, nil, wp, false) end
        return
    end
    if not snd:setCar(state.car, state.stockPhys, c, levelsOf(), state.phys.attrs) then return end
    local view
    if riding() and cam then
        view = cam:pose()
        view.V = cam.viewM; view.camDt = dt
    end
    local on = riding() or eyePos():getDistance(wp) < 2500
    snd.siren = barOn()
    snd:frame(dt, rend.wb, view, wp, on)
end

-- ------------------------------------------------------------------ the G menu (nfsc_menucl.lua)
-- The customize record's look on this client's car: colours (the body rebuilt), ride height (a new draw info), and
-- (not for a preview) the performance pairs: the car data from 0x6CD770's attributes (NFSC.applyPerformance on the stock
-- data), the proxy / render state / draw info made anew and the controller's sim restarted from its last snapshot.
local function applyLookA(L) for _ in next, NOJIT do end
    local changed, rideChanged, recoloured = Look.applyLook(state.body.body, L, CUST)
    if recoloured and not changed and not state.body:recolour() then changed = true end   -- paint only: repaint, no rebuild
    if changed then state.body:invalidate(); state.bodyWork = true
    elseif recoloured then state.bodyWork = true end
    if rideChanged then state.info = drawInfo(); state.bodyWork = true end
    if L.slots and state.parts then state.parts:set(L) end               -- parts, rims, decals, Autosculpt (as their files arrive)
end
-- the performance rebuild in three steps (each a job of its own when queued, so no frame pays for all of it)
local function perfSteps(L) for _ in next, NOJIT do end
    if not state.physStale and Look.samePairs(L.pairs, state.pairs) then return {} end
    local phys
    return {
        function() for _ in next, NOJIT do end
            local ok, r = pcall(NFSC.applyPerformance, state.stockPhys, L.pairs)
            if not ok then say("the game refuses this setup: " .. tostring(r)); phys = nil; state.physStale = false; return end
            phys = r
        end,
        function() for _ in next, NOJIT do end if phys then state.pairs = L.pairs; state.physStale = false; state.phys = phys; state.proxy = NFSC.Car.new(phys, { ground = ground }) end end,
        function() for _ in next, NOJIT do end
            if not phys then return end
            state.rend = R.CarRender.new(phys, state.proxy)
            state.rend.lite = true
            state.info = drawInfo(); state.bodyWork = true
            state.rcam, state.rsim, state.sim = nil, nil, nil
        end,
    }
end
local function applyLook(L, preview) for _ in next, NOJIT do end
    applyLookA(L)
    if preview then return end
    for _, f in ipairs(perfSteps(L)) do for _ in next, NOJIT do end f() end
end
-- CHIP DEVIATION (cost, PORT_EXCEPTIONS 28): a look that arrives with the car (saved setup, another player's record,
-- the menu's close) goes through the jobs, one small step a frame, each only when the car is built and the CPU has room
local function needsSim() for _ in next, NOJIT do end return controlling() or driving() or (state.takerId ~= nil and state.takerId == me:getSteamID()) end
local function queueLook(L) for _ in next, NOJIT do end
    local q = state.jobs
    q[#q + 1] = function() for _ in next, NOJIT do end applyLookA(L) end
    if needsSim() then
        for _, f in ipairs(perfSteps(L)) do for _ in next, NOJIT do end q[#q + 1] = f end
    else
        -- CPU (user 2026-12-06): a client that only watches the car never runs its physics, so it skips the performance
        -- rebuild (applyPerformance, a new proxy / render state); it keeps the pairs for the sound and particle levels and
        -- does the rebuild if it ever takes the controller's place (think: physStale)
        q[#q + 1] = function() for _ in next, NOJIT do end state.pairs = L.pairs; state.physStale = true; state.wantL = L end
    end
end
-- ------------------------------------------------------------------ the owner's saved setups
-- Whoever takes the car (Take Ownership at their first G; nfsc_sv.lua nfsc_claim) has their setups kept on their own
-- machine, one file for all cars: data/sf_filedata/nfsc_save.dat where this chip may write files (its owner, or a player
-- who allowed Write files), else Starfall's temp folder kept for this chip's owner (file.writeTemp: allowed for anyone).
-- Cost: the menu's record is encoded only after keys were used in it, at most every SAVE_EVERY s while the CPU allows,
-- and written only when it changed (and at the close). A car of the owner's loading gets its saved setup through the
-- jobs (one step a frame, as a menu close), so a setup with every part chosen costs what closing the menu on it costs.
-- File: "NFSCSV1", u8 n + the last car, u8 count, per car: u8 n + name, u16 n + look (Menu.encodeLook), u16 n + record
-- (Menu.encode).
local SAVE_FILE, SAVE_MAGIC = "nfsc_save.dat", "NFSCSV1"
local SAVE_EVERY, SAVE_LOAD = 2, 0.6
local function owning() for _ in next, NOJIT do end return state.takerId ~= nil and state.takerId == me:getSteamID() end
local function readSave() for _ in next, NOJIT do end
    local s
    if hasPermission("file.read", SAVE_FILE) then local ok, r = pcall(file.read, SAVE_FILE); if ok then s = r end end
    if type(s) ~= "string" then local ok, r = pcall(file.readTemp, SAVE_FILE); if ok then s = r end end
    local out = { recs = {} }
    if type(s) ~= "string" or string.sub(s, 1, #SAVE_MAGIC) ~= SAVE_MAGIC then return out end
    local pos = #SAVE_MAGIC
    local function str(wide) for _ in next, NOJIT do end
        local n
        if wide then n = U.u16(s, pos); pos = pos + 2 else n = U.u8(s, pos); pos = pos + 1 end
        local v = string.sub(s, pos + 1, pos + n)
        if #v ~= n then error("short") end
        pos = pos + n
        return v
    end
    pcall(function() for _ in next, NOJIT do end                                       -- a damaged file: what came before the damage
        out.car = str(false)
        local count = U.u8(s, pos); pos = pos + 1
        for _ = 1, count do for _ in next, NOJIT do end local name = str(false); out.recs[name] = { look = str(true), blob = str(true) } end
    end)
    return out
end
local function saveOf() for _ in next, NOJIT do end state.save = state.save or readSave(); return state.save end
local function writeSave() for _ in next, NOJIT do end
    local sv = saveOf()
    local function str(v, wide) for _ in next, NOJIT do end return (wide and string.char(#v % 256, math.floor(#v / 256)) or string.char(#v)) .. v end
    local o, n = { SAVE_MAGIC, str(sv.car or "") }, 0
    for name, e in pairs(sv.recs) do for _ in next, NOJIT do end
        if n < 255 and #name < 256 and #e.look < 65536 and #e.blob < 65536 then
            n = n + 1
            o[#o + 1] = str(name) .. str(e.look, true) .. str(e.blob, true)
        end
    end
    table.insert(o, 3, string.char(n))
    local data = table.concat(o)
    local ok = hasPermission("file.write", SAVE_FILE) and pcall(file.write, SAVE_FILE, data)
    if not ok then ok = pcall(file.writeTemp, SAVE_FILE, data) end
    if not ok and not state.saveSaid then say("your setup didn't save: allow Write files (or temp files) for this chip"); state.saveSaid = true end
end
-- the record (Menu.encode) and its look for this car, written when it changed
local function saveSetup(blob, look) for _ in next, NOJIT do end
    if not owning() then return end
    local sv = saveOf()
    local e = sv.recs[state.car]
    if e and e.blob == blob and sv.car == state.car then return end
    sv.recs[state.car] = { look = look, blob = blob }
    sv.car = state.car
    writeSave()
end
local function saveRecord(rec) for _ in next, NOJIT do end
    if not rec or not owning() then return end
    local blob = menuMod().encode(rec)
    local e = saveOf().recs[state.car]
    if e and e.blob == blob then return end
    saveSetup(blob, Look.encodeLook(menuMod().lookOf(rec)))
end
local function sendRec(look, blob) for _ in next, NOJIT do end
    net.start("nfsc_rec")
    net.writeUInt(#look, 16)
    net.writeData(look, #look)
    net.writeUInt(#blob, 16)
    net.writeData(blob, #blob)
    net.send()
end
-- the owner's car loaded (or just taken): its saved setup on, as a menu close puts a record on, and sent to everyone
local function restoreSetup() for _ in next, NOJIT do end
    local sv = saveOf()
    if sv.car ~= state.car then sv.car = state.car; writeSave() end
    local e = sv.recs[state.car]
    if not e then return end
    local ok, L = pcall(Look.decodeLook, e.look)
    if not ok or not L then return end
    state.recBlob, state.record = e.blob, nil
    local q = state.jobs
    queueLook(L)
    q[#q + 1] = function() for _ in next, NOJIT do end sendRec(e.look, e.blob) end
end
-- CHIP DEVIATION (cost): closing the menu applies its record over the next frames, one part a frame (the look, the
-- performance rebuild, the record sent), instead of all in the frame the key was pressed
local function closeMenu() for _ in next, NOJIT do end
    local m = state.menu
    if not m then return end
    state.menu = nil
    pcall(m.destroy, m)
    -- the car list's choice (CAR SELECT, PORT_EXCEPTIONS 24; index.html toggleMenu): the server switches every client
    -- to that car (nfsc_car -> nfsc_setup), then this client opens the menu again without the intro sound. The record
    -- is not applied: the new car starts from its stock record, as the page's load() does.
    local pick = m.chooseCar
    local name = pick ~= nil and state.carList and state.carList[pick + 1]
    if name then
        saveRecord(state.menuCtx and state.menuCtx.record)      -- this car's setup kept before the switch
        net.start("nfsc_car")
        net.writeString(name)
        net.send()
        state.reopenAt = timer.realtime()
        return
    end
    local rec = state.menuCtx and state.menuCtx.record
    if not rec then return end
    state.record = rec
    local L = menuMod().lookOf(rec)
    local q = state.jobs
    queueLook(L)
    q[#q + 1] = function() for _ in next, NOJIT do end
        -- everyone else: the look at once, the whole record kept for when they open the menu (and the owner's saved)
        local blob, look = menuMod().encode(rec), Look.encodeLook(L)
        sendRec(look, blob)
        saveSetup(blob, look)
    end
end
-- the jobs: one a frame while the CPU allows, at least one every JOB_WAIT s
local RAM_LOAD, RAM_WAIT = 0.7, 15                         -- the car loads below this share of the RAM limit, or after this many s
local RAM_STALL = 6                                        -- s without a 1% fall while nudging: what is left is live, load
local JOB_WAIT = 0.5
local JOB_STARVE = 5                                       -- s: a job that never got room goes ahead only with headroom
local function carBusy() for _ in next, NOJIT do end
    local b, p = state.body, state.parts
    return not b or not b.settled or (p and (p.pending or p.vjob)) or false
end
local function runJobs(load) for _ in next, NOJIT do end
    local q = state.jobs
    if #q == 0 then state.jobSince = nil; return end
    local now = timer.realtime()
    state.jobSince = state.jobSince or now                 -- when the job at the head started to wait
    local starved = now - state.jobSince >= JOB_STARVE
    -- the car's own build comes first; a look job is a rebuild on top of it
    if carBusy() and not starved then return end
    if U.left() <= 0 and not starved then return end
    if not U.mayBig("job", 1) then return end
    state.jobSince = now
    local f = table.remove(q, 1)
    U.big("job", 1, f)
end
-- the car list (cars.json: [export name, shown name] of the cars with chip data, tools/sf_build.py); without it the
-- menu has no CAR SELECT. state.carList = the export names, state.carLabels = the shown ones. nil while it downloads
local function carListReady() for _ in next, NOJIT do end
    if state.carList == nil then
        local okc, cj = pcall(want, "cars.json")
        if okc and cj == nil then return nil end
        local okd, list = pcall(json.decode, okc and cj or "", true)
        state.carList = false
        if okd and type(list) == "table" and #list > 0 then
            local ids, labels = {}, {}
            for i, c in ipairs(list) do for _ in next, NOJIT do end ids[i], labels[i] = c[1], c[2] end
            state.carList, state.carLabels = ids, labels
        end
        state.arrived["cars.json"] = nil
    end
    return state.carList
end
-- G: the menu.dat download, then its tables decoded one step a frame (Menu.loader), then the menu
local LOAD_STEP_LOAD = 0.8
local function openMenu(load) for _ in next, NOJIT do end
    local ok, dat = pcall(want, "menu.dat")
    if not ok then say(tostring(dat)); state.menuWanted = false; return end
    if not dat then
        state.menuWanted = true; return
    end
    if carListReady() == nil then state.menuWanted = true; return end
    state.menuLoader = state.menuLoader or menuMod().loader(dat)
    local now = timer.realtime()
    if (load or 0) > LOAD_STEP_LOAD and now - (state.loadStepAt or 0) < JOB_WAIT then state.menuWanted = true; return end
    state.loadStepAt = now
    local okl, ready = pcall(state.menuLoader.step)
    if not okl then say("customize menu stopped: " .. tostring(ready)); state.menuWanted, state.menuLoader = false, nil; return end
    if not ready then state.menuWanted = true; return end
    state.menuWanted, state.menuLoader, state.menuSaid = false, nil, false
    if #state.jobs > 0 then while #state.jobs > 0 do for _ in next, NOJIT do end table.remove(state.jobs, 1)() end end   -- the last closing first
    if not state.record and state.recBlob then
        local S = menuMod().sharedOf(dat)
        local okr, r = pcall(menuMod().decode, state.recBlob, S.db, state.body.body.cartype)   -- (a saved one may be older)
        state.record = okr and r or nil
    end
    -- the FE's Autosculpt screens read the car's sculpt state: the car's part tables first (nfsc_parts.lua meta)
    if state.parts and (state.parts:meta() == nil or state.parts:vinylMeta() == nil) then state.menuWanted = true; return end
    local VM = state.parts and state.parts:vinylMeta()
    local ctx = { dat = dat, body = state.body.body, phys = state.stockPhys, carName = state.car, record = state.record,
        show = function(rec, edit) for _ in next, NOJIT do end applyLook(menuMod().lookOf(rec, edit), true) end,
        sculptState = function() for _ in next, NOJIT do end return state.parts and state.parts:sculptState() end,
        previewBusy = function() for _ in next, NOJIT do end return state.bodyWork or (state.parts and (state.parts.pending or state.parts.vjob)) and true or false end,
        presetLayers = VM and VM.preset_layers or nil,
        feSounds = soundOK() and state.snd:feMap() or nil, onSound = function(i) for _ in next, NOJIT do end if soundOK() then state.snd:feSound(i) end end }
    if state.carList then
        local cur = -1
        for i, n in ipairs(state.carList) do for _ in next, NOJIT do end if n == state.car then cur = i - 1; break end end
        ctx.cars = { names = state.carLabels, current = cur }
    end
    ctx.introPlayed = state.introPlayed
    state.introPlayed = nil
    local okm, m = pcall(menuMod().new, ctx)
    if not okm then say("customize menu stopped: " .. tostring(m)); return end
    state.menuCtx = ctx
    state.menu = m
end
local function menuFrame(load) for _ in next, NOJIT do end
    local m = state.menu
    if not m then return end
    local ok, err = pcall(m.frame, m, timer.frametime(), load)
    if not ok then say("customize menu stopped: " .. tostring(err)); closeMenu(); return end
    if m.exitRequested then closeMenu(); return end
    -- the owner's setup saved as parts are chosen (keys used since the last look; paced, see "saved setups")
    local now = timer.realtime()
    if m.touched and load < SAVE_LOAD and now - (state.savePollAt or 0) >= SAVE_EVERY then
        m.touched, state.savePollAt = false, now
        saveRecord(state.menuCtx and state.menuCtx.record)
    end
end
-- ------------------------------------------------------------------ the body against Source's world
-- DEVIATION (PORT_EXCEPTIONS 5: the game's world collision, CollisionBodyWitness / the two-body impulse, is not ported):
-- the collision bound's 8 corners (the body's half extents about its origin, as the wheels' hubs are placed) are tested
-- against the ground under them each sim step; a corner below it gets an impulse against the approach (restitution
-- CONTACT_E, Coulomb friction CONTACT_MU: chosen values) and the body is moved out along the ground normal. This keeps a
-- flipped car on its roof instead of sinking until only the wheels hold it.
local CONTACT_E, CONTACT_MU, CONTACT_SLOP = 0.1, 0.3, 0.005
-- the body's sample points (multiples of the half extents, body frame): the 8 corners, the 2 side and the 2 end face
-- centres at mid height, the bottom edge centres front and back (14 traces a step)
local SAMPLES = {}
for _, sx in ipairs({ -1, 1 }) do for _ in next, NOJIT do end for _, sy in ipairs({ -1, 1 }) do for _ in next, NOJIT do end for _, sz in ipairs({ -1, 1 }) do for _ in next, NOJIT do end SAMPLES[#SAMPLES + 1] = { sx, sy, sz } end end end
for _, p in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 0, 1 }, { 0, 0, -1 }, { 0, -1, 1 }, { 0, -1, -1 } }) do for _ in next, NOJIT do end SAMPLES[#SAMPLES + 1] = p end
local function v3cross(a, b) for _ in next, NOJIT do end return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function v3dot(a, b) for _ in next, NOJIT do end return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function rowx(v, R) for _ in next, NOJIT do end                                  -- row vector times the rows of R (0x401B50)
    return { v[1] * R[1][1] + v[2] * R[2][1] + v[3] * R[3][1], v[1] * R[1][2] + v[2] * R[2][2] + v[3] * R[3][2],
             v[1] * R[1][3] + v[2] * R[2][3] + v[3] * R[3][3] }
end
-- one contact: the impulse against the approach at world point p (physics frame) with normal n, friction against sliding
local function impulse(b, p, n) for _ in next, NOJIT do end
    local R = b.M
    local cg = rowx(b.com, R)
    local r = { p[1] - (b.pos[1] + cg[1]), p[2] - (b.pos[2] + cg[2]), p[3] - (b.pos[3] + cg[3]) }
    local wr = v3cross(b.w, r)
    local vp = { b.vel[1] + wr[1], b.vel[2] + wr[2], b.vel[3] + wr[3] }
    local vn = v3dot(vp, n)
    if vn >= 0 then return 0 end
    local rn = v3cross(r, n)
    local k = b.invMass + v3dot(n, v3cross(rowx(rn, b.Iinv), r))
    local j = -(1 + CONTACT_E) * vn / k
    local dw = rowx(v3cross(r, { n[1] * j, n[2] * j, n[3] * j }), b.Iinv)
    b.vel = { b.vel[1] + n[1] * j * b.invMass, b.vel[2] + n[2] * j * b.invMass, b.vel[3] + n[3] * j * b.invMass }
    b.w = { b.w[1] + dw[1], b.w[2] + dw[2], b.w[3] + dw[3] }
    local vt = { vp[1] - n[1] * vn, vp[2] - n[2] * vn, vp[3] - n[3] * vn }
    local tl = math.sqrt(v3dot(vt, vt))
    if tl > 1e-6 then
        local t = { vt[1] / tl, vt[2] / tl, vt[3] / tl }
        local rt = v3cross(r, t)
        local kt = b.invMass + v3dot(t, v3cross(rowx(rt, b.Iinv), r))
        local jt = math.min(tl / kt, CONTACT_MU * j)
        local dwt = rowx(v3cross(r, { t[1] * jt, t[2] * jt, t[3] * jt }), b.Iinv)
        b.vel = { b.vel[1] - t[1] * jt * b.invMass, b.vel[2] - t[2] * jt * b.invMass, b.vel[3] - t[3] * jt * b.invMass }
        b.w = { b.w[1] - dwt[1], b.w[2] - dwt[2], b.w[3] - dwt[3] }
    end
    return -vn
end

-- ------------------------------------------------------------------ impacts and the other NFSC cars (user 2026-12-07)
-- Every chip draws its car with holograms, so no trace meets another car. The chips on one client tell each other their
-- car's box (hook.runRemote); the controller that finds its box inside another takes its half of a two-body impulse and
-- sends the other half to that car's controller (nfsc_bump: client -> its server -> hook.runRemote -> that server ->
-- its controller), because the other side sees this car late, already stopped. DEVIATION (PORT_EXCEPTIONS 5): box
-- against box with chosen restitution / friction, not the game's collision.
local COL = { mine = {}, theirs = {}, pending = {}, hitAt = 0, hitV = 0, peers = {} }
local CAR_E, CAR_MU = 0.2, 0.3
local HIT_MIN, HIT_GAP, BUMP_ONCE, BUMP_EVERY = 1.5, 0.25, 0.3, 0.05
-- an impact at `speed` m/s against the surface: heard here, and passed on to everyone else
function COL.hit(speed) for _ in next, NOJIT do end
    local now = timer.realtime()
    if speed < HIT_MIN or (now - COL.hitAt < HIT_GAP and speed < COL.hitV * 1.5) then return end
    COL.hitAt, COL.hitV = now, speed
    if soundOK() then state.snd:impact(speed, false) end
    if net.getBytesLeft() > 200 then
        net.start("nfsc_hit")
        net.writeUInt(U.clamp(floor(speed * 8), 0, 255), 8)
        net.send(nil, true)
    end
end
net.receive("nfsc_hit", function() for _ in next, NOJIT do end
    local speed = net.readUInt(8) / 8
    if not soundOK() or controlling() or state.far or not state.pivot then return end
    state.snd:impact(speed, not riding(), state.pivot:getPos())
end)
-- this chip's car as the others collide with it (every client: the sim's car, or the one played back)
function COL.share() for _ in next, NOJIT do end
    if not state.origin or not state.phys or state.far then return end
    local car = state.sim and state.sim.car
    if not car then
        if #state.snaps == 0 then return end
        car = state.proxy
    end
    local b = car and car.body
    if not b then return end
    local p = worldOf(toW(b.pos))
    local I = state.sim and b.Iinv or b:worldInvInertia()
    return { id = chip():entIndex(), p = { p[1], p[2], p[3] }, M = b.M, h = car.dims, com = b.com, vel = b.vel,
        w = state.sim and b.w or { 0, 0, 0 }, invMass = b.invMass, Iinv = I }
end
hook.add("remote", "nfsc_car", function(sender, _, tag) for _ in next, NOJIT do end
    if tag == "nfsc_car" and sender ~= chip() then return COL.share() end
end)
-- the others' boxes, asked once a frame, in this car's physics frame
function COL.others() for _ in next, NOJIT do end
    local now = timer.realtime()
    if COL.at == now then return COL.peers end
    COL.at = now
    local out, o = {}, state.origin
    local function add(q) for _ in next, NOJIT do end
        if type(q) == "table" and q.id and q.p and q.M and q.h and q.vel and q.invMass then
            q.pos = fromW({ (q.p[1] - o[1]) / UNITS, (q.p[2] - o[2]) / UNITS, (q.p[3] - o[3]) / UNITS })
            -- (a chip with several cars, the police chip: q.sub tells them apart; the key keeps their crashes apart)
            q.key = q.sub and (q.id + 65536 * (q.sub + 1)) or q.id
            out[#out + 1] = q
        end
    end
    for _, r in ipairs(hook.runRemote(nil, "nfsc_car") or {}) do for _ in next, NOJIT do end
        local q = r[1]
        if type(q) == "table" and type(q.cars) == "table" then for _, c in ipairs(q.cars) do for _ in next, NOJIT do end add(c) end else add(q) end
    end
    COL.peers = out
    return out
end
-- a box's reach along n
local function reach(M, h, n) for _ in next, NOJIT do end return h[1] * math.abs(v3dot(M[1], n)) + h[2] * math.abs(v3dot(M[2], n)) + h[3] * math.abs(v3dot(M[3], n)) end
-- the least overlap of two boxes (separating axes): depth and the normal from b to a; nil when apart
function COL.overlap(a, ah, b) for _ in next, NOJIT do end
    local d = { a.pos[1] - b.pos[1], a.pos[2] - b.pos[2], a.pos[3] - b.pos[3] }
    local R = reach
    if v3dot(d, d) > (ah[1] + ah[2] + ah[3] + b.h[1] + b.h[2] + b.h[3]) ^ 2 then return end
    local best, bn, score = nil, nil, math.huge
    local function axis(x, bias) for _ in next, NOJIT do end
        local l = math.sqrt(v3dot(x, x))
        if l < 1e-4 then return true end
        local n = { x[1] / l, x[2] / l, x[3] / l }
        local s = v3dot(d, n)
        local o = R(a.M, ah, n) + R(b.M, b.h, n) - math.abs(s)
        if o <= 0 then return false end
        if o * bias < score then
            score, best = o * bias, o
            bn = s < 0 and { -n[1], -n[2], -n[3] } or n
        end
        return true
    end
    for i = 1, 3 do for _ in next, NOJIT do end if not axis(a.M[i], 1) or not axis(b.M[i], 1) then return end end
    for i = 1, 3 do for _ in next, NOJIT do end for j = 1, 3 do for _ in next, NOJIT do end if not axis(v3cross(a.M[i], b.M[j]), 1.05) then return end end end
    return best, bn
end
-- where they touch: the corners of either box inside the other, averaged (edge against edge: between the centres)
function COL.point(a, ah, b) for _ in next, NOJIT do end
    local sum, n = { 0, 0, 0 }, 0
    local function corners(x, xh, y, yh) for _ in next, NOJIT do end
        for i = 1, 8 do for _ in next, NOJIT do end
            local s = SAMPLES[i]
            local o = rowx({ s[1] * xh[1], s[2] * xh[2], s[3] * xh[3] }, x.M)
            local p = { x.pos[1] + o[1], x.pos[2] + o[2], x.pos[3] + o[3] }
            local d = { p[1] - y.pos[1], p[2] - y.pos[2], p[3] - y.pos[3] }
            if math.abs(v3dot(d, y.M[1])) <= yh[1] + 0.02 and math.abs(v3dot(d, y.M[2])) <= yh[2] + 0.02
                and math.abs(v3dot(d, y.M[3])) <= yh[3] + 0.02 then
                sum[1], sum[2], sum[3], n = sum[1] + p[1], sum[2] + p[2], sum[3] + p[3], n + 1
            end
        end
    end
    corners(a, ah, b, b.h)
    corners(b, b.h, a, ah)
    if n == 0 then return { (a.pos[1] + b.pos[1]) / 2, (a.pos[2] + b.pos[2]) / 2, (a.pos[3] + b.pos[3]) / 2 } end
    return { sum[1] / n, sum[2] / n, sum[3] / n }
end
local function arm(b, p) for _ in next, NOJIT do end local cg = rowx(b.com, b.M); return { p[1] - b.pos[1] - cg[1], p[2] - b.pos[2] - cg[2], p[3] - b.pos[3] - cg[3] } end
local function kick(b, r, J) for _ in next, NOJIT do end
    local dw = rowx(v3cross(r, J), b.Iinv)
    b.vel = { b.vel[1] + J[1] * b.invMass, b.vel[2] + J[2] * b.invMass, b.vel[3] + J[3] * b.invMass }
    b.w = { b.w[1] + dw[1], b.w[2] + dw[2], b.w[3] + dw[3] }
end
-- one other car: this body pushed half the way out; unless that car's controller already sent this crash's impulse,
-- the impulse taken here and its opposite queued for them
function COL.car(car, q) for _ in next, NOJIT do end
    local b = car.body
    local depth, n = COL.overlap(b, car.dims, q)
    if not depth then return end
    local p = COL.point(b, car.dims, q)
    local d = depth / 2 + CONTACT_SLOP
    b.pos = { b.pos[1] + n[1] * d, b.pos[2] + n[2] * d, b.pos[3] + n[3] * d }
    local now = timer.realtime()
    if now - (COL.theirs[q.id] or -1) < BUMP_ONCE then return end
    local ra, rb = arm(b, p), arm(q, p)
    local wa, wb = v3cross(b.w, ra), v3cross(q.w, rb)
    local v = {}
    for i = 1, 3 do for _ in next, NOJIT do end v[i] = b.vel[i] + wa[i] - q.vel[i] - wb[i] end
    local vn = v3dot(v, n)
    if vn >= 0 then return end
    local function k(x) for _ in next, NOJIT do end return b.invMass + q.invMass + v3dot(x, v3cross(rowx(v3cross(ra, x), b.Iinv), ra))
        + v3dot(x, v3cross(rowx(v3cross(rb, x), q.Iinv), rb)) end
    local j = -(1 + CAR_E) * vn / k(n)
    local J = { n[1] * j, n[2] * j, n[3] * j }
    local vt = { v[1] - n[1] * vn, v[2] - n[2] * vn, v[3] - n[3] * vn }
    local tl = math.sqrt(v3dot(vt, vt))
    if tl > 1e-6 then
        local t = { vt[1] / tl, vt[2] / tl, vt[3] / tl }
        local jt = math.min(tl / k(t), CAR_MU * j)
        J = { J[1] - t[1] * jt, J[2] - t[2] * jt, J[3] - t[3] * jt }
    end
    kick(b, ra, J)
    COL.mine[q.id] = now
    COL.hit(-vn)
    local s = COL.pending[q.key or q.id]
    if not s then s = { J = { 0, 0, 0 }, speed = 0, id = q.id, sub = q.sub or 0 }; COL.pending[q.key or q.id] = s end
    for i = 1, 3 do for _ in next, NOJIT do end s.J[i] = s.J[i] - J[i] end
    s.off = { p[1] - q.pos[1], p[2] - q.pos[2], p[3] - q.pos[3] }
    s.push = { -n[1] * d, -n[2] * d, -n[3] * d }
    s.speed = math.max(s.speed, -vn)
end
function COL.flush() for _ in next, NOJIT do end
    local now = timer.realtime()
    if now - (COL.sentAt or 0) < BUMP_EVERY then return end
    local key, s = next(COL.pending)
    if not key or net.getBytesLeft() < 300 then return end
    COL.pending[key], COL.sentAt = nil, now
    net.start("nfsc_bump")
    net.writeUInt(s.id, 16)
    net.writeUInt(s.sub, 8)                                -- (which of that chip's cars: the police chip's slot)
    for _, v in ipairs({ s.J, s.off, s.push }) do for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end net.writeFloat(v[i]) end end
    net.writeFloat(s.speed)
    net.send()
end
-- the other car's half, for this controller's car (woken if it rests)
net.receive("nfsc_bump", function() for _ in next, NOJIT do end
    local id = net.readUInt(16)
    local f = {}
    for i = 1, 10 do for _ in next, NOJIT do end f[i] = net.readFloat() end
    if not controlling() or not state.sim then return end
    local now = timer.realtime()
    if now - (COL.mine[id] or -1) < BUMP_ONCE then return end   -- both found it: each has taken its own
    COL.theirs[id] = now
    for i = 1, 10 do for _ in next, NOJIT do end if f[i] ~= f[i] or math.abs(f[i]) > 1e6 then return end end
    local b = state.sim.car.body
    local J = { f[1], f[2], f[3] }
    local dv = math.sqrt(v3dot(J, J)) * b.invMass
    if dv > 60 then return end
    local p = { b.pos[1] + U.clamp(f[4], -5, 5), b.pos[2] + U.clamp(f[5], -5, 5), b.pos[3] + U.clamp(f[6], -5, 5) }
    kick(b, arm(b, p), J)
    b.pos = { b.pos[1] + U.clamp(f[7], -0.5, 0.5), b.pos[2] + U.clamp(f[8], -0.5, 0.5), b.pos[3] + U.clamp(f[9], -0.5, 0.5) }
    state.rest = 0
    COL.hit(f[10])
end)

local function samplePoints(car) for _ in next, NOJIT do end
    local b, h = car.body, car.dims
    local out = {}
    for i, q in ipairs(SAMPLES) do for _ in next, NOJIT do end
        local o = rowx({ q[1] * h[1], q[2] * h[2], q[3] * h[3] }, b.M)
        out[i] = { b.pos[1] + o[1], b.pos[2] + o[2], b.pos[3] + o[3] }
    end
    return out
end
-- before the step: where the sample points are (the sweep's starts)
local sweepFrom = nil
local function bodyBefore(car) for _ in next, NOJIT do end sweepFrom = samplePoints(car) end
-- after the step: each point's path traced through Source's world (walls, props, the ground); a hit stops the point at
-- the surface: an impulse there and the body moved back out along the surface normal
local function bodySweep(car) for _ in next, NOJIT do end
    if not sweepFrom then return end
    local b = car.body
    local to = samplePoints(car)
    local o = state.origin
    local push, pn, top = 0, nil, 0
    for i = 1, #to do for _ in next, NOJIT do end
        local p0, p1 = sweepFrom[i], to[i]
        local w0, w1 = toW(p0), toW(p1)
        local tr = trace.line(worldOf(w0), worldOf(w1), traceFilter, MASK.SOLID)
        if tr and tr.Hit and not tr.StartSolid then
            local N = tr.HitNormal
            local n = fromW({ N[1], N[2], N[3] })
            local H = tr.HitPos
            local hp = fromW({ (H[1] - o[1]) / UNITS, (H[2] - o[2]) / UNITS, (H[3] - o[3]) / UNITS })
            local pen = -((p1[1] - hp[1]) * n[1] + (p1[2] - hp[2]) * n[2] + (p1[3] - hp[3]) * n[3])
            top = math.max(top, impulse(b, p1, n))
            if pen > push then push = pen; pn = n end
        end
    end
    if pn and push > 0 then
        local d = push + CONTACT_SLOP
        b.pos = { b.pos[1] + pn[1] * d, b.pos[2] + pn[2] * d, b.pos[3] + pn[3] * d }
    end
    sweepFrom = nil
    if top > 0 then COL.hit(top) end
end

local function bodyContact(car, dt) for _ in next, NOJIT do end
    for _, q in ipairs(COL.others()) do for _ in next, NOJIT do end COL.car(car, q) end
    if CONFIG.GROUND == "flat" then return end
    bodySweep(car)                                         -- the sweep meets the ground too (gravity moves the points into it)
end

-- a snapshot of the controller's own car, kept here as received ones are (its interpolation and the next start)
local function snapOf(c, t) for _ in next, NOJIT do end
    local b, e = c.body, c.engine
    local s = { t = t, at = timer.realtime(), pos = { b.pos[1], b.pos[2], b.pos[3] }, q = { b.q[1], b.q[2], b.q[3], b.q[4] },
        vel = { b.vel[1], b.vel[2], b.vel[3] }, w = {} }
    for i = 1, 4 do for _ in next, NOJIT do end local W = c.wheels[i]; s.w[i] = { comp = W.comp, spin = c:wSpeed(i - 1), vLat = W.vLat, slip = W.slip } end
    s.ackL, s.ackR = c.ackL or 0, c.ackR or 0
    s.rpm, s.throttle, s.boost, s.nosMult, s.nosOn, s.nosAmount = e.rpmDisp, e.throttle, e.boost, e.nosMult, e.nosOn, e.nosAmount
    s.brake, s.handbrake, s.steer, s.gear, s.grounded = c.inp.brake, c.inp.handbrake, c.inp.steer, e.gear, c.wasGrounded
    return s
end

-- the controller's sim, started where the car last stood (its last snapshot: its time carried on, so the next ones are
-- newer than every one kept), or on the chip, settled on its wheels
local function startSim() for _ in next, NOJIT do end
    local data = state.phys
    local sim = NFSC.Sim.new(data, { ground = ground })
    local c = sim.car
    local last = state.snaps[#state.snaps]
    if last and state.placeNew then
        -- a new car (CAR SELECT): the page's reset() puts it at rest on its wheels at the start; the chip keeps it where
        -- the last car stood (DEVIATION: position and orientation kept, at rest, its height set on the ground under it)
        state.placeNew = false
        local p = { last.pos[1], last.pos[2], last.pos[3] }
        local gq = ground:query(p)
        if gq.d > -50 then p[2] = p[2] + gq.d + c:spawnHeight(0) end
        c.body.pos = p
        c.body.q = { last.q[1], last.q[2], last.q[3], last.q[4] }
        c.body.M = NFSC.quatToRows(c.body.q)
        c.body.Iinv = c.body:worldInvInertia()
        sim.time = U.f32(last.t + sim.dt)
    elseif last then
        c.body.pos = { last.pos[1], last.pos[2], last.pos[3] }
        c.body.q = { last.q[1], last.q[2], last.q[3], last.q[4] }
        c.body.M = NFSC.quatToRows(c.body.q)
        c.body.vel = { last.vel[1], last.vel[2], last.vel[3] }
        c.body.Iinv = c.body:worldInvInertia()
        c.engine.gear = last.gear
        sim.time = U.f32(last.t + sim.dt)
    else
        c.body.pos = { 0, c:spawnHeight(0), 0 }
    end
    sim.beforeIntegrate = bodyBefore
    sim.afterIntegrate = bodyContact
    state.sim = sim
    state.rendDriver = R.CarRender.new(data, c)
    state.cam = CAM.ChaseCamera.new(sim, data, state.view)   -- state.view: the profile default until C is pressed
    state.cam.groundW = groundW
    state.stepCount = 0
    state.rest = 0
end

-- ------------------------------------------------------------------ input (the page's keys)
local function key(k) for _ in next, NOJIT do end return input.isKeyDown(k) and 1 or 0 end
local function readInput(c) for _ in next, NOJIT do end
    local inp = c.input
    inp.throttle = math.max(key(KEY.W), key(KEY.UP))
    inp.brake = math.max(key(KEY.S), key(KEY.DOWN))
    inp.handbrake = key(KEY.SPACE)
    inp.nos = key(KEY.LALT)
    -- steering sign: +steer turns toward +x (row0, the car's right)
    inp.steer = math.max(key(KEY.D), key(KEY.RIGHT)) - math.max(key(KEY.A), key(KEY.LEFT))
end

-- ------------------------------------------------------------------ per frame
local view
local function viewOfCamera(cam) for _ in next, NOJIT do end
    local p = cam:pose()
    local f, u = p.fwdW, p.upW
    local l = { u[2] * f[3] - u[3] * f[2], u[3] * f[1] - u[1] * f[3], u[1] * f[2] - u[2] * f[1] }   -- left = up x forward
    -- 0x71B780: the vertical half angle at 4:3 (fov * 3/4 * 1.15 / 2, u16), as Source's fov keeps it as it widens
    local vs = trunc(cam.fovU16 * 0.75 * cam.C.PROJ_PLAYER * 0.5)
    local t = CAM.sin16(vs) / CAM.cos16(vs)
    view = view or {}
    view.origin = worldOf(p.posW)
    view.angles = axesToAngle(f[1], f[2], f[3], l[3], u[3])
    view.fov = 2 * atan(t * 4 / 3) * RAD_DEG
    view.drawviewer = false
    view.znear = p.near * UNITS
    return view
end

-- the draw list for this client's eye: the chase camera's while riding, else the player's view
local function eyeView(rend) for _ in next, NOJIT do end
    local vw = { id = 1, min = state.phys.render.draw.VIEW_MIN, dt = timer.frametime() }
    local ok, setup = pcall(render.getViewSetup)
    local o, ang, fov = eyePos(), eyeAngles(), 90
    if ok and setup then o, ang, fov = setup.origin, setup.angles, setup.fov or 90 end
    local org = state.origin
    vw.camPos = { (o[1] - org[1]) / UNITS, (o[2] - org[2]) / UNITS, (o[3] - org[3]) / UNITS }
    local fw = ang:getForward()
    vw.camFwd = { fw[1], fw[2], fw[3] }
    -- eView +0x10 for this fov (0x70F2A0): (screen width >> 1) / tan(fov / 2)
    local w = render.getResolution and select(1, render.getResolution()) or 1920
    vw.F = (floor(w) / 2) / math.tan(math.rad(fov) / 2)
    return vw
end

local REST_V, REST_T = 0.05, 3            -- nobody drives: the physics stops after REST_T s under REST_V m/s (net quiet)
local TICK = 1 / 60                       -- the render tick: the car draw, render state and HUD run at most this often
local WATCH_TICK = 1 / 30                 -- a watcher's render tick (not riding): the car's place and wheels

-- ------------------------------------------------------------------ CPU (playbook 5.9, rule 7, Phase 14)
-- The limit scaled so a 150 ms GC frame still fits (5.9); above LOAD_STOP a frame does nothing but the controller's
-- physics. Load levels at 0.6 / 0.7 / 0.8 / 0.85 of it cut the car and the HUD together (rule 7: all or nothing): the
-- watchers' render tick and the HUD's frame run every (level + 1)th tick, level 4 hides the HUD.
local LOAD_STOP, LEVELS = 0.9, { 0.6, 0.7, 0.8, 0.85 }
local function cpuScaled() for _ in next, NOJIT do end
    local mx = cpuMax()
    return mx * (1 - 0.15 / (100 * mx)) / 0.9
end
local function cpuLoad() for _ in next, NOJIT do end return cpuTotalAverage() / cpuScaled() end
local function loadLevel() for _ in next, NOJIT do end
    local l, lv = cpuLoad(), 0
    for i, t in ipairs(LEVELS) do for _ in next, NOJIT do end if l > t then lv = i end end
    return lv
end
-- Phase 14: a watcher builds the car within BUILD_NEAR and lets its holograms go past BUILD_FAR
local BUILD_NEAR, BUILD_FAR = 300, 400

-- ------------------------------------------------------------------ presentation between ticks
-- DEVIATION (presentation only): the game renders once per frame at its own rate; GMod frames come at any rate, so
-- the chip keeps the last two ticks' body pose and camera view and blends them by the time since the last tick
-- (one tick behind), so motion is smooth at any frame rate. Nothing feeds back into the physics.
local function poseOf(M) for _ in next, NOJIT do end                  -- a D3D body matrix -> {position, forward, left, up}
    return { p = { M[13], M[14], M[15] }, f = { M[1], M[2], M[3] }, l = { M[5], M[6], M[7] }, u = { M[9], M[10], M[11] } }
end
local function nrm(v) for _ in next, NOJIT do end local l = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]); if l == 0 then return v end return { v[1] / l, v[2] / l, v[3] / l } end
local function mix(a, b, t) for _ in next, NOJIT do end return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
local function blendPose(a, b, t) for _ in next, NOJIT do end
    if not a then return b end
    return { p = mix(a.p, b.p, t), f = nrm(mix(a.f, b.f, t)), l = nrm(mix(a.l, b.l, t)), u = nrm(mix(a.u, b.u, t)) }
end
local function placePivot(P) for _ in next, NOJIT do end
    state.pivot:setPos(worldOf(P.p))
    state.pivot:setAngles(axesToAngle(P.f[1], P.f[2], P.f[3], P.l[3], P.u[3]))
end
-- a camera's view as a pose (W metres) and fov, from viewOfCamera's numbers
local function camPose(cam) for _ in next, NOJIT do end
    local p = cam:pose()
    local f, u = p.fwdW, p.upW
    local l = { u[2] * f[3] - u[3] * f[2], u[3] * f[1] - u[1] * f[3], u[1] * f[2] - u[2] * f[1] }
    local vs = trunc(cam.fovU16 * 0.75 * cam.C.PROJ_PLAYER * 0.5)
    local t = CAM.sin16(vs) / CAM.cos16(vs)
    return { p = p.posW, f = f, l = l, u = u, fov = 2 * atan(t * 4 / 3) * RAD_DEG, near = p.near }
end
local function setView(C) for _ in next, NOJIT do end
    view = view or {}
    view.origin = worldOf(C.p)
    view.angles = axesToAngle(C.f[1], C.f[2], C.f[3], C.l[3], C.u[3])
    view.fov = C.fov
    view.drawviewer = false
    view.znear = C.near * UNITS
end

-- the car draw for this client's eye and the body built / placed from it
local function bodyTick(rend, vw) for _ in next, NOJIT do end
    vw = vw or eyeView(rend)
    local list = DR.draw(state.info, vw, rend)
    state.shadows = list.shadows                           -- the stock / neon shadow passes (drawn in nfsc_flares)
    if state.shadows then state.body:shadowReady(state.shadows) end
    if #list > 0 then
        -- the body pivot at the draw's body matrix (every slot entry's matrix is Md or a fixed offset of it)
        local M = rend.block.M
        for _, e in ipairs(list) do for _ in next, NOJIT do end if e.wheel == nil and e.tip == nil and e.slot ~= 0x2D then M = e.matrix; break end end
        state.posePrev = state.poseCur
        state.poseCur = poseOf(M)
        -- bits 1 | 2 | 4 are the headlights: the player's switch, not the packet's
        local lights = bit.band(rend.pkt and rend.pkt.lightsOn or 0, bit.bnot(7))
        -- the car's baked light (tools/bake_ao.py), optional: ao/<car>.json; a car without one stays as it is (its 404
        -- is quiet). The owner's local copy is looked for once.
        if not state.bakeDone then
            local F = "ao/" .. state.car .. ".json"
            local s = state.arrived[F]
            if not s and not state.bakeLocal then state.bakeLocal = true; s = localFile(F) end
            if not s then
                local r = dl:get(F, 1, true)
                if r == false then state.bakeDone = true elseif r then s = r end
            end
            if s and U.mayBig("json", #s) then
                state.bakeDone, state.arrived[F] = true, nil
                state.body:setBake(U.big("json", #s, json.decode, s, true))
            end
        end
        state.body:think(list, M, state.pivot, headOn() and bit.bor(lights, 7) or lights)
        state.bodyWork = not state.body.settled
    end
end
-- one render tick: the car draw for this client's eye and the body built / placed from it, the HUD's frame
local function renderTick(c, rend, cam, dt) for _ in next, NOJIT do end
    if riding() and cam then
        state.camPrev = state.camCur
        state.camCur = camPose(cam)
        setView(state.camCur)
    else state.camPrev, state.camCur = nil, nil; view = nil end
    local vw = eyeView(rend)
    if view then
        local o, org = view.origin, state.origin
        vw.camPos = { (o[1] - org[1]) / UNITS, (o[2] - org[2]) / UNITS, (o[3] - org[3]) / UNITS }
        local fw = view.angles:getForward()
        vw.camFwd = { fw[1], fw[2], fw[3] }
        local w = select(1, render.getResolution())
        vw.F = (floor(w) / 2) / math.tan(math.rad(view.fov) / 2)
    end
    bodyTick(rend, vw)
    soundTick(c, rend, cam, dt)
    state.sndTicked = true
    if riding() and not state.menu then
        if not state.hud then
            local hd = want("hud.dat")
            if hd then
                state.hudLoader = state.hudLoader or hudMod().loader(hd, c, state.car)
                state.hud = state.hudLoader.step()
                if state.hud then state.hudLoader = nil end
            end
        end
        state.hudN = (state.hudN or 0) + 1
        local lv = state.level or 0
        state.hudDt = (state.hudDt or 0) + dt
        -- a passenger's HUD (the proxy's gauges) at half the driver's rate (chip cost)
        local every = (lv + 1) * (driving() and 1 or 2)
        if state.hud and lv < 4 and state.hudN % every == 0 then state.hud:frame(c, state.hudDt); state.hudDt = 0 end
    end
end

-- the watchers' playback clock: the sender's sim time, INTERP behind the newest snapshot, advanced by the frame time and
-- eased toward that target (snapped when far off), so the arrival jitter of the messages doesn't show
local function playback(dt) for _ in next, NOJIT do end
    local L = state.snaps
    local target = L[#L].t - INTERP
    local pt = state.playT
    if not pt or math.abs(target - pt) > 0.5 then pt = target
    else pt = pt + dt + (target - pt) * 0.05 end
    state.playT = pt
    local a, b = L[1], L[1]
    for i = 1, #L - 1 do for _ in next, NOJIT do end
        if L[i].t <= pt and pt <= L[i + 1].t then a, b = L[i], L[i + 1]; break end
        if L[i + 1].t < pt then a, b = L[i + 1], L[i + 1] end
    end
    local t = 0
    if b.t > a.t then t = U.clamp((pt - a.t) / (b.t - a.t), 0, 1) end
    return a, b, t
end

local function frame() for _ in next, NOJIT do end
    local dt = timer.frametime()
    local alpha
    if controlling() then
        if not state.sim then startSim() end
        local sim = state.sim
        local c = sim.car
        if driving() and not state.menu then readInput(c); state.rest = 0
        else
            -- nobody drives: no pedals (the release brake 0x4191D0 holds the car), the car comes to rest
            local inp = c.input
            inp.throttle, inp.brake, inp.handbrake, inp.nos, inp.steer = 0, 0, 0, 0, 0
            if c:speedAbs() < REST_V then state.rest = state.rest + dt else state.rest = 0 end
        end
        if state.rest < REST_T then
            local fdt = state.timer:tick(dt)                 -- 0x6B4CB0 -> [0xA99A5C]
            local rd = state.rendDriver
            rd.frameDt = fdt
            sim.onStep = function(sdt) for _ in next, NOJIT do end
                rd:simStep(sdt)
                state.stepCount = state.stepCount + 1
                if state.stepCount % SNAP_EVERY == 0 then
                    keepSnap(snapOf(sim.car, sim.time))
                    if net.getBytesLeft() > SNAP_BYTES + 400 then
                        net.start("nfsc_snap")
                        writeSnap(sim.car, sim.time)
                        net.send(nil, true)
                    end
                end
            end
            sim:advance(fdt)                               -- 0x761150([0xA99A5C])
            COL.flush()
            if sim.sumScaled > 0 then
                rd:worldUpdate(sim.sumScaled); fxUpdate(rd, sim.sumScaled); rd:update(sim.sumScaled)
                state.cam:frame(sim.sumReal)
                renderTick(c, rd, state.cam, sim.sumScaled)
            end
            alpha = U.clamp(sim.acc / sim.dt, 0, 1)
        else alpha = 1 end
        -- the car at rest (the physics stopped, e.g. in the G menu): the body still takes a new look or parts, built
        -- and shown from the last render state
        if (state.rest >= REST_T or sim.sumScaled == 0) and state.bodyWork then bodyTick(state.rendDriver) end
    else
        state.sim, state.placeNew = nil, false
        local L = state.snaps
        if #L == 0 then return end
        local a, b, t = playback(dt)
        -- Phase 14: far watchers don't build the car (its holograms go past BUILD_FAR, back within BUILD_NEAR)
        local ep = eyePos()
        local np = worldOf(toW(b.pos))
        local dm = ep:getDistance(np) / UNITS
        if dm > BUILD_FAR and not riding() then state.far = true; state.body:hide(); return end
        if state.far and dm > BUILD_NEAR and not riding() then return end
        state.far = false
        -- watchers off the car tick at WATCH_TICK (the pose is blended every frame); riders at TICK
        local interval = (riding() and TICK or WATCH_TICK) * ((state.level or 0) + 1)
        state.wacc = (state.wacc or interval) + dt
        if state.wacc >= interval then
            local tdt = math.min(state.wacc, 4 * interval)
            state.wacc = state.wacc % interval
            local c = state.proxy
            applySnap(c, a, b, t)
            local rend = state.rend
            rend.frameDt = tdt
            rend:simStep(tdt)
            rend:worldUpdate(tdt)
            fxUpdate(rend, tdt)
            rend:update(tdt)
            -- a rider sees through the chase camera too: the game's camera on the proxy, its clock the playback time
            local cam
            if riding() then
                if not state.rcam then
                    state.rsim = { car = c, time = U.f32(state.playT) }
                    state.rcam = CAM.ChaseCamera.new(state.rsim, state.phys, state.view)
                    state.rcam.groundW = groundW
                end
                state.rsim.time = U.f32(state.playT)
                state.rcam:frame(tdt)
                cam = state.rcam
            else state.rcam = nil end
            renderTick(c, rend, cam, tdt)
        end
        alpha = U.clamp(state.wacc / interval, 0, 1)
    end
    -- every frame: the pivot and the view between the last two ticks
    if state.poseCur then placePivot(blendPose(state.posePrev, state.poseCur, alpha)) end
    if state.camCur then
        local C = state.camPrev and blendPose(state.camPrev, state.camCur, alpha) or state.camCur
        C.fov = state.camPrev and state.camPrev.fov + (state.camCur.fov - state.camPrev.fov) * alpha or state.camCur.fov
        C.near = state.camCur.near
        setView(C)
    end
end

-- ------------------------------------------------------------------ hooks
local loaded = false
-- a car change (nfsc_setup with a new generation): everything of the old car let go; think loads the new one
local function unloadCar() for _ in next, NOJIT do end
    local m = state.menu
    state.menu = nil
    if m then pcall(m.destroy, m) end
    state.menuWanted, state.menuLoader, state.menuCtx, state.menuSaid = false, nil, nil, false
    state.jobs = {}
    if state.body then pcall(state.body.destroy, state.body) end
    if state.pivot and state.pivot:isValid() then state.pivot:remove() end
    if state.hud then pcall(state.hud.destroy, state.hud) end
    state.fx.P, state.fx.keys, state.fx.off = nil, nil, false
    local old = string.lower(state.car)
    for f in pairs(state.arrived) do for _ in next, NOJIT do end
        if string.sub(f, 1, 6) == "parts/" or f == "vinyl/" .. old .. ".json" then state.arrived[f] = nil end
    end
    -- the old car's files still downloading would land in state.arrived and stay there: dropped with their requests
    dl:forget(state.car .. ".json"); dl:forget(state.car .. ".dat"); dl:forget("vinyl/" .. old .. ".json")
    dl:forget("parts/" .. state.car .. "/", true)
    if state.snd then pcall(state.snd.stopCar, state.snd) end
    state.phys, state.stockPhys, state.body, state.parts, state.pivot = nil, nil, nil, nil, nil
    state.proxy, state.rend, state.info, state.timer = nil, nil, nil, nil
    state.sim, state.rendDriver, state.cam, state.rcam, state.rsim = nil, nil, nil, nil, nil
    state.hud, state.hudLoader = nil, nil
    state.record, state.recBlob, state.pendingLook, state.pairs = nil, nil, nil, nil
    state.physStale, state.wantL = false, nil
    state.lightMode = 0
    state.poseCur, state.posePrev, state.camCur, state.camPrev = nil, nil, nil, nil
    state.bodyWork, state.partsSaid, state.far = false, nil, false
    state.ramW, state.ramOK = nil, false                   -- (the next car waits for the old one's garbage too)
    view = nil
    state.placeNew = true
    loaded = false
end
-- the chip is going (removed, re-uploaded, its owner left): everything let go at once instead of whenever Starfall gets
-- to it: the car (meshes, materials, render targets, holograms), sounds, the menu's shared tables, every downloaded file;
-- then one bounded GC push so the collector is already working through it when the next instance starts
hook.add("removed", "nfsc_cl", function() for _ in next, NOJIT do end
    if loaded or state.body or state.menu then pcall(unloadCar) end
    if state.snd then pcall(state.snd.destroy, state.snd) end
    if state.post then pcall(state.post.destroy, state.post) end
    for _, m in pairs(state.fx.mats) do for _ in next, NOJIT do end pcall(m.destroy, m) end
    state.fx = { mats = {} }
    if Menu then pcall(Menu.release) end
    pcall(dl.clear, dl)
    state.carList, state.carLabels, state.levelsCache, state.save, state.recBlob = nil, nil, nil, nil, nil
    pcall(U.gcNudge, U.slice(0.005))
end)
-- Other players seated in the car: their model sticks out of the roof (the car is drawn as a mesh, the seat is an
-- invisible prop), so it is hidden on this client while they sit. Starfall allows setNoDraw on a player only for the
-- chip's owner's own client (any player) or for the chip owner's model (any client); where it is refused the seated
-- player stays visible. Checked 4x a second.
local hiddenRiders, nextHide = {}, 0
local function hideRiders() for _ in next, NOJIT do end
    local now = timer.realtime()
    if now < nextHide then return end
    nextHide = now + 0.25
    local seen = {}
    for _, i in ipairs(state.seats) do for _ in next, NOJIT do end
        local s = entity(i)
        local d = s and s:isValid() and s:getDriver()
        if d and d:isValid() and d ~= me then
            seen[d] = true
            if hiddenRiders[d] == nil then hiddenRiders[d] = pcall(d.setNoDraw, d, true) end   -- false: refused, not retried
        end
    end
    for p, ok in pairs(hiddenRiders) do for _ in next, NOJIT do end
        if not seen[p] then
            if ok and p:isValid() then pcall(p.setNoDraw, p, false) end
            hiddenRiders[p] = nil
        end
    end
end
-- GMod's whole Lua heap near Starfall's RAM limit: its CPU check then runs a GC step inside our hooks at every check, on
-- our CPU time, and its RAM average kills the chip once it passes sf_ram_max_cl. Before a car loads (chip start, car
-- change) the chip waits for the last instance's / car's garbage, pushing the collector itself (U.gcNudge: an idle wait
-- would collect next to nothing). It stops at RAM_LOAD of the limit, when the heap stops falling (RAM_STALL: live
-- memory, nothing to wait for), or after RAM_WAIT s. state.ramOK: the car may load. Runs every think until then, also
-- before the server's setup arrives.
-- The limit: Starfall's ramMax() (sf_ram_max_cl); on 32-bit GMod Starfall also caps it at 95% of 1.2 GB. A heap past
-- 1.2 GB proves x64 (32-bit Starfall would have stopped the chip), and x64's hard limit is 16 GB.
local function ramStep() for _ in next, NOJIT do end
    if state.ramOK then return end
    if not (ramUsed and ramMax) then state.ramOK = true; return end
    local now, used = timer.realtime(), ramUsed()
    if used > 1200000 then state.x64 = true end
    local limit = state.x64 and ramMax() or math.min(ramMax(), 1140000)
    local target = RAM_LOAD * limit
    local w = state.ramW
    if not w then
        if used <= target then state.ramOK = true; return end
        w = { t0 = now, start = used, low = used, lowAt = now }
        state.ramW = w
        say(string.format("waiting for Lua memory to free up (%d of %d MB) before loading", floor(used / 1024), floor(limit / 1024)))
    end
    local why
    if used <= target then why = "freed"
    elseif now - w.t0 >= RAM_WAIT then why = "gave up waiting"
    elseif now - w.lowAt >= RAM_STALL then why = "the rest is live memory, not garbage" end
    if not why then
        -- throwaway allocations only up to 32 MB above where the wait started (never a net rise from the nudge)
        local r = U.gcNudge(U.slice(0.003), w.start + 32768) or used
        if r < w.low * 0.99 then w.low, w.lowAt = r, now end
        return
    end
    say(string.format("Lua memory %d -> %d MB in %.1f s (%s): loading", floor(w.start / 1024), floor(used / 1024), now - w.t0, why))
    state.ramOK = true
end
local REOPEN_WAIT = 60                                     -- s: how long a chosen car may take to load and reopen the menu
local holoFlares                                         -- (below: the flares of a client without the HUD)
hook.add("think", "nfsc_cl", function() for _ in next, NOJIT do end
    hideRiders()
    if not loaded then ramStep() end
    if not state.car or not state.origin then return end
    U.report()
    local t0 = timer.systime()
    dl:pump()
    U.span("download", t0)
    if state.wantGen ~= state.gen then
        if loaded then
            unloadCar()
            -- a car change reaches every client at once: the watchers spread their loads over a few seconds
            if state.driver ~= me and not owning() then state.loadAfter = timer.realtime() + 0.5 + math.random() * 3.5 end
        end
        state.car, state.gen = state.wantCar, state.wantGen
    end
    if not loaded then
        -- everything this car needs starts downloading now, in parallel (the watchers' stagger below only spreads the decodes)
        if state.pfGen ~= state.gen then
            state.pfGen = state.gen
            local c = state.car
            prefetch(c .. ".json", 1); prefetch(c .. ".dat", 1); prefetch("parts/" .. c .. "/car.dat", 1)
            if riding() then prefetch("hud.dat", 1) end
            prefetch("post/post.json", 1); prefetch("post/flares.png", 1); prefetch("post/vignette.png", 1)
            if (CONFIG.FLAKE or 0) > 0 then for k = 0, FLAKE_LEVELS - 1 do for _ in next, NOJIT do end prefetch(FLAKE_FILE .. k .. ".png", 2) end end
            prefetch("snd/common.json", 1); prefetch("snd/stich_collision_mb.abk.dat", 2)
            -- only the player at the wheel / the owner uses the menu's files and the car list (CPU and bandwidth, user 2026-12-06)
            if state.driver == me or owning() then prefetch("menu.dat", 2); prefetch("cars.json", 2) end
        end
        if state.loadAfter and timer.realtime() < state.loadAfter then return end
        if not state.ramOK then return end                -- (ramStep: the old garbage first)
        local pj = want(state.car .. ".json")
        local dat = want(state.car .. ".dat")
        if not (pj and dat) then return end
        if not U.mayBig("json", #pj + #dat * 0.01) then return end        -- a decode can't yield: wait for headroom
        state.phys = NFSC.prepare(U.big("json", #pj + #dat * 0.01, json.decode, pj, true))
        state.stockPhys = state.phys
        -- the exe trig tables for every client (a watcher builds no chase camera; the police light flash needs sin16)
        do for _ in next, NOJIT do end local X = state.phys.camera.exe
            CAM.setTables({ consts = X.consts, asin_tbl = X.asin_tbl, asin_levels = X.asin_levels, atan0 = state.phys.exe.atan0 }) end
        state.body = Body.new(dat, { units = UNITS, name = state.car, cubemap = CONFIG.CUBEMAP, reflect = CONFIG.REFLECT, gloss = CONFIG.GLOSS,
            fresnel = CONFIG.FRESNEL, envFresnel = CONFIG.ENV_FRESNEL, paintReflect = CONFIG.PAINT_REFLECT, rim = CONFIG.RIM,
            rimExp = CONFIG.RIM_EXP, reflectFloor = CONFIG.REFLECT_FLOOR, flake = CONFIG.FLAKE, flakeMM = CONFIG.FLAKE_MM,
            flakeTex = flakeTex, flakeStyle = CONFIG.FLAKE_STYLE, spark = CONFIG.FLAKE_SPARK, sparkExp = CONFIG.FLAKE_SPARK_EXP })
        state.bakeDone, state.bakeLocal = nil, nil
        state.arrived[state.car .. ".json"], state.arrived[state.car .. ".dat"] = nil, nil
        makeCar()
        state.parts = Parts.new(state.body, state.car, function(f) for _ in next, NOJIT do end
            local ok, s = pcall(want, f)
            if ok then return s end
            if not state.partsSaid then say("the car's parts: " .. tostring(s)); state.partsSaid = true end
            return false
        end)
        loaded = true
        say(state.car .. " loaded")
        if state.pendingLook then queueLook(state.pendingLook); state.pendingLook = nil end
        if owning() and not state.restoreClaim then restoreSetup() end
        -- the car this client chose in the menu: the menu again (index.html toggleMenu(true): no intro sound)
        if state.reopenAt and timer.realtime() - state.reopenAt < REOPEN_WAIT and driving() then
            state.menuWanted, state.introPlayed = true, true
        end
        state.reopenAt = nil
    end
    local load = cpuLoad()
    if state.prompt and not driving() then state.prompt = nil end
    -- just taken: the saved car first (when it is another and on the car list), else this car's saved setup
    if state.restoreClaim and #state.jobs == 0 and U.left() > 0 then
        local sv, list = saveOf(), carListReady()
        if list ~= nil then
            state.restoreClaim = nil
            local found = false
            if sv.car and sv.car ~= state.car and list then for _, n in ipairs(list) do for _ in next, NOJIT do end if n == sv.car then found = true end end end
            if found then net.start("nfsc_car"); net.writeString(sv.car); net.send() else restoreSetup() end
        end
    end
    if state.menu and not driving() then closeMenu() end
    if state.menuWanted then if driving() then openMenu(load) else state.menuWanted, state.menuLoader = false, nil end end
    -- a watcher that became the controller (or took the car) rebuilds the physics for the setup it skipped
    if state.physStale and state.wantL and #state.jobs == 0 and needsSim() then
        for _, f in ipairs(perfSteps(state.wantL)) do for _ in next, NOJIT do end state.jobs[#state.jobs + 1] = f end
    end
    local tj = timer.systime()
    runJobs(load)
    U.span("jobs", tj)
    -- the body's parts once their files are here (a new draw info: nfsc_draw.lua reads the part list)
    -- (paced as the jobs: at least every JOB_WAIT s under load)
    if state.parts and state.parts.pending and not U.hot() and (U.left() > 0 or timer.realtime() - (state.partsAt or 0) >= JOB_WAIT) then
        state.partsAt = timer.realtime()
        local tp = timer.systime()
        local ok, changed = pcall(state.parts.frame, state.parts)
        U.span("parts", tp)
        if not ok then say("the car's parts failed: " .. tostring(changed)); state.parts.pending = false
        elseif changed then state.info = drawInfo(); state.bodyWork = true end
    end
    -- the layered vinyl compositor's job (nfsc_parts.lua tick: a slice of it while the CPU allows)
    if state.parts then state.parts.menuOpen = state.menu ~= nil end   -- (closed: the compositor's buffers go at once)
    if state.parts and (state.parts.vjob or state.parts.vHeld or state.parts.vForce or state.parts.vBufs or (state.parts.vPatches or 0) > 0) then
        local tv = timer.systime()
        local okv, err = pcall(state.parts.tick, state.parts, load)
        U.span("vinyl", tv)
        if not okv then say("the vinyl compositor stopped: " .. tostring(err)); state.parts.vjob, state.parts.vnext = nil, nil end
    end
    -- a new picture or patch (or a repaint due) needs the body's think, also at rest
    local b = state.body
    if b and (b.dirty or b.repaintAt) then state.bodyWork = true end
    -- 5.9 frame gate: past LOAD_STOP nothing runs but the controller's physics (a frame without it would freeze the car
    -- for everyone)
    state.level = loadLevel()
    if state.info and hasPermission("file.writeTemp") and state.post:load() then state.post:setCar(state.info) end
    if state.info and hasPermission("file.writeTemp") and fxLoad() then fxAttach() end
    if state.body and hasPermission("file.writeTemp") then flakeLoad() end
    -- DIAGNOSTIC (2026-12-09): the sparkle pass's state, once per car, the owner only, a while after it shows
    if me == owner() and state.body and state.body.current and hasPermission("file.writeTemp") then
        state.flakeSaid = state.flakeSaid or {}
        local b = state.body
        if not state.flakeSaid[b] then
            b.flakeAt = b.flakeAt or timer.realtime() + 10
            if timer.realtime() > b.flakeAt then
                state.flakeSaid[b] = true
                local n = 0; for _ in pairs(state.flake.tex) do for _ in next, NOJIT do end n = n + 1 end
                local ok, r = pcall(b.flakeReport, b)
                say("flakes: " .. n .. " maps" .. (state.flake.ready and "" or " (still loading)") .. ", " .. tostring(r))
            end
        end
    elseif me == owner() and state.body and not hasPermission("file.writeTemp") and not state.flakePerm then
        state.flakePerm = true; say("flakes: no file.writeTemp permission, so no flake maps")
    end
    if load > LOAD_STOP and not controlling() then return end
    local tf = timer.systime()
    local ok, err = xpcall(frame, function(e, tb) for _ in next, NOJIT do end return tostring(e) .. "\n" .. tostring(tb or debug.traceback()) end)
    if not ok then hook.remove("think", "nfsc_cl"); error(err) end
    U.span("car", tf)
    local tm = timer.systime()
    menuFrame(load)
    U.span("menu", tm)
    -- after the frame has placed the pivot
    state.post:headlight(headOn() and state.info ~= nil and not state.far, state.pivot)
    holoFlares()
    -- the channels between render ticks (one-shots ending, the menu's sounds)
    if not state.sndTicked and soundOK() then state.snd:mix(nil) end
    state.sndTicked = false
end)
hook.add("renderoffscreen", "nfsc_body", function() for _ in next, NOJIT do end
    local t0 = timer.systime()
    if state.body and not U.hot() then state.body:offscreen() end
    U.span("body", t0)
    t0 = timer.systime()
    if state.menu then state.menu:offscreen()
    elseif state.hud and riding() then state.hud:offscreen() end
    U.span("fe textures", t0)
end)
local function drawPrompt() for _ in next, NOJIT do end
    local w, h = render.getResolution()
    local x, y = w / 2, h * 0.4
    render.setRGBA(0, 0, 0, 210)
    render.drawRectFast(x - 300, y - 52, 600, 104)
    render.setRGBA(255, 255, 255, 255)
    render.drawText(x, y - 40, "Take ownership of this car?", 1)
    render.drawText(x, y - 12, "Your customization saves to your computer and loads on this chip", 1)
    render.drawText(x, y + 16, "Y / Enter: take it        N / Backspace: not now", 1)
end
hook.add("drawhud", "nfsc_hud", function() for _ in next, NOJIT do end
    if state.prompt then drawPrompt(); return end
    if state.menu then local t0 = timer.systime(); state.menu:drawHud(); U.span("menu draw", t0); return end
    if riding() and view then state.post:drawVignette() end
    if state.hud and riding() and (state.level or 0) < 4 and cpuLoad() < LOAD_STOP then state.hud:draw() end
end)
-- the flares' inputs (nfsc_post.lua drawFlares / holoFlares), nil when the car isn't drawn
local function flareArgs() for _ in next, NOJIT do end
    if not state.info or not state.rend or not state.proxy or (state.level or 0) >= 4 then return nil end
    -- the render state that runs: the driver's while this client controls the car, else the watcher's
    local rend, c = state.rend, state.proxy
    if controlling() and state.rendDriver and state.sim then rend, c = state.rendDriver, state.sim.car end
    local v = c.body and c.body.vel or { 0, 0, 0 }
    local L = rend.pkt and rend.pkt.lightsOn or 0
    if barOn() then L = bit.bor(L, 0x7000) end
    return { pivot = state.pivot, off = not headOn(), L = L, B = rend.pkt and rend.pkt.lightsBroken or 0,
        t = timer.curtime() % 600, speed = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]), nos = c.engine and c.engine.nosOn >= 1 }
end
-- a client without this chip's HUD gets no 3D render hook (workshop Starfall: render.hud, default "HUD connected"), so
-- its flares are holograms placed in think (nfsc_post.lua holoFlares); with the HUD they're drawn in the hook
holoFlares = function() for _ in next, NOJIT do end
    if hasPermission("render.hud") then state.post:holoHide(); return end
    local a = flareArgs()
    if not a then state.post:holoHide(); return end
    if me and me:isValid() then local ok, f = pcall(me.getFOV, me); if ok and f and f > 0 then a.fov = f end end
    local ok, err = pcall(state.post.holoFlares, state.post, a)
    if not ok then state.post:holoHide(); if not state.holoFlareSaid then state.holoFlareSaid = true; say("flares (holograms) stopped: " .. errText(err)) end end
end
local function drawEffects(sky, sky3d) for _ in next, NOJIT do end
    if sky or sky3d then return end
    local a = flareArgs()
    if not a then return end
    state.post:drawFlares(a)
    if state.shadows and state.body and not state.far and state.origin then
        local ok, n = pcall(state.body.drawShadows, state.body, state.shadows, function(x, y, z) for _ in next, NOJIT do end return worldOf({ x, y, z }) end)
        if ok then state.shadowQuads = n else render.overrideBlend(false); state.shadows = nil; say("car shadow stopped: " .. errText(n)) end
    end
    local F = state.fx
    if F.P and not F.off and state.origin then
        local setup = render.getViewSetup()
        local a, o = setup.angles, state.origin
        local function w(x) for _ in next, NOJIT do end return { x[1], x[2], x[3] } end
        local vw = { eye = { (setup.origin[1] - o[1]) / UNITS, (setup.origin[2] - o[2]) / UNITS, (setup.origin[3] - o[3]) / UNITS },
            fwd = w(a:getForward()), right = w(a:getRight()), up = w(a:getUp()) }
        local trail = state.menu and "fx_trail3.png" or "fx_trail.png"           -- game state 3 in the menu, else 6
        local mats = { sprite = F.mats["fx.png"], trail = F.mats[trail], trailBlend = F.blend[trail] }
        local ok, n = pcall(F.P.draw, F.P, vw, mats, function(x, y, z) for _ in next, NOJIT do end return worldOf({ x, y, z }) end)
        if ok then state.fxQuads = n else render.overrideBlend(false); F.off = true; say("particle effects stopped (draw): " .. errText(n)) end
    end
end
hook.add("postdrawtranslucentrenderables", "nfsc_flares", function(_, sky, sky3d) for _ in next, NOJIT do end
    local t0 = timer.systime()
    drawEffects(sky, sky3d)
    U.span("effects", t0)
end)
hook.add("calcview", "nfsc_camera", function() for _ in next, NOJIT do end
    if state.menu and state.poseCur then
        local v = state.menu:view(state.poseCur, worldOf)
        if v then return v end
    end
    if view and riding() then return view end
end)
-- G: the customize menu (the driver's; the game's own key for it is the garage, here a key while seated)
-- The first G in a car no one owns asks Take Ownership (nfsc_sv.lua nfsc_claim; the NFSU2 chip's garage does the same);
-- "not now" opens the menu unsaved (asked again next G). An owned car's menu is its owner's alone.
local function ownerName() for _ in next, NOJIT do end
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end if p:isValid() and p:getSteamID() == state.takerId then return p:getName() end end
    return "a player who left"
end
hook.add("mouseWheeled", "nfsc_menu", function(d) for _ in next, NOJIT do end if state.menu then state.menu:wheel(d) end end)
hook.add("inputPressed", "nfsc_menu", function(k) for _ in next, NOJIT do end
    if not loaded then return end
    if state.prompt then
        if k == KEY.Y or k == KEY.ENTER then
            state.prompt, state.claiming = nil, true
            net.start("nfsc_claim")
            net.send()
        elseif k == KEY.N or k == KEY.BACKSPACE or k == KEY.G then
            state.prompt = nil
            state.menuWanted = true
        end
        return
    end
    -- C: the next camera view (0x486500 ids 0..4 bumper / hood / close / far / drift; mover vf20 0x47CC80)
    if k == KEY.C and not state.menu then
        local cam = riding() and state.rcam or state.cam
        if cam then state.view = (cam.view + 1) % 5; cam:setView(state.view) end
        return
    end
    if k == KEY.N and not state.menu and driving() then
        state.lightMode = ((state.lightMode or 0) + 1) % lightModes()
        net.start("nfsc_lights")
        net.writeUInt(state.lightMode, 8)
        net.send()
        return
    end
    if k ~= KEY.G then return end
    if state.menu then closeMenu()
    elseif state.menuWanted then state.menuWanted, state.menuLoader = false, nil
    elseif driving() then                                          -- think opens it (the loader's steps run there)
        if state.takerId == nil then if not state.claiming then state.prompt = true end
        elseif owning() then state.menuWanted = true
        else say("this car belongs to " .. ownerName()) end
    end
end)
net.receive("nfsc_rec", function() for _ in next, NOJIT do end
    local look = net.readData(net.readUInt(16))
    local n = net.readUInt(16)
    state.recBlob = net.readData(n)
    state.record = nil                                       -- decoded when this client opens the menu
    local L = Look.decodeLook(look)
    if loaded then queueLook(L) else state.pendingLook = L end
end)

-- No permission request: Starfall's client defaults allow everything this chip uses for its own owner and for anyone
-- else ("Anyone"; file.read only matters to the owner, calcview / drawhud run for whoever the server connects to the HUD).
-- A player who has restricted a permission sees the car without that part (downloads ask hasPermission first).
net.start("nfsc_hello")
net.send()
end
