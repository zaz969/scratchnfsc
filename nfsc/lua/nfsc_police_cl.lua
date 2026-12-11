--@name NFSC police client
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The police chip's client part. Police cars are AI only (nobody drives them):
--  * the cars' models depend on the heat (nfsc_police_ai.lua N.CARS): each is loaded when first wanted, a body no car
--    has used for MODEL_KEEP s is destroyed;
--  * the chip OWNER's client runs everything that thinks: the pursuit director and each car's driving
--    (nfsc_police_ai.lua) and each car's physics (nfsc_chassis.lua at the game's fixed 1/60 step, an AI car: the
--    game's direct steering, no player steering controller), its contacts (Source's world by traces; other police
--    cars; NFSC car chips through the main chip's nfsc_car / nfsc_bump protocol), and sends one snapshot of all cars
--    10x a second;
--  * every other client only draws: per car a proxy Car filled from the snapshots ~INTERP s behind, the render state
--    (lite: place and wheels) and the car draw at WATCH_TICK or slower with distance, the siren of the nearest cars.
--    Cars of one model share one built body (nfsc_police_draw.lua Inst), built plain (opts.plain: no cubemap, shine or
--    flares: the user materials are shared with the player's other chips).
-- Under CPU load (LEVELS / LOAD_STOP, below the car chip's, so that chip keeps its share) the police give way.
-- Frames as nfsc_cl.lua: physics (x right, y up, z forward, metres) -> W (x forward, y left, z up) = Source's axes;
-- world = origin + W * UNITS (origin: the chip).

return function(CONFIG) for _ in next, NOJIT do end
local U = require("nfsc_util.lua")
local NFSC = require("nfsc_chassis.lua")
local CAM = require("nfsc_camera.lua")
local R = require("nfsc_render.lua")
local DR = require("nfsc_draw.lua")
local Body = require("nfsc_body.lua")
local PD = require("nfsc_police_draw.lua")
local AI = require("nfsc_police_ai.lua")
local DL = require("nfsc_dl.lua")

local sqrt, abs, floor, atan2, min, max = math.sqrt, math.abs, math.floor, math.atan2, math.min, math.max
local UNITS = CONFIG.UNITS
local RAD_DEG = 180 / math.pi
local INTERP = 0.3              -- s behind the newest snapshot the watchers draw (snapshots every SNAP_EVERY steps)
local SNAP_EVERY = 6            -- sim steps per snapshot: 10 a second (half that under load)
local COP_BYTES = 42            -- a car's record in a snapshot (nfsc_police_sv.lua reads the positions)
local MODEL_KEEP = 30           -- s a model no car uses stays loaded
-- damage (CHIP DESIGN): a contact's closing speed v adds DMG_K (v - DMG_MIN)^2 / health; 1 = disabled. A car stands
-- about five rams at 15 m/s or two at 25 m/s, and no one hit takes more than HIT_MAX; walls count a quarter, other
-- police cars not at all (their formations touch all the time), the Rhino stands three times as much
local DMG_MIN, DMG_K, DMG_WALL, HIT_MAX, RHINO_HEALTH = 3, 1 / 700, 0.25, 0.7, 3
local WRECK_STAY = 6            -- s a disabled car stays at most (it goes sooner once the owner can't see it)
local WATCH_TICK = 1 / 30       -- a car's render tick near the eye (place and wheels); slower farther away
local BUILD_FAR = 350           -- m: a car farther than this from the eye is not drawn (its holograms go)
local BUILD_NEAR = 320          -- m: and comes back nearer than this (no flicker on the line)
-- load levels (share of the CPU quota used by all of the player's chips): 1 fewer rays and snapshots, 2 stopped and
-- far cars hold, 3 no backup cars; above LOAD_STOP the owner's police freeze. The car chip's are 0.6 .. 0.9.
local LOAD_STOP, LEVELS = 0.92, { 0.6, 0.7, 0.8, 0.86 }
local GCELL, GAGE = 0.6, 0.05   -- the ground planes' reuse: within one GCELL m square for GAGE s
local SIRENS = 2                -- sirens heard at once (bass channels: 20 per owner per machine, shared)

local me = player()
local OWNER = me == owner()
local state = {
    carOnly = nil, gen = nil, wantGen = nil, origin = nil, chipIdx = nil,
    arrived = {}, cops = {}, snaps = {}, suspects = {}, nfscCars = {}, simT = 0, steps = 0, level = 0,
    pstate = nil,
}
local report = { cops = {} }
if NFSC_MOCK then NFSC_MOCK.police = report; NFSC_MOCK.pstate = state end   -- (tools/sf_mock.py --chip police)

local function say(msg) for _ in next, NOJIT do end print("NFSC police: " .. msg) end
local function errText(e) for _ in next, NOJIT do end return type(e) == "table" and tostring(e.message or e[1] or e) or tostring(e) end
local failedSaid = {}
local function failed(what, e) for _ in next, NOJIT do end
    local m = errText(e)
    if string.find(m, "material", 1, true) and string.find(m, "limit", 1, true) or string.find(m, "maximum user materials", 1, true) then
        what, m = "materials", "material limit: your other chips use the rest (the police bodies need about 10); raise it in your console: sf_render_usermaterials_max_cl 128"
    end
    if not failedSaid[what] then failedSaid[what] = true; say(what .. ": " .. m) end
end

-- ------------------------------------------------------------------ frames
local function toW(v) for _ in next, NOJIT do end return { v[3], -v[1], v[2] } end
local function fromW(w) for _ in next, NOJIT do end return { -w[2], w[3], w[1] } end
local function worldOf(w) for _ in next, NOJIT do end local o = state.origin; return Vector(o[1] + w[1] * UNITS, o[2] + w[2] * UNITS, o[3] + w[3] * UNITS) end
local function wOf(v) for _ in next, NOJIT do end local o = state.origin; return { (v[1] - o[1]) / UNITS, (v[2] - o[2]) / UNITS, (v[3] - o[3]) / UNITS } end
local function axesToAngle(fx, fy, fz, lz, uz) for _ in next, NOJIT do end
    return Angle(atan2(-fz, sqrt(fx * fx + fy * fy)) * RAD_DEG, atan2(fy, fx) * RAD_DEG, atan2(lz, uz) * RAD_DEG)
end
local function v3cross(a, b) for _ in next, NOJIT do end return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function v3dot(a, b) for _ in next, NOJIT do end return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function rowx(v, R_) for _ in next, NOJIT do end
    return { v[1] * R_[1][1] + v[2] * R_[2][1] + v[3] * R_[3][1], v[1] * R_[1][2] + v[2] * R_[2][2] + v[3] * R_[3][2],
             v[1] * R_[1][3] + v[2] * R_[2][3] + v[3] * R_[3][3] }
end

-- ------------------------------------------------------------------ the world: ground and walls by traces
local filterIdx = {}
local function traceFilter(e) for _ in next, NOJIT do end
    if not e or not e:isValid() then return false end
    if filterIdx[e:entIndex()] then return false end
    if e:isPlayer() or e:isNPC() or e:isVehicle() then return false end
    local par = e.getParent and e:getParent()
    if par and par:isValid() and par:isVehicle() then return false end
    return true
end
local TraceGround = {}
TraceGround.__index = TraceGround
local gcache, gcacheAt = {}, 0
local function planeAt(c, p) for _ in next, NOJIT do end
    local n, hp = c.n, c.hp
    if not hp then return { n = { 0, 1, 0 }, d = -100 } end
    return { n = { n[1], n[2], n[3] }, d = n[1] * (hp[1] - p[1]) + n[2] * (hp[2] - p[2]) + n[3] * (hp[3] - p[3]) }
end
-- 5 queries per car per step: a plane traced in the same square a moment ago serves again
function TraceGround:query(p) for _ in next, NOJIT do end
    if CONFIG.GROUND == "flat" then return { n = { 0, 1, 0 }, d = 0 - p[2] } end
    local now = timer.realtime()
    if now - gcacheAt > 1 then gcache, gcacheAt = {}, now end
    local key = floor(p[1] / GCELL) * 1000003 + floor(p[3] / GCELL)
    local c = gcache[key]
    if c and now - c.at < GAGE and abs(p[2] - c.y) < 0.5 then return planeAt(c, p) end
    local w = toW(p)
    local tr = trace.line(worldOf({ w[1], w[2], w[3] + 1.0 }), worldOf({ w[1], w[2], w[3] - 6.0 }), traceFilter, MASK.SOLID)
    c = { at = now, y = p[2] }
    if tr and tr.Hit and not tr.StartSolid then
        local N = tr.HitNormal
        c.n, c.hp = fromW({ N[1], N[2], N[3] }), fromW(wOf(tr.HitPos))
    end
    gcache[key] = c
    return planeAt(c, p)
end
local ground = setmetatable({}, TraceGround)
-- W point -> the ground's W height under it (nil: none within 40 m down)
local function groundZ(pW) for _ in next, NOJIT do end
    if CONFIG.GROUND == "flat" then return 0 end
    local tr = trace.line(worldOf({ pW[1], pW[2], pW[3] + 3 }), worldOf({ pW[1], pW[2], pW[3] - 40 }), traceFilter, MASK.SOLID)
    if not tr or not tr.Hit or tr.StartSolid then return nil end
    return (tr.HitPos[3] - state.origin[3]) / UNITS
end
-- clear sight between two W points (the world only)
local function los(a, b) for _ in next, NOJIT do end
    local tr = trace.line(worldOf(a), worldOf(b), traceFilter, MASK.SOLID)
    return not (tr and tr.Hit)
end

-- ------------------------------------------------------------------ downloads (as nfsc_cl.lua)
local dl = DL.new({ base = CONFIG.BASE, store = state.arrived, cache = function() for _ in next, NOJIT do end return not OWNER and hasPermission("file.writeTemp") end, say = say,
    mayBig = U.mayBig, big = U.big, tries = 3, retryAfter = 5 })
local DATA_DIR = (string.match(CONFIG.BASE, "/([^/]+)/$") or "") .. "/"
if DATA_DIR == "/" then DATA_DIR = "" end
local function localFile(f) for _ in next, NOJIT do end if OWNER then return file.read("nfsc/" .. DATA_DIR .. f) or file.read("nfsc/" .. f) end end
local function want(f) for _ in next, NOJIT do end
    local got = state.arrived[f]
    if got then return got end
    local s = localFile(f)
    if s then state.arrived[f] = s; return s end
    if dl:get(f, 0) == false then error(f .. " didn't load (check CONFIG.BASE)") end
    return nil
end
local function wantQuiet(f) for _ in next, NOJIT do end local ok, s = pcall(want, f); if ok then return s end return nil end
local function prefetch(f, prio) for _ in next, NOJIT do end if not (state.arrived[f] or dl.ent[f] or dl.failed[f] or localFile(f)) then dl:get(f, prio) end end

-- ------------------------------------------------------------------ CPU
local function cpuLoad() for _ in next, NOJIT do end local mx = cpuMax(); return cpuTotalAverage() / (mx * (1 - 0.15 / (100 * mx)) / 0.9) end
local function loadLevel() for _ in next, NOJIT do end local l, lv = cpuLoad(), 0; for i, t in ipairs(LEVELS) do for _ in next, NOJIT do end if l > t then lv = i end end return lv end

-- ------------------------------------------------------------------ snapshots
-- u8 count, f32 sim time, then per car (40 bytes): slot u8, flags u8 (1 lightbar + siren, 2 headlights, 4 braking),
-- handbrake u8 (/255), steer s8 (/127), position 3 x f32 (physics, metres), quaternion 4 x i16 (/32767), velocity 3 x i16
-- (/100 m/s), suspension compression 4 x s8 (/800 m), wheel speed front / rear 2 x i16 (/50 rad/s), steer angle i16 (/1e4 rad)
local function q16(x, k) for _ in next, NOJIT do end local v = floor(x * k + 0.5); if v > 32767 then v = 32767 elseif v < -32767 then v = -32767 end return v end
local function writeSnaps(list, t) for _ in next, NOJIT do end
    net.writeUInt(#list * COP_BYTES + 5, 16)
    net.writeUInt(#list, 8)
    net.writeFloat(t)
    for _, cop in ipairs(list) do for _ in next, NOJIT do end
        local c = cop.car
        local b = c.body
        net.writeUInt(cop.slot, 8)
        net.writeUInt(cop.flags or 0, 8)
        net.writeUInt(U.clamp(floor(c.inp.handbrake * 255 + 0.5), 0, 255), 8)
        net.writeInt(U.clamp(floor(c.inp.steer * 127 + 0.5), -127, 127), 8)
        net.writeFloat(b.pos[1]); net.writeFloat(b.pos[2]); net.writeFloat(b.pos[3])
        for i = 1, 4 do for _ in next, NOJIT do end net.writeInt(q16(b.q[i], 32767), 16) end
        for i = 1, 3 do for _ in next, NOJIT do end net.writeInt(q16(b.vel[i], 100), 16) end
        for i = 1, 4 do for _ in next, NOJIT do end net.writeInt(U.clamp(floor(c.wheels[i].comp * 800 + 0.5), -127, 127), 8) end
        net.writeInt(q16(c:wSpeed(0), 50), 16); net.writeInt(q16(c:wSpeed(2), 50), 16)
        net.writeInt(q16(((c.ackL or 0) + (c.ackR or 0)) * 0.5, 10000), 16)
        net.writeUInt(cop.modelId, 8)
        net.writeUInt(floor(U.clamp(cop.dmg or 0, 0, 1) * 255), 8)
    end
end
local function readSnaps() for _ in next, NOJIT do end
    local n = net.readUInt(16)
    local cnt = net.readUInt(8)
    local t = net.readFloat()
    local out = { t = t, cars = {} }
    if cnt * COP_BYTES + 5 ~= n then return nil end
    for _ = 1, cnt do for _ in next, NOJIT do end
        local s = { slot = net.readUInt(8), flags = net.readUInt(8), handbrake = net.readUInt(8) / 255, steer = net.readInt(8) / 127,
            pos = { net.readFloat(), net.readFloat(), net.readFloat() }, q = {}, vel = {}, comp = {} }
        for i = 1, 4 do for _ in next, NOJIT do end s.q[i] = net.readInt(16) / 32767 end
        for i = 1, 3 do for _ in next, NOJIT do end s.vel[i] = net.readInt(16) / 100 end
        for i = 1, 4 do for _ in next, NOJIT do end s.comp[i] = net.readInt(8) / 800 end
        s.spinF, s.spinR = net.readInt(16) / 50, net.readInt(16) / 50
        s.ack = net.readInt(16) / 10000
        s.model = PD.MODELS[net.readUInt(8)]
        s.dmg = net.readUInt(8) / 255
        out.cars[s.slot] = s
    end
    return out
end
local function lerp(a, b, t) for _ in next, NOJIT do end return a + (b - a) * t end
local function applySnap(c, a, b, t) for _ in next, NOJIT do end
    local B = c.body
    B.pos = { lerp(a.pos[1], b.pos[1], t), lerp(a.pos[2], b.pos[2], t), lerp(a.pos[3], b.pos[3], t) }
    local d = a.q[1] * b.q[1] + a.q[2] * b.q[2] + a.q[3] * b.q[3] + a.q[4] * b.q[4]
    local sg = d < 0 and -1 or 1
    local q = {}
    for i = 1, 4 do for _ in next, NOJIT do end q[i] = lerp(a.q[i], sg * b.q[i], t) end
    local n = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
    for i = 1, 4 do for _ in next, NOJIT do end q[i] = q[i] / n end
    B.q, B.M = q, NFSC.quatToRows(q)
    B.vel = { lerp(a.vel[1], b.vel[1], t), lerp(a.vel[2], b.vel[2], t), lerp(a.vel[3], b.vel[3], t) }
    for i = 1, 4 do for _ in next, NOJIT do end
        local W = c.wheels[i]
        W.comp = lerp(a.comp[i], b.comp[i], t)
        W.w = i <= 2 and lerp(a.spinF, b.spinF, t) or lerp(a.spinR, b.spinR, t)
        W.locked, W.traction, W.vLat, W.slip = false, 0, 0, 0
    end
    c.ackL = lerp(a.ack, b.ack, t); c.ackR = c.ackL
    local bf = b.flags
    c.inp.brake = (bit.band(bf, 4) ~= 0) and 1 or 0
    c.inp.handbrake = lerp(a.handbrake, b.handbrake, t); c.inp.steer = lerp(a.steer, b.steer, t)
    c.engine.gear = 2
end

-- ------------------------------------------------------------------ the shared models
-- phys[car] = a car's physics (nfsc_chassis prepare); bodies[name] = its model: one shared Body (noShow, plain) and the
-- resting car it is built from. Each police car: its own Car (the sim's or a proxy), render state, draw info, pivot,
-- Inst. wanted[car] = loading.
local phys, bodies, wanted, loadFails = {}, {}, {}, {}
local prepared = {}                     -- physics ready, the body still to come
local siren = PD.Siren.new(wantQuiet, say)
local MODEL_ID = {}
for i, n in ipairs(PD.MODELS) do for _ in next, NOJIT do end MODEL_ID[n] = i end
local function bodyName(car) for _ in next, NOJIT do end return PD.BODY[car] or car end
-- true once a car of this model can be made; else it is asked for (loadStep)
local function ready(car) for _ in next, NOJIT do end
    if not car or loadFails[car] then return false end
    local ph, bo = phys[car], bodies[bodyName(car)]
    if ph and bo then bo.used = timer.realtime(); return true end
    if not wanted[car] then
        wanted[car] = true
        prefetch(car .. ".json", 1); prefetch(bodyName(car) .. ".dat", 1)
    end
    return false
end

local function newCopVisual(slot, car) for _ in next, NOJIT do end
    local cop = { slot = slot, flags = 0, wacc = 0, model = car, modelId = MODEL_ID[car], dmg = 0 }
    cop.pivot = holograms.create(worldOf({ 0, 0, -1000 }), Angle(), "models/hunter/blocks/cube025x025x025.mdl")
    cop.pivot:setNoDraw(true)
    cop.bodyRec = bodies[bodyName(car)]
    cop.inst = PD.Inst.new(cop.bodyRec.body, cop.pivot)
    return cop
end
local function attachCar(cop, car) for _ in next, NOJIT do end
    local body = cop.bodyRec.body
    cop.car = car
    cop.rend = R.CarRender.new(phys[cop.model], car)
    cop.rend.lite = true
    cop.info = DR.CarDrawInfo.new(body.body, phys[cop.model], { game = 6, allZones = true, fixedLod = true,
        ec = DR.ecRender(body.body, body.head.ec) })
end
local function dropCop(cop) for _ in next, NOJIT do end
    if cop.inst then cop.inst:drop() end
    if cop.pivot and cop.pivot:isValid() then cop.pivot:remove() end
    state.cops[cop.slot] = nil
end
-- ------------------------------------------------------------------ the owner: physics, contacts, AI
local CONTACT_E, CONTACT_MU, CONTACT_SLOP = 0.1, 0.3, 0.005
local CAR_E, CAR_MU = 0.2, 0.3
-- sweep points (x half extents, body frame): the 4 corners at mid height, the nose and tail, the 4 bottom corners
local SWEEP = { { -1, 0, 1 }, { 1, 0, 1 }, { -1, 0, -1 }, { 1, 0, -1 }, { 0, 0.3, 1 }, { 0, 0.3, -1 },
    { -1, 1, 1 }, { 1, 1, 1 }, { -1, 1, -1 }, { 1, 1, -1 } }
local function impulse(b, p, n, e, mu) for _ in next, NOJIT do end
    local cg = rowx(b.com, b.M)
    local r = { p[1] - (b.pos[1] + cg[1]), p[2] - (b.pos[2] + cg[2]), p[3] - (b.pos[3] + cg[3]) }
    local wr = v3cross(b.w, r)
    local vp = { b.vel[1] + wr[1], b.vel[2] + wr[2], b.vel[3] + wr[3] }
    local vn = v3dot(vp, n)
    if vn >= 0 then return 0 end
    local k = b.invMass + v3dot(n, v3cross(rowx(v3cross(r, n), b.Iinv), r))
    local j = -(1 + (e or CONTACT_E)) * vn / k
    local dw = rowx(v3cross(r, { n[1] * j, n[2] * j, n[3] * j }), b.Iinv)
    b.vel = { b.vel[1] + n[1] * j * b.invMass, b.vel[2] + n[2] * j * b.invMass, b.vel[3] + n[3] * j * b.invMass }
    b.w = { b.w[1] + dw[1], b.w[2] + dw[2], b.w[3] + dw[3] }
    local vt = { vp[1] - n[1] * vn, vp[2] - n[2] * vn, vp[3] - n[3] * vn }
    local tl = sqrt(v3dot(vt, vt))
    if tl > 1e-6 then
        local t = { vt[1] / tl, vt[2] / tl, vt[3] / tl }
        local kt = b.invMass + v3dot(t, v3cross(rowx(v3cross(r, t), b.Iinv), r))
        local jt = min(tl / kt, (mu or CONTACT_MU) * j)
        local dwt = rowx(v3cross(r, { t[1] * jt, t[2] * jt, t[3] * jt }), b.Iinv)
        b.vel = { b.vel[1] - t[1] * jt * b.invMass, b.vel[2] - t[2] * jt * b.invMass, b.vel[3] - t[3] * jt * b.invMass }
        b.w = { b.w[1] - dwt[1], b.w[2] - dwt[2], b.w[3] - dwt[3] }
    end
    return -vn
end
local function sweepPoints(car) for _ in next, NOJIT do end
    local b, h, out = car.body, car.dims, {}
    for i, q in ipairs(SWEEP) do for _ in next, NOJIT do end
        local o = rowx({ q[1] * h[1], (q[2] == 1 and -1 or q[2]) * h[2], q[3] * h[3] }, b.M)
        out[i] = { b.pos[1] + o[1], b.pos[2] + o[2], b.pos[3] + o[3] }
    end
    return out
end
-- the part of a contact's closing speed the suspect brought (its velocity toward the car), plus a fifth of the rest:
-- ramming hurts a police car far less than being rammed
local function brought(cop, svel, speed) for _ in next, NOJIT do end
    local b = cop.car.body
    local p = toW(b.pos)
    local sv = toW(svel[1])
    local dx, dy = p[1] - toW(svel[2])[1], p[2] - toW(svel[2])[2]
    local l = sqrt(dx * dx + dy * dy)
    local mine = l > 0.1 and U.clamp((sv[1] * dx + sv[2] * dy) / l, 0, speed) or 0
    return mine + 0.2 * (speed - mine)
end
local function shoveOf() for _ in next, NOJIT do end return state.dir and AI.N.AGGR[state.dir.heat].shove or 1 end
-- the director's clock (the AI compares contact times with it)
local function dirTime() for _ in next, NOJIT do end return state.dir and state.dir.t or 0 end
-- a car's damage from a contact at closing speed (the owner)
local function damage(cop, speed, scale) for _ in next, NOJIT do end
    if not cop or cop.wrecked or speed <= DMG_MIN then return end
    local now = timer.realtime()
    if now - (cop.dmgAt or -9) < 0.25 then return end          -- (a crash touches for several steps: counted once)
    cop.dmgAt = now
    local health = (CONFIG.COP_HEALTH or 1) * (cop.rhino and RHINO_HEALTH or 1)
    cop.dmg = min(1, cop.dmg + min(HIT_MAX, DMG_K * (speed - DMG_MIN) ^ 2 * (scale or 1)) / max(0.01, health))
    report.maxDamage = max(report.maxDamage or 0, cop.dmg)
    if cop.dmg >= 1 then
        cop.wrecked, cop.wreckAt = true, now
        report.wrecks = (report.wrecks or 0) + 1
        say((cop.rhino and "Rhino" or "police unit") .. " disabled")
    end
end

-- impacts: heard here and by everyone else
local hits = { at = 0 }
local function impact(speed, cop) for _ in next, NOJIT do end
    if speed < 2 then return end
    local now = timer.realtime()
    if now - hits.at < 0.25 then return end
    hits.at = now
    if cop and cop.ai then cop.ai.hitAt, cop.ai.hitV = now, speed end
    if net.getBytesLeft() > 300 and cop then
        local p = cop.car.body.pos
        local w = worldOf(toW(p))
        net.start("npol_hit"); net.writeUInt(U.clamp(floor(speed * 8), 0, 255), 8)
        net.writeFloat(w[1]); net.writeFloat(w[2]); net.writeFloat(w[3]); net.send()
    end
end
local function wallSweep(cop, from) for _ in next, NOJIT do end
    local car = cop.car
    local b = car.body
    local to = sweepPoints(car)
    local push, pn, top = 0, nil, 0
    for i = 1, #to do for _ in next, NOJIT do end
        local p0, p1 = from[i], to[i]
        local tr = trace.line(worldOf(toW(p0)), worldOf(toW(p1)), traceFilter, MASK.SOLID)
        if tr and tr.Hit and not tr.StartSolid and not (tr.HitNormal[3] > 0.7 and b.M[2][2] > 0.7) then
            local N = tr.HitNormal
            local n = fromW({ N[1], N[2], N[3] })
            local hp = fromW(wOf(tr.HitPos))
            local pen = -((p1[1] - hp[1]) * n[1] + (p1[2] - hp[2]) * n[2] + (p1[3] - hp[3]) * n[3])
            top = max(top, impulse(b, p1, n))
            if pen > push then push, pn = pen, n end
        end
    end
    if pn then
        local d = push + CONTACT_SLOP
        b.pos = { b.pos[1] + pn[1] * d, b.pos[2] + pn[2] * d, b.pos[3] + pn[3] * d }
    end
    if top > 0 then impact(top, cop); damage(cop, top, DMG_WALL) end
end

-- one car-sized trace over the frame's path: only a hit makes the steps' 10-point sweeps run
local function wallNear(cop, dt) for _ in next, NOJIT do end
    local b, h = cop.car.body, cop.car.dims
    if b.M[2][2] < 0.7 then return true end                   -- (tipped: the box below doesn't cover it)
    local r = (sqrt(h[1] * h[1] + h[3] * h[3]) + 0.2) * UNITS
    local a, v, t = toW(b.pos), toW(b.vel), dt + 0.02
    local tr = trace.hull(worldOf(a), worldOf({ a[1] + v[1] * t, a[2] + v[2] * t, a[3] + v[3] * t }),
        Vector(-r, -r, (0.3 - h[2]) * UNITS), Vector(r, r, (h[2] + 0.1) * UNITS), traceFilter, MASK.SOLID)
    return not tr or tr.Hit or tr.StartSolid
end

-- box against box (separating axes; nfsc_cl.lua COL.overlap): depth and normal from b to a
local function reach(M, h, n) for _ in next, NOJIT do end return h[1] * abs(v3dot(M[1], n)) + h[2] * abs(v3dot(M[2], n)) + h[3] * abs(v3dot(M[3], n)) end
local function overlap(apos, aM, ah, bpos, bM, bh) for _ in next, NOJIT do end
    local d = { apos[1] - bpos[1], apos[2] - bpos[2], apos[3] - bpos[3] }
    local rr = ah[1] + ah[2] + ah[3] + bh[1] + bh[2] + bh[3]
    if v3dot(d, d) > rr * rr then return end
    local best, bn, score = nil, nil, math.huge
    local function axis(x, bias) for _ in next, NOJIT do end
        local l = sqrt(v3dot(x, x))
        if l < 1e-4 then return true end
        local n = { x[1] / l, x[2] / l, x[3] / l }
        local s = v3dot(d, n)
        local o = reach(aM, ah, n) + reach(bM, bh, n) - abs(s)
        if o <= 0 then return false end
        if o * bias < score then score, best = o * bias, o; bn = s < 0 and { -n[1], -n[2], -n[3] } or n end
        return true
    end
    for i = 1, 3 do for _ in next, NOJIT do end if not axis(aM[i], 1) or not axis(bM[i], 1) then return end end
    for i = 1, 3 do for _ in next, NOJIT do end for j = 1, 3 do for _ in next, NOJIT do end if not axis(v3cross(aM[i], bM[j]), 1.05) then return end end end
    return best, bn
end
local function arm(b, p) for _ in next, NOJIT do end local cg = rowx(b.com, b.M); return { p[1] - b.pos[1] - cg[1], p[2] - b.pos[2] - cg[2], p[3] - b.pos[3] - cg[3] } end
local function kick(b, r, J) for _ in next, NOJIT do end
    local dw = rowx(v3cross(r, J), b.Iinv)
    b.vel = { b.vel[1] + J[1] * b.invMass, b.vel[2] + J[2] * b.invMass, b.vel[3] + J[3] * b.invMass }
    b.w = { b.w[1] + dw[1], b.w[2] + dw[2], b.w[3] + dw[3] }
end
-- two bodies (q: {pos, M, h, com, vel, w, invMass, Iinv}; invMass 0 = immovable): the impulse at their contact
-- (between the centres, pushed to a's surface); a takes its share, returned J for b (nil: apart / separating)
local function carHit(a, ah, q) for _ in next, NOJIT do end
    local depth, n = overlap(a.pos, a.M, ah, q.pos, q.M, q.h)
    if not depth then return end
    local share = q.invMass > 0 and 0.5 or 1
    if q.invMass == 0 then                                 -- an immovable stand-in box (a plain vehicle): pushed sideways only
        local l = sqrt(n[1] * n[1] + n[3] * n[3])
        if l < 1e-3 then return end
        n = { n[1] / l, 0, n[3] / l }
    end
    local dd = depth * share + CONTACT_SLOP
    a.pos = { a.pos[1] + n[1] * dd, a.pos[2] + n[2] * dd, a.pos[3] + n[3] * dd }
    -- the contact between the centres, at this car's centre height (no roll torque from boxes of other heights)
    local p = { (a.pos[1] + q.pos[1]) * 0.5, a.pos[2], (a.pos[3] + q.pos[3]) * 0.5 }
    local ra, rb = arm(a, p), arm(q, p)
    local wa, wb = v3cross(a.w, ra), v3cross(q.w, rb)
    local v = {}
    for i = 1, 3 do for _ in next, NOJIT do end v[i] = a.vel[i] + wa[i] - q.vel[i] - wb[i] end
    local vn = v3dot(v, n)
    if vn >= 0 then return end
    local function k(x) for _ in next, NOJIT do end
        local s = a.invMass + v3dot(x, v3cross(rowx(v3cross(ra, x), a.Iinv), ra))
        if q.invMass > 0 then s = s + q.invMass + v3dot(x, v3cross(rowx(v3cross(rb, x), q.Iinv), rb)) end
        return s
    end
    local j = -(1 + CAR_E) * vn / k(n)
    local J = { n[1] * j, n[2] * j, n[3] * j }
    local vt = { v[1] - n[1] * vn, v[2] - n[2] * vn, v[3] - n[3] * vn }
    local tl = sqrt(v3dot(vt, vt))
    if tl > 1e-6 then
        local t = { vt[1] / tl, vt[2] / tl, vt[3] / tl }
        local jt = min(tl / k(t), CAR_MU * j)
        J = { J[1] - t[1] * jt, J[2] - t[2] * jt, J[3] - t[3] * jt }
    end
    kick(a, ra, J)
    return { -J[1], -J[2], -J[3] }, p, n, -vn, dd
end

-- NFSC car chips on this client (the main chip's remote "nfsc_car"; a chip may answer one car or {cars = {...}})
local function nfscCars() for _ in next, NOJIT do end
    local now = timer.realtime()
    if state.nfscAt == now then return state.nfscCars end
    state.nfscAt = now
    local out, o = {}, state.origin
    local ok, res = pcall(hook.runRemote, nil, "nfsc_car")
    for _, r in ipairs(ok and res or {}) do for _ in next, NOJIT do end
        local q = r[1]
        if type(q) == "table" and q.id and q.p and q.M and q.h and q.id ~= state.chipIdx and not q.cars then
            q.pos = fromW({ (q.p[1] - o[1]) / UNITS, (q.p[2] - o[2]) / UNITS, (q.p[3] - o[3]) / UNITS })
            out[#out + 1] = q
        end
    end
    state.nfscCars = out
    return out
end
-- this chip's cars for the NFSC chips (they collide with them: nfsc_cl.lua COL)
hook.add("remote", "nfsc_car", function(sender, _, tag) for _ in next, NOJIT do end
    if tag ~= "nfsc_car" or sender == chip() or not state.origin then return end
    local now = timer.realtime()
    if state.replyAt == now then return state.reply end
    state.replyAt, state.reply = now, nil
    local list = {}
    for slot, cop in pairs(state.cops) do for _ in next, NOJIT do end
        local c = cop.car
        if c and cop.active and not cop.far then
            local b = c.body
            local p = worldOf(toW(b.pos))
            local sim = cop.sim ~= nil
            list[#list + 1] = { id = state.chipIdx, sub = slot, p = { p[1], p[2], p[3] }, M = b.M, h = c.dims, com = b.com, vel = b.vel,
                w = sim and b.w or { 0, 0, 0 }, invMass = b.invMass, Iinv = sim and b.Iinv or b:worldInvInertia() }
        end
    end
    if #list == 0 then return end
    -- the first car's fields too (a chip that doesn't read cars collides with that one)
    local r = { cars = list }
    for k, v in pairs(list[1]) do for _ in next, NOJIT do end r[k] = v end
    state.reply = r
    return r
end)
-- an NFSC car's half of a crash (npol_bump from the server: that chip, the police car's slot, 10 floats)
local bumpOnce = {}
net.receive("npol_bump", function() for _ in next, NOJIT do end
    local id, slot = net.readUInt(16), net.readUInt(8)
    local f = {}
    for i = 1, 10 do for _ in next, NOJIT do end f[i] = net.readFloat() end
    local cop = state.cops[slot]
    if not OWNER or not cop or not cop.sim then return end
    local now = timer.realtime()
    if now - (bumpOnce[id .. ":" .. slot] or -1) < 0.3 then return end
    for i = 1, 10 do for _ in next, NOJIT do end if f[i] ~= f[i] or abs(f[i]) > 1e6 then return end end
    local b = cop.car.body
    local J = { f[1], f[2], f[3] }
    if sqrt(v3dot(J, J)) * b.invMass > 60 then return end
    local p = { b.pos[1] + U.clamp(f[4], -5, 5), b.pos[2] + U.clamp(f[5], -5, 5), b.pos[3] + U.clamp(f[6], -5, 5) }
    kick(b, arm(b, p), J)
    b.pos = { b.pos[1] + U.clamp(f[7], -0.5, 0.5), b.pos[2] + U.clamp(f[8], -0.5, 0.5), b.pos[3] + U.clamp(f[9], -0.5, 0.5) }
    if cop.ai then cop.ai.rammedBy = id; cop.ai.hitAt = now; cop.ai.contactKey, cop.ai.contactAt = "nfsc:" .. id, dirTime() end
    impact(f[10], cop)
    damage(cop, f[10])
end)
local pendingBumps, bumpSent = {}, 0
local function flushBumps() for _ in next, NOJIT do end
    local now = timer.realtime()
    if now - bumpSent < 0.05 then return end
    local k, s = next(pendingBumps)
    if not k or net.getBytesLeft() < 300 then return end
    pendingBumps[k], bumpSent = nil, now
    net.start("npol_bump")
    net.writeUInt(s.id, 16)
    for _, v in ipairs({ s.J, s.off, s.push }) do for _ in next, NOJIT do end for i = 1, 3 do for _ in next, NOJIT do end net.writeFloat(v[i]) end end
    net.writeFloat(s.speed)
    net.send()
end

-- a plain vehicle can't be pushed from the client: the server gives it the hit's velocity (when the chip owner may)
local shovedAt = {}
local function shove(s, n, speed) for _ in next, NOJIT do end
    local now = timer.realtime()
    if speed < 2 or now - (shovedAt[s.key] or -9) < 0.3 or not (s.veh and s.veh > 0) or net.getBytesLeft() < 200 then return end
    shovedAt[s.key] = now
    local v = toW(n)                                        -- (n points from the suspect to the police car)
    local l = sqrt(v[1] * v[1] + v[2] * v[2])
    if l < 0.1 then return end
    local dv = min(14, speed * 0.6) * shoveOf() * CONFIG.UNITS
    net.start("npol_shove")
    net.writeUInt(s.veh, 16)
    net.writeFloat(-v[1] / l * dv); net.writeFloat(-v[2] / l * dv)
    net.send()
    report.shoves = (report.shoves or 0) + 1
end

-- one car's contacts after its integration: the world sweep, the other police cars, NFSC cars, plain vehicles
local function contacts(cop, from) for _ in next, NOJIT do end
    local car = cop.car
    local b = car.body
    if from then wallSweep(cop, from) end
    for _, o in pairs(state.cops) do for _ in next, NOJIT do end
        if o ~= cop and o.sim and o.active and o.slot > cop.slot then
            local ob = o.car.body
            local q = { pos = ob.pos, M = ob.M, h = o.car.dims, com = ob.com, vel = ob.vel, w = ob.w, invMass = ob.invMass, Iinv = ob.Iinv }
            local J, p, n, speed, dd = carHit(b, car.dims, q)
            if J then
                kick(ob, arm(ob, p), J)
                ob.pos = { ob.pos[1] - n[1] * dd, ob.pos[2] - n[2] * dd, ob.pos[3] - n[3] * dd }
                impact(speed, cop)
            end
        end
    end
    for _, q in ipairs(nfscCars()) do for _ in next, NOJIT do end
        local J, p, n, speed, dd = carHit(b, car.dims, q)
        if J then
            local key = q.id
            local s = pendingBumps[key]
            if not s then s = { id = q.id, J = { 0, 0, 0 }, speed = 0 }; pendingBumps[key] = s end
            local k = shoveOf()
            for i = 1, 3 do for _ in next, NOJIT do end s.J[i] = s.J[i] + J[i] * k end
            s.off = { p[1] - q.pos[1], p[2] - q.pos[2], p[3] - q.pos[3] }
            s.push = { -n[1] * dd, -n[2] * dd, -n[3] * dd }
            s.speed = max(s.speed, speed)
            bumpOnce[q.id .. ":" .. cop.slot] = timer.realtime()
            if cop.ai then cop.ai.contactKey, cop.ai.contactAt = "nfsc:" .. q.id, dirTime() end
            impact(speed, cop)
            damage(cop, brought(cop, { q.vel or { 0, 0, 0 }, q.pos }, speed))
        end
    end
    -- plain vehicles of suspects (not NFSC cars): immovable boxes (Starfall can't push another player's vehicle)
    for _, s in ipairs(state.suspects) do for _ in next, NOJIT do end
        if s.kind == "veh" and s.box then
            local J, _, n, speed = carHit(b, car.dims, s.box)
            if J then
                report.suspectHits = (report.suspectHits or 0) + (speed > 3 and 1 or 0)
                if cop.ai then cop.ai.contactKey, cop.ai.contactAt = s.key, dirTime() end
                impact(speed, cop)
                damage(cop, brought(cop, { s.box.vel, s.box.pos }, speed))
                shove(s, n, speed)
            end
        end
    end
end

-- a new police car at W point pW facing W yaw (radians), settled on the ground
local function spawnCop(pW, yaw, name, rhino) for _ in next, NOJIT do end
    if not ready(name) then return nil end
    local slot
    if rhino then slot = not state.cops[CONFIG.MAX_COPS + 1] and CONFIG.MAX_COPS + 1 or nil   -- (a place of its own)
    else for i = 1, CONFIG.MAX_COPS do for _ in next, NOJIT do end if not state.cops[i] then slot = i; break end end end
    if not slot then return nil end
    -- one car at a time (a car's holograms and physics set up at once are a frame spike beside the player's car)
    local now = timer.realtime()
    if now - (state.spawnedAt or -9) < 0.5 then return nil end
    for _, o in pairs(state.cops) do for _ in next, NOJIT do end if o.inst.job then return nil end end
    state.spawnedAt = now
    local ph = phys[name]
    local sim = NFSC.Sim.new(ph, { ground = ground, player = false })
    local c = sim.car
    local gz = groundZ(pW) or pW[3]
    local p = fromW({ pW[1], pW[2], gz })
    p[2] = p[2] + c:spawnHeight(0) + 0.05
    c.body.pos = p
    -- a turn of a about the physics up (y) takes forward (physics +z) to (sin a, 0, cos a) = W (cos yaw, sin yaw): a = -yaw
    local a = -yaw
    c.body.q = { 0, math.sin(a * 0.5), 0, math.cos(a * 0.5) }
    c.body.M = NFSC.quatToRows(c.body.q)
    c.body.Iinv = c.body:worldInvInertia()
    local cop = newCopVisual(slot, name)
    cop.sim, cop.active, cop.flags, cop.rhino = sim, true, 2, rhino or nil
    attachCar(cop, c)
    cop.ai = AI.newCar(slot)
    -- (copsuvl is the roadblock SUV, 50 km/h in the game: without roadblocks it chases as the patrol SUV)
    cop.ai.av = AI.N.AIVEH[name == "copsuvl" and "copsuvpatrol" or name] or AI.N.AIVEH.default
    cop.ai.maxSteer = (ph.attrs.tires.STEERING or 1) * AI.N.MAX_STEER_DEG * math.pi / 180
    report.spawned = (report.spawned or "") .. name .. (rhino and "(rhino)" or "") .. ","
    state.cops[slot] = cop
    sim.beforeIntegrate = function(car) for _ in next, NOJIT do end cop.from = cop.near and sweepPoints(car) or nil end
    sim.afterIntegrate = function() for _ in next, NOJIT do end contacts(cop, cop.from); cop.from = nil end
    cop.near = true
    return cop
end
local function despawnCop(cop) for _ in next, NOJIT do end dropCop(cop) end
-- a car already on the move (v m/s along its nose, wheels rolling with it)
local function launch(cop, v) for _ in next, NOJIT do end
    local c = cop.car
    local f = c.body.M[3]
    c.body.vel = { f[1] * v, f[2] * v, f[3] * v }
    for i = 1, 4 do for _ in next, NOJIT do end local W = c.wheels[i]; W.w = v / W.r end
end

-- what the AI sees of a car: W position, forward, left, velocity, speed
local function viewOf(cop) for _ in next, NOJIT do end
    local b = cop.car.body
    local M = b.M
    cop.p = toW(b.pos)
    cop.f = toW(M[3])
    cop.l = toW({ -M[1][1], -M[1][2], -M[1][3] })        -- (row 0 is the car's right)
    cop.v = toW(b.vel)
    cop.speed = sqrt(v3dot(cop.v, cop.v))
    cop.gear = cop.car.engine.gear
end

-- the suspects: the server's player list (5x a second) and the NFSC cars on this client
local plist, plistAt = {}, 0
net.receive("npol_targets", function() for _ in next, NOJIT do end
    local n = net.readUInt(8)
    local L = {}
    for _ = 1, n do for _ in next, NOJIT do end
        local t = { idx = net.readUInt(16), pos = net.readVector(), vel = net.readVector(), inVeh = net.readBool() }
        t.veh = net.readUInt(16)
        L[#L + 1] = t
    end
    plist, plistAt = L, timer.realtime()
end)
local prevPos = {}
local function updateSuspects(dt) for _ in next, NOJIT do end
    local out = {}
    local cars = nfscCars()
    for _, q in ipairs(cars) do for _ in next, NOJIT do end
        local M = q.M
        out[#out + 1] = { key = "nfsc:" .. q.id, kind = "nfsc", p = toW(q.pos), v = toW(q.vel or { 0, 0, 0 }), f = toW(M[3]),
            h = q.h, M = M, name = "NFSC car" }
    end
    for _, t in ipairs(plist) do for _ in next, NOJIT do end
        local ent = entity(t.idx)
        local pw = wOf(t.pos)
        local nearCar = false
        for _, s in ipairs(out) do for _ in next, NOJIT do end
            if s.kind == "nfsc" then local d = { s.p[1] - pw[1], s.p[2] - pw[2], s.p[3] - pw[3] }; if v3dot(d, d) < 16 then nearCar = true; s.ent = ent; s.name = ent and ent:isValid() and ent:getName() or s.name end end
        end
        local mine = t.idx == me:entIndex()
        local okTarget = not nearCar and (CONFIG.TARGET == "all" or t.inVeh) and (CONFIG.CHASE_OWNER or not mine)
        if okTarget then
            local v = { t.vel[1] / UNITS, t.vel[2] / UNITS, t.vel[3] / UNITS }
            local key = "ply:" .. t.idx
            local pp = prevPos[key]
            if pp and v3dot(v, v) < 0.01 and plistAt > pp.at then        -- (setPos-moved vehicles: speed from positions)
                local k = 1 / max(0.05, plistAt - pp.at)
                v = { (pw[1] - pp.p[1]) * k, (pw[2] - pp.p[2]) * k, (pw[3] - pp.p[3]) * k }
            end
            prevPos[key] = { p = pw, at = plistAt }
            local sp = sqrt(v[1] * v[1] + v[2] * v[2])
            local f = sp > 0.5 and { v[1] / sp, v[2] / sp, 0 } or { 1, 0, 0 }
            local s = { key = key, kind = t.inVeh and "veh" or "foot", p = pw, v = v, f = f, ent = ent, veh = t.veh,
                name = ent and ent:isValid() and ent:getName() or ("player " .. t.idx) }
            if t.inVeh then
                -- an immovable box for contacts: the vehicle's size, physics frame, facing its velocity
                local fp = fromW(f)
                local lp = fromW({ -f[2], f[1], 0 })
                s.box = { pos = fromW({ pw[1], pw[2], pw[3] + 0.7 }), M = { { -lp[1], -lp[2], -lp[3] }, { 0, 1, 0 }, fp }, h = { 0.95, 0.7, 2.3 },
                    com = { 0, 0, 0 }, vel = fromW(v), w = { 0, 0, 0 }, invMass = 0, Iinv = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } } }
            end
            out[#out + 1] = s
        end
    end
    for _, s in ipairs(out) do for _ in next, NOJIT do end if s.kind == "nfsc" and not CONFIG.CHASE_OWNER and s.ent == me then s.skip = true end end
    local keep = {}
    for _, s in ipairs(out) do for _ in next, NOJIT do end
        if not s.skip then s.speed = sqrt(v3dot(s.v, s.v)); keep[#keep + 1] = s end
    end
    state.suspects = keep
end

-- the AI's world (nfsc_police_ai.lua env)
local FLOOR_Z = 0.7                                        -- a surface this level is ground (a hill), not a wall
local function ray(a, b) for _ in next, NOJIT do end                                   -- clear way between two W points (walls, props)
    local tr = trace.line(worldOf(a), worldOf(b), traceFilter, MASK.SOLID)
    return not (tr and tr.Hit and (tr.StartSolid or tr.HitNormal[3] < FLOOR_Z))
end
-- a car-wide way between two W points (a box 2.2 m wide, 1 m tall, from the points up): route shortcuts
local HULL_MIN, HULL_MAX = Vector(-1.1 * UNITS, -1.1 * UNITS, 0), Vector(1.1 * UNITS, 1.1 * UNITS, 1.0 * UNITS)
local function rayWide(a, b) for _ in next, NOJIT do end
    local tr = trace.hull(worldOf(a), worldOf(b), HULL_MIN, HULL_MAX, traceFilter, MASK.SOLID)
    return not (tr and (tr.StartSolid or (tr.Hit and tr.HitNormal[3] < FLOOR_Z)))
end
local env = {
    los = los, ground = groundZ, say = say, ray = ray, rayWide = rayWide,
    spawn = function(pW, yaw, name, rhino) for _ in next, NOJIT do end return spawnCop(pW, yaw, name, rhino) end,
    ready = ready, launch = launch,
    despawn = function(cop) for _ in next, NOJIT do end despawnCop(cop) end,
    eye = function() for _ in next, NOJIT do end return wOf(eyePos()) end,
    home = function() for _ in next, NOJIT do end return { 0, 0, 0 } end,
    nav = false,                                           -- the map has a navmesh (npol_setup): routes from the server
    loadText = function() for _ in next, NOJIT do end return string.format("CPU %d%% (level %d)", floor(cpuTotalAverage() / cpuMax() * 100), state.level) end,
}

-- navmesh routes and spawn spots (nfsc_police_nav.lua on the server): asked for here, answered by npol_route
local navSeq, navWant, spotWant = 0, {}, {}
local function navAsk(kind, slot, a, b) for _ in next, NOJIT do end
    if net.getBytesLeft() < 200 then return nil end
    navSeq = (navSeq + 1) % 256
    net.start("npol_route")
    net.writeUInt(kind, 8); net.writeUInt(slot, 8); net.writeUInt(navSeq, 8)
    net.writeVector(worldOf(a)); net.writeVector(worldOf(b))
    net.send()
    report.navAsked = (report.navAsked or 0) + 1
    return navSeq
end
-- a route for a car to W point goal (the newest asked for wins)
function env.askRoute(cop, goal) for _ in next, NOJIT do end
    local seq = navAsk(0, cop.slot, cop.p, goal)
    if seq then navWant[cop.slot] = { seq = seq, goal = { goal[1], goal[2], goal[3] }, cop = cop } end
end
-- a car spawned at the navmesh spot nearest W point q (facing yaw); then(cop) once it is there
function env.askSpot(q, yaw, andThen, name, rhino) for _ in next, NOJIT do end
    local seq = navAsk(1, 0, q, q)
    if seq then spotWant[seq] = { q = { q[1], q[2], q[3] }, yaw = yaw, andThen = andThen, name = name, rhino = rhino } end
    return seq ~= nil
end
net.receive("npol_route", function() for _ in next, NOJIT do end
    local kind, slot, seq, n = net.readUInt(8), net.readUInt(8), net.readUInt(8), net.readUInt(8)
    local pts = {}
    for i = 1, n do for _ in next, NOJIT do end pts[i] = wOf(net.readVector()) end
    if not OWNER then return end
    if kind == 1 then
        local w = spotWant[seq]
        spotWant[seq] = nil
        if not w then return end
        report.navSpots = (report.navSpots or 0) + (n > 0 and 1 or 0)
        local cop = spawnCop(n > 0 and pts[1] or w.q, w.yaw, w.name, w.rhino)  -- (no area near: where the ground was found)
        if w.andThen then w.andThen(cop) end
        return
    end
    local w = navWant[slot]
    if not w or w.seq ~= seq then return end
    navWant[slot] = nil
    local cop = state.cops[slot]
    if cop ~= w.cop or not cop.ai then return end
    report.navRoutes = (report.navRoutes or 0) + 1
    if n == 0 then report.navFailed = (report.navFailed or 0) + 1 end
    cop.ai.route = { pts = n > 0 and pts or nil, i = 1, goal = w.goal, at = timer.curtime(), failed = n == 0 }
end)

-- the pursuit state for everyone (heat, the suspect, meters): sent when it changes, at most 4x a second
local function sendState(dir) for _ in next, NOJIT do end
    local st = dir:status()
    local key = st.heat .. ":" .. st.mode .. ":" .. floor(st.bust * 50) .. ":" .. floor(st.evade * 50) .. ":" .. st.cops .. ":" .. (st.name or "")
    local now = timer.realtime()
    if key == state.stateKey or now - (state.stateAt or 0) < 0.25 or net.getBytesLeft() < 400 then return end
    state.stateKey, state.stateAt = key, now
    state.pstate = st
    local name = string.sub(st.name or "", 1, 40)
    net.start("npol_state")
    net.writeUInt(6 + #name, 16)
    net.writeUInt(st.heat, 8); net.writeUInt(st.mode, 8)
    net.writeUInt(floor(U.clamp(st.bust, 0, 1) * 255), 8); net.writeUInt(floor(U.clamp(st.evade, 0, 1) * 255), 8)
    net.writeUInt(st.cops, 8); net.writeUInt(#name, 8)
    net.writeData(name, #name)
    net.send()
end
net.receive("npol_state", function() for _ in next, NOJIT do end
    local n = net.readUInt(16)
    local st = { heat = net.readUInt(8), mode = net.readUInt(8), bust = net.readUInt(8) / 255, evade = net.readUInt(8) / 255, cops = net.readUInt(8) }
    local ln = net.readUInt(8)
    st.name = ln > 0 and net.readData(ln) or ""
    local _ = n
    state.pstate = st
end)

-- the owner's commands (!cops ... in chat)
net.receive("npol_cmd", function() for _ in next, NOJIT do end
    local cmd = net.readString()
    if not OWNER or not state.dir then return end
    local ok, msg = pcall(state.dir.command, state.dir, cmd, env, state.suspects)
    say(ok and (msg or "ok") or ("command failed: " .. errText(msg)))
end)

-- one owner frame: suspects, the director, each car's driving and physics, snapshots
local function ownerFrame(dt) for _ in next, NOJIT do end
    if not state.dir then
        local first = CONFIG.CAR or AI.N.CARS[U.clamp(floor(CONFIG.HEAT or 1), 1, 5)][1][1]
        if not ready(first) then return end
        state.dir = AI.Director.new(CONFIG, {})
        state.timer = NFSC.FrameTimer.new(phys[first].exe.consts)
    end
    local dir = state.dir
    local lv = state.level
    env.level, env.slow = lv, lv >= 1 and 2 or 1
    if cpuLoad() > LOAD_STOP then flushBumps(); return end    -- (the police freeze: the car chip needs the time)
    updateSuspects(dt)
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end if cop.sim then viewOf(cop) end end
    dir:update(dt, timer.curtime(), state.cops, state.suspects, env)
    local fdt = state.timer:tick(dt)
    state.simT = state.simT + fdt
    local steps0, held, eye = nil, false, wOf(eyePos())
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end
        local sim = cop.sim
        local hold = false
        if sim and lv >= 2 and cop.p and not cop.rhino then   -- under load: stopped cars hold still
            hold = cop.speed < 0.3 and (cop.ai.throttle or 0) == 0
            held = held or hold
        end
        if sim and not hold then
            local inp, ai = sim.car.input, cop.ai
            inp.throttle, inp.brake, inp.steer, inp.handbrake = ai.throttle or 0, ai.brake or 0, ai.steer or 0, ai.handbrake or 0
            inp.nos = 0
            if cop.wrecked then                                -- (disabled: coasts, then stops; lights and siren off)
                inp.throttle, inp.steer = 0, 0
                inp.brake, inp.handbrake = 0, cop.speed and cop.speed < 6 and 1 or 0
                ai.mode, ai.siren = "wrecked", false
                cop.flags = 8
                local gone = timer.realtime() - cop.wreckAt
                if gone > WRECK_STAY or (gone > 2 and cop.p and not los(eye, { cop.p[1], cop.p[2], cop.p[3] + 1 })) then cop.gone = true end
            else
                cop.flags = (ai.siren and 1 or 0) + 2 + ((inp.brake > 0.1) and 4 or 0)
            end
            -- on its side or roof for 3 s (the game's TooDamaged / reset): the car goes, the director sends another
            local up = sim.car.body.M[2][2]
            if up < 0.4 then cop.flipT = (cop.flipT or 0) + dt else cop.flipT = 0 end
            if cop.flipT > 3 then cop.gone = true end
            if sim.car.body.vel[2] < -30 then cop.gone = true end   -- (falling: through the world, or off it)
            local n0 = sim.time
            if CONFIG.GROUND ~= "flat" then cop.near = wallNear(cop, fdt) else cop.near = false end
            sim:advance(fdt)
            if not steps0 and sim.time ~= n0 then steps0 = floor((sim.time - n0) / sim.dt + 0.5) end
        end
    end
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end if cop.gone then despawnCop(cop) end end
    flushBumps()
    local s = dir.suspect
    if NFSC_MOCK and dir.mode == 1 and s and s.p then
        for _, cop in pairs(state.cops) do for _ in next, NOJIT do end
            if cop.sim and cop.p and not cop.wrecked then
                local x, y = cop.p[1] - s.p[1], cop.p[2] - s.p[2]
                local d = sqrt(x * x + y * y)
                report.nS = (report.nS or 0) + 1
                report.sumDist = (report.sumDist or 0) + d
                report.sumSpeed = (report.sumSpeed or 0) + cop.speed
                if d < 8 then report.nNear = (report.nNear or 0) + 1 end
                if cop.speed < 3 and s.speed > 10 then report.nStuck = (report.nStuck or 0) + 1 end
            end
        end
    end
    if not steps0 and held then steps0 = floor(fdt * 60 + 0.5) end   -- (all held: the snapshots go on)
    if steps0 then
        local every = SNAP_EVERY * (lv >= 1 and 2 or 1)
        state.steps = state.steps + steps0
        if state.steps >= every then
            state.steps = state.steps % every
            local list = {}
            for _, cop in pairs(state.cops) do for _ in next, NOJIT do end if cop.sim then list[#list + 1] = cop end end
            if net.getBytesLeft() > #list * COP_BYTES + 400 then
                net.start("npol_snap")
                writeSnaps(list, state.simT)
                net.send(nil, true)
                report.snapBytes = (report.snapBytes or 0) + #list * COP_BYTES + 7
            end
        end
    end
    sendState(dir)
end

-- ------------------------------------------------------------------ the watchers: snapshots played back
local snaps = {}                                           -- the last 16, oldest first
net.receive("npol_snap", function() for _ in next, NOJIT do end
    if OWNER then return end
    local s = readSnaps()
    if not s then return end
    if #snaps > 0 and s.t <= snaps[#snaps].t then return end
    snaps[#snaps + 1] = s
    while #snaps > 16 do for _ in next, NOJIT do end table.remove(snaps, 1) end
end)
local function watcherFrame(dt) for _ in next, NOJIT do end
    if #snaps == 0 then return end
    local target = snaps[#snaps].t - INTERP
    local pt = state.playT
    if not pt or abs(target - pt) > 1 then pt = target else pt = pt + dt + (target - pt) * 0.05 end
    state.playT = pt
    local a, b = snaps[1], snaps[1]
    for i = 1, #snaps - 1 do for _ in next, NOJIT do end
        if snaps[i].t <= pt and pt <= snaps[i + 1].t then a, b = snaps[i], snaps[i + 1]; break end
        if snaps[i + 1].t < pt then a, b = snaps[i + 1], snaps[i + 1] end
    end
    local t = b.t > a.t and U.clamp((pt - a.t) / (b.t - a.t), 0, 1) or 0
    local seen = {}
    for slot, sb in pairs(b.cars) do for _ in next, NOJIT do end
        local sa = a.cars[slot] or sb
        seen[slot] = true
        local cop = state.cops[slot]
        if cop and cop.model ~= sb.model then dropCop(cop); cop = nil end   -- (the slot has another car now)
        if not cop and ready(sb.model) then
            cop = newCopVisual(slot, sb.model)
            attachCar(cop, NFSC.Car.new(phys[sb.model], { ground = ground, player = false }))
            state.cops[slot] = cop
        end
        if cop then
            cop.active, cop.missT = true, nil
            cop.flags, cop.dmg = sb.flags, sb.dmg
            if sa.model ~= sb.model then sa = sb end
            applySnap(cop.car, sa, sb, t)
        end
    end
    for slot, cop in pairs(state.cops) do for _ in next, NOJIT do end
        if not seen[slot] then
            cop.missT = cop.missT or timer.realtime()
            if timer.realtime() - cop.missT > 1 then dropCop(cop) end
        end
    end
end

-- ------------------------------------------------------------------ drawing (every client)
local holoBudget = 0
local function eyeView() for _ in next, NOJIT do end
    local vw = { id = 1, min = phys[next(phys)].render.draw.VIEW_MIN, dt = timer.frametime() }
    local o, ang, fov = eyePos(), eyeAngles(), 90
    local ok, setup = pcall(render.getViewSetup)
    if ok and setup then o, ang, fov = setup.origin, setup.angles, setup.fov or 90 end
    vw.camPos = wOf(o)
    local fw = ang:getForward()
    vw.camFwd = { fw[1], fw[2], fw[3] }
    local w = render.getResolution and select(1, render.getResolution()) or 1920
    vw.F = (floor(w) / 2) / math.tan(math.rad(fov) / 2)
    return vw
end
local function poseOf(M) for _ in next, NOJIT do end return { p = { M[13], M[14], M[15] }, f = { M[1], M[2], M[3] }, l = { M[5], M[6], M[7] }, u = { M[9], M[10], M[11] } } end
local function nrm(v) for _ in next, NOJIT do end local l = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]); if l == 0 then return v end return { v[1] / l, v[2] / l, v[3] / l } end
local function mix(a, b, t) for _ in next, NOJIT do end return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
local function blendPose(a, b, t) for _ in next, NOJIT do end
    if not a then return b end
    return { p = mix(a.p, b.p, t), f = nrm(mix(a.f, b.f, t)), l = nrm(mix(a.l, b.l, t)), u = nrm(mix(a.u, b.u, t)) }
end
local function lightsOf(cop) for _ in next, NOJIT do end
    local L = cop.rend.pkt and cop.rend.pkt.lightsOn or 0
    L = bit.band(L, bit.bnot(7))
    if bit.band(cop.flags, 2) ~= 0 then L = bit.bor(L, 7) end
    return L
end
local function drawCops(dt, frameDt) for _ in next, NOJIT do end
    local eye = wOf(eyePos())
    local vw = nil
    -- nearest first: the hologram allowance goes to the cars the player sees best
    local order = {}
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end
        if cop.active and cop.car then
            local p = toW(cop.car.body.pos)
            local d = { p[1] - eye[1], p[2] - eye[2], p[3] - eye[3] }
            cop.dist = sqrt(v3dot(d, d))
            order[#order + 1] = cop
        end
    end
    table.sort(order, function(x, y) for _ in next, NOJIT do end return x.dist < y.dist end)
    local lv = state.level
    for _, cop in ipairs(order) do for _ in next, NOJIT do end
        if cop.dist > (cop.far and BUILD_NEAR or BUILD_FAR) then
            cop.far = true
            cop.inst:drop(); cop.poseCur = nil
        else
            cop.far = false
            -- the render tick: WATCH_TICK near, every 2nd past 60 m, every 4th past 150 m; x (load level + 1)
            local interval = WATCH_TICK * (cop.dist > 150 and 4 or cop.dist > 60 and 2 or 1) * (lv + 1)
            cop.wacc = cop.wacc + frameDt
            if cop.wacc >= interval or not cop.poseCur then
                local tdt = min(cop.wacc, 4 * interval)
                cop.wacc = cop.wacc % interval
                local rend = cop.rend
                rend.frameDt = tdt
                rend:simStep(tdt); rend:worldUpdate(tdt); rend:update(tdt)
                vw = vw or eyeView()
                local list = DR.draw(cop.info, vw, rend)
                if #list > 0 then
                    local M = rend.block.M
                    for _, e in ipairs(list) do for _ in next, NOJIT do end if e.wheel == nil and e.tip == nil and e.slot ~= 0x2D then M = e.matrix; break end end
                    cop.posePrev, cop.poseCur = cop.poseCur, poseOf(M)
                    cop.list, cop.Md = list, M
                end
            end
            if cop.poseCur then
                local P = blendPose(cop.posePrev, cop.poseCur, U.clamp(cop.wacc / interval, 0, 1))
                cop.pivot:setPos(worldOf(P.p))
                cop.pivot:setAngles(axesToAngle(P.f[1], P.f[2], P.f[3], P.l[3], P.u[3]))
                if cop.list then cop.inst:think(cop.list, cop.Md, lightsOf(cop)) end
            end
        end
    end
    local holos = 0
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end holos = holos + (cop.inst and cop.inst:count() or 0) end
    holoBudget = holos
end

-- the sirens, apart from the drawing (a car not drawn under load still sounds). The SIRENS nearest cars with their
-- siren on; a car playing counts 20 % nearer, so two cars changing places don't restart the sound.
local function sirenFrame() for _ in next, NOJIT do end
    local S = siren
    local eye = wOf(eyePos())
    local list, pos = {}, {}
    for slot, cop in pairs(state.cops) do for _ in next, NOJIT do end
        if cop.active and cop.car and bit.band(cop.flags, 1) ~= 0 then
            local p = toW(cop.car.body.pos)
            local d = { p[1] - eye[1], p[2] - eye[2], p[3] - eye[3] }
            local dist = sqrt(v3dot(d, d))
            if dist * UNITS < PD.SIREN_FAR then
                pos[slot] = worldOf(p)
                list[#list + 1] = { slot = slot, rank = dist * (S.ch[slot] and 0.8 or 1) }
            end
        end
    end
    table.sort(list, function(x, y) for _ in next, NOJIT do end return x.rank < y.rank end)
    local wanted = {}
    for i = 1, min(SIRENS, #list) do for _ in next, NOJIT do end wanted[list[i].slot] = pos[list[i].slot] end
    S:frame(wanted, timer.realtime())
    for slot, ch in pairs(S.ch) do for _ in next, NOJIT do end                             -- (one in its grace time still follows its car)
        if not wanted[slot] and pos[slot] and ch.snd and ch.snd:isValid() then ch.snd:setPos(pos[slot]) end
    end
end

-- the lightbars of the cars with their siren on (apart from the drawing, as the sirens)
local function lampFrame() for _ in next, NOJIT do end
    local left, right = PD.flash(timer.curtime())
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end
        local on = cop.active and bit.band(cop.flags, 1) ~= 0
        cop.inst:flash(cop.bodyRec.lamps, on and left, on and right, failed)
    end
end

-- ------------------------------------------------------------------ the pursuit display (HUD connected: the owner)
hook.add("drawhud", "npol_hud", function() for _ in next, NOJIT do end
    local st = state.pstate
    if not st or st.mode == 0 then return end
    local w, h = render.getResolution()
    local x, y = floor(w / 2), 60
    render.setRGBA(0, 0, 0, 150)
    render.drawRectFast(x - 160, y - 8, 320, OWNER and 70 or 58)
    render.setRGBA(255, 255, 255, 255)
    local modes = { "PURSUIT", "COOLDOWN", "BUSTED", "EVADED" }
    render.drawText(x, y, (modes[st.mode] or "") .. "  HEAT " .. st.heat .. "  UNITS " .. st.cops .. (st.name ~= "" and ("  " .. st.name) or ""), 1)
    if OWNER then render.drawText(x + 156, y + 36, "CPU " .. floor(cpuTotalAverage() / cpuMax() * 100) .. "%", 2) end
    -- the bust (red, from the middle to the left) / evade (green, to the right) meter, as Carbon's pursuit bar
    local bx, by, bw = x - 140, y + 22, 280
    render.setRGBA(60, 60, 60, 200); render.drawRectFast(bx, by, bw, 14)
    render.setRGBA(220, 40, 40, 255); render.drawRectFast(bx + bw / 2 - st.bust * bw / 2, by, st.bust * bw / 2, 14)
    render.setRGBA(40, 200, 60, 255); render.drawRectFast(bx + bw / 2, by, st.evade * bw / 2, 14)
end)

-- ------------------------------------------------------------------ setup, load, hooks
net.receive("npol_setup", function() for _ in next, NOJIT do end
    local only, gen = net.readString(), net.readUInt(16)
    local o = net.readVector()
    state.origin = { o[1], o[2], o[3] }
    state.chipIdx = net.readUInt(16)
    env.nav = net.readBool() and CONFIG.NAVMESH ~= false
    filterIdx = { [state.chipIdx] = true }
    state.carOnly, state.wantGen = only ~= "" and only or nil, gen
end)
net.start("npol_hello")
net.send()

-- one wanted car's physics and, if no other car shares it, its body: a frame each (a spike beside the player's car)
local function loadCar(car) for _ in next, NOJIT do end
    local bn = bodyName(car)
    local ph = prepared[car]
    if not ph then
        local pj = want(car .. ".json")
        if not pj or not U.mayBig("json", #pj) then return false end
        ph = NFSC.prepare(U.big("json", #pj, json.decode, pj, true))
        local X = ph.camera.exe
        CAM.setTables({ consts = X.consts, asin_tbl = X.asin_tbl, asin_levels = X.asin_levels, atan0 = ph.exe.atan0 })
        prepared[car] = ph
        state.arrived[car .. ".json"] = nil
        if not bodies[bn] then return false end
    end
    if not bodies[bn] then
        local dat = want(bn .. ".dat")
        if not dat or not U.mayBig("json", #dat * 0.01) then return false end
        local body = Body.new(dat, { units = UNITS, name = "pol_" .. bn, noShow = true, plain = true, texScale = CONFIG.TEX_SCALE })
        -- the build's draw list: a resting car of this model (a car of its own, never shown)
        local rest = NFSC.Car.new(ph, { ground = NFSC.FlatGround.new(0), player = false })
        rest.body.pos = { 0, rest:spawnHeight(0), 0 }
        local restRend = R.CarRender.new(ph, rest); restRend.lite = true
        bodies[bn] = { name = bn, body = body, phys = ph, restRend = restRend, used = timer.realtime(),
            restInfo = DR.CarDrawInfo.new(body.body, ph, { game = 6, allZones = true, fixedLod = true, ec = DR.ecRender(body.body, body.head.ec) }),
            lamps = PD.lampSpots(bn, UNITS) }
        report.lampSpots = #bodies[bn].lamps
        state.arrived[bn .. ".dat"] = nil
    end
    phys[car], prepared[car] = ph, nil
    say(car .. " loaded")
    return true
end
local function loadStep() for _ in next, NOJIT do end
    local car = next(wanted)
    if not car then return end
    local ok, done = pcall(loadCar, car)
    if not ok then
        loadFails[car], wanted[car] = true, nil
        say("load failed (" .. car .. "): " .. errText(done))
    elseif done then wanted[car] = nil end
end
-- bodies no car has used for a while go (their materials and render targets with them)
local function freeModels() for _ in next, NOJIT do end
    local now = timer.realtime()
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end cop.bodyRec.used = now end
    for bn, bo in pairs(bodies) do for _ in next, NOJIT do end
        if now - bo.used > MODEL_KEEP and next(bodies, next(bodies)) ~= nil then
            pcall(bo.body.destroy, bo.body)
            bodies[bn] = nil
            for car in pairs(phys) do for _ in next, NOJIT do end if bodyName(car) == bn then phys[car] = nil end end
            return
        end
    end
end
local function unloadAll() for _ in next, NOJIT do end
    for _, cop in pairs(state.cops) do for _ in next, NOJIT do end pcall(dropCop, cop) end
    state.cops = {}
    for _, bo in pairs(bodies) do for _ in next, NOJIT do end pcall(bo.body.destroy, bo.body) end
    phys, bodies, wanted, loadFails, prepared = {}, {}, {}, {}, {}
    state.dir = nil
    pcall(siren.destroy, siren)
end

-- a shared body is built from its resting car's draw list (paced by Body:think; nothing shown by it)
local function buildTick(bo) for _ in next, NOJIT do end
    local rr = bo.restRend
    if not bo.restList then
        rr.frameDt = 1 / 60
        rr:simStep(1 / 60); rr:worldUpdate(1 / 60); rr:update(1 / 60)
        local vw = { id = 1, min = bo.phys.render.draw.VIEW_MIN, dt = 1 / 60, camPos = { -6, 3, 1.5 }, camFwd = { 1, 0, 0 }, F = 960 }
        local list = DR.draw(bo.restInfo, vw, rr)
        if #list == 0 then return end
        local M = rr.block.M
        for _, e in ipairs(list) do for _ in next, NOJIT do end if e.wheel == nil and e.tip == nil and e.slot ~= 0x2D then M = e.matrix; break end end
        bo.restList, bo.restMd = list, M
    end
    bo.body:think(bo.restList, bo.restMd, nil, 7)
    if not bo.counted and bo.body.current and bo.body.painted and not bo.body.copy then
        bo.counted = true
        local m, r = bo.body:resources()
        say(bo.name .. " body: " .. m .. " materials, " .. r .. " render targets")
    end
end

hook.add("think", "npol_cl", function() for _ in next, NOJIT do end
    if not state.origin then return end
    if state.wantGen ~= state.gen then
        unloadAll(); state.gen = state.wantGen
        ready(state.carOnly or AI.N.CARS[U.clamp(floor(CONFIG.HEAT or 1), 1, 5)][1][1])
        prefetch("snd/siren_mb.abk.dat", 2)
    end
    dl:pump()
    loadStep()
    if next(phys) == nil then return end
    state.level = loadLevel()
    local dt = timer.frametime()
    PD.beginFrame()
    if cpuLoad() < LOAD_STOP or OWNER then
        for _, bo in pairs(bodies) do for _ in next, NOJIT do end                          -- (one body a frame: building is the heavy part)
            if (bo.after or 0) < 120 then
                local ok, err = pcall(buildTick, bo)
                if not ok then failed("body", err) end
                if bo.counted then bo.after = (bo.after or 0) + 1 end
                break
            end
        end
    end
    if OWNER then
        local ok, err = pcall(ownerFrame, dt)
        if not ok then
            local m = errText(err)
            if m ~= state.aiErr then state.aiErr = m; say("AI error: " .. m) end
            state.dir = nil
        end
    else watcherFrame(dt) end
    freeModels()
    pcall(sirenFrame)
    local lampOk, lampErr = pcall(lampFrame)
    if not lampOk then failed("lightbar", lampErr) end
    if cpuLoad() < 0.9 then
        local ok, err = pcall(drawCops, dt, dt)
        if not ok and not state.drawSaid then state.drawSaid = true; say("drawing: " .. errText(err)) end
    end
    -- report (the mock)
    report.cops = {}
    report.onRoute = 0
    report.holograms = holoBudget
    report.level = state.level
    report.sirenStarts = siren.starts or 0
    report.loaded = true
    report.built = true
    local names = {}
    for bn, bo in pairs(bodies) do for _ in next, NOJIT do end names[#names + 1] = bn; if not bo.body.current then report.built = false end end
    table.sort(names)
    report.bodies = table.concat(names, "+")
    for slot, cop in pairs(state.cops) do for _ in next, NOJIT do end
        local c = cop.car
        local p = c and toW(c.body.pos) or { 0, 0, 0 }
        local lamps = 0
        for _, l in ipairs(cop.inst.lamp or {}) do for _ in next, NOJIT do end if l.on then lamps = lamps + 1 end end
        local r = { slot = slot, x = floor(p[1] * 10) / 10, y = floor(p[2] * 10) / 10, z = floor(p[3] * 10) / 10,
            speed = c and floor(sqrt(v3dot(c.body.vel, c.body.vel)) * 10) / 10 or 0, flags = cop.flags,
            model = cop.model, dmg = floor((cop.dmg or 0) * 100), lampsOn = lamps, lampHolos = #(cop.inst.lamp or {}),
            holos = cop.inst and cop.inst:count() or 0, far = cop.far and 1 or 0 }
        if cop.ai then r.mode = cop.ai.mode; r.thr = cop.ai.throttle; r.steer = cop.ai.steer; r.brake = cop.ai.brake end
        if cop.ai and cop.ai.onRoute and timer.curtime() - cop.ai.onRoute < 0.5 then report.onRoute = report.onRoute + 1 end
        report.cops[#report.cops + 1] = r
    end
    local st = state.dir and state.dir:status() or state.pstate
    if st then report.heat, report.mode, report.bust, report.evade, report.units, report.suspect = st.heat, st.mode, st.bust, st.evade, st.cops, st.name end
    report.suspects = #state.suspects
end)

hook.add("renderoffscreen", "npol_cl", function() for _ in next, NOJIT do end
    for _, bo in pairs(bodies) do for _ in next, NOJIT do end
        local ok, err = pcall(bo.body.offscreen, bo.body)
        if not ok then failed("paint", err) end
    end
end)

hook.add("removed", "npol_cl", function() for _ in next, NOJIT do end
    pcall(unloadAll)
    pcall(dl.clear, dl)
    pcall(U.gcNudge, U.slice(0.005))
end)
end
