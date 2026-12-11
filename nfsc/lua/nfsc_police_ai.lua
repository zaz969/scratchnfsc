--@name NFSC police AI
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The police chip's pursuit AI. It runs on the chip owner's client and is plain Lua with no Starfall calls: the world
-- comes through env. Notes on the game's AI (addresses, values, confidence): chassis_port/police/POLICE_AI.md.
--
-- What follows the game:
--  * one car's driving: the AIVehicle steering 0x417C10 (gain 1: its divisor isn't identified), the on/off pedals
--    0x409B10, AIActionRam's catch-up speed band 0x40C5E0 with the car's aivehicle multipliers, the aim point
--    (slot + lead x 0.7 + 1 s, 0x415D30 / 0x4161F0), the off-road turn-speed limit 0x42E5E0;
--  * the formations of AIPursuit 0x449820 / 0x444100: their slot offsets, the heat's CopFormations picks alternating
--    with the default spread;
--  * the bust meter, the sight test 0x418C70, evade -> cooldown -> evaded (evadetimeout), the heat's growth, the cars
--    per heat (NumPatrolCars), the spawn interval, backup spawning behind the suspect, the despawn distances, and the
--    lightbar on in a pursuit and off at a bust.
--
-- CHIP DESIGN (GMod has no road network, which the game's actions follow):
--  * cars drive straight at points: there is no path following, and only stuck recovery (the game's GetUnstuck
--    action, simplified);
--  * a speeding or crashing suspect seen by a patrol car starts the pursuit;
--  * patrols wander round the chip;
--  * there are no roadblocks, spikes or helicopters; of the support strategies only HeavySupport's head-on SUV
--    (the Rhino, driven by Dir:rhino);
--  * when the suspect is slow the catch-up band's cap gets a floor (see FLOOR below).
--
-- Frames: W metres (x forward, y left, z up) round the chip. A car's steer input: + = right.

local sqrt, abs, min, max, atan2, floor, cos, sin, asin = math.sqrt, math.abs, math.min, math.max, math.atan2, math.floor, math.cos, math.sin, math.asin
local function clamp(x, a, b) for _ in next, NOJIT do end if x < a then return a elseif x > b then return b end return x end

local AI = {}

-- ------------------------------------------------------------------ NUMBERS (POLICE_AI.md; per heat 1..5)
local N = {
    BUST_SPEED = 15 / 3.6,           -- pursuitlevels BustSpeed (km/h)
    BUST_RADIUS = 15,                -- m, horizontal, |dz| < 1.5
    BUST_UP = 1, BUST_DOWN = 2, BUST_FULL = 5,
    SIGHT = 151,                     -- m (0x418C70; near = 151 at heat)
    FOV_COS = -0.3,                  -- AIVehicleCopCar ctor
    IN_SIGHT = 7,                    -- s since the last sight: still in sight
    COOL_GATE = 2.5,                 -- s (+0x188)
    EVADE_TIMEOUT = { 45, 60, 75, 90, 120 },
    TIME_PER_HEAT = { 120, 120, 120, 120, 600 },
    PATROL_CARS = { 3, 3, 3, 4, 5 }, -- NumPatrolCars: the cars a pursuit grows to (capped by CONFIG.MAX_COPS)
    SPAWN_EVERY = { 5, 5, 5, 3, 2 }, -- TimeBetweenCopSpawn
    DEFAULT_HOLD = { 5, 5, 5, 4, 3 },-- pursuitlevels +0xC8: the default formation's time
    FORMATIONS = {                   -- CopFormations {type, duration, weight}
        { { 3, 40, 100 } },
        { { 2, 40, 100 } },
        { { 2, 40, 25 }, { 1, 40, 60 }, { 3, 40, 20 }, { 6, 40, 40 } },
        { { 1, 40, 50 }, { 2, 40, 50 }, { 6, 40, 30 }, { 3, 40, 50 } },
        { { 3, 40, 50 }, { 2, 40, 50 }, { 1, 40, 50 }, { 6, 40, 50 } },
    },
    BOXIN_TIME = 20,
    -- slots (lateral x: + = the target's right, longitudinal z: + = ahead), in fill order
    SLOTS = {
        [1] = { { 4, -2.7 }, { -4, -2.7 } },                                          -- PIT
        [2] = { { 0, 14 }, { 3.5, 0 }, { -3.5, 0 }, { 0, -7.5 } },                    -- box-in
        [3] = { { 0, 14 }, { 2.5, 14 }, { -2.5, 14 }, { 5, 14 }, { -5, 14 } },        -- rolling block
        [4] = { { 0, -13 }, { 3.5, -13 }, { -3.5, -13 }, { 0, -17 }, { 3.5, -17 }, { -3.5, -17 } },   -- follow
        [6] = { { -3, 0 }, { -3, 5 }, { -3, -5 } },                                   -- side line
        [7] = { { 0, -13 }, { 0, 13 }, { -3.5, -13 }, { 3.5, 13 }, { 3.5, -13 }, { -3.5, 13 } },      -- default spread
    },
    RAMS = { [1] = true, [2] = true, [3] = true },   -- formations whose goal is AIGoalRam / AIGoalPit: contact
    -- aivehicle per car: AccelerationMultiplier, TopSpeedMultiplier, MaxSpeed (km/h)
    AIVEH = {
        copmidsize = { 3, 1.6, 330 }, copmidsizeint = { 3, 1.6, 330 }, copghost = { 3, 1.2, 350 }, copgto = { 3, 1.25, 380 },
        copgtoghost = { 3, 1.3, 420 }, copsporthench = { 3, 1.4, 450 }, copsport = { 3, 2.0, 500 },
        copsportghost = { 3, 1.5, 490 }, copsuvpatrol = { 3, 1.2, 420 }, copsuv = { 3, 0.5, 50 }, copsuvl = { 3, 0.5, 50 },
        copcross = { 2, 2.0, 500 }, default = { 3, 1.0, 200 },
    },
    ACCEL = 3,                        -- m/s^2: accel(T) of the band (an interface value, not identified)
    FLOOR = 30,                       -- m/s: CHIP DESIGN, the band's cap never under this (the game's other actions
                                      -- drive the roads at their own speeds while the suspect is slow or far)
    PATROL_SPEED = 13,                -- m/s (CHIP DESIGN)
    BACKUP_DIST = 90,                 -- m behind the suspect (CHIP DESIGN: the game's spawn ring wasn't found)
    BACKUP_TURN = 0.1667,             -- rad (0x43A360)
    SPAWN_GAP = 40,                   -- m from every other car (0x41DDC0)
    DESPAWN_PURSUIT = 600, DESPAWN_OTHER = 375, DESPAWN_AHEAD = 75,
    STUCK_TIME = 0.9, REVERSE_TIME = 1.1,
    SPIN_SPEED = 20, TURN_SPEED = 12, -- m/s: target behind: brake above SPIN, handbrake slide above TURN, else full lock
    END_LINGER = 5,
    GRACE = 15,                       -- s after a bust / evade before the same suspect can start a pursuit (CHIP DESIGN)
    MAX_STEER_DEG = 45,               -- x tires STEERING = the car's full lock (nfsc_chassis.lua Car:steering)
    -- navmesh routes (CHIP DESIGN: GMod's navmesh stands in for Carbon's road network; nfsc_police_nav.lua)
    ROUTE_ASK = 1,                    -- s between a car's route requests at least
    ROUTE_RETRY = 3,                  -- s after a failed route before asking again (the fallback drives meanwhile)
    ROUTE_REACH = 5,                  -- m: a route point counts as reached
    ROUTE_LOST = 2,                   -- s without sight of its next point: the car asks again
    ROUTE_FAR = 60,                   -- m from its next point: off the route
    NAV_FAR = 35,                     -- m: farther than this from the suspect, unseen or blocked: by route
    NAV_REGOAL = 25,                  -- m the suspect moves from a route's end before a new route
    CORNER_FAST = 30, CORNER_SLOW = 9, -- m/s through a route point on a straight / at a right angle
    CORNER_DECEL = 6,                 -- m/s^2: braking for the next route point
    LOST_AGAIN = 15, LOST_PAUSE = 10, -- a route lost twice within LOST_AGAIN s (the navmesh's way is blocked by what it
                                      -- doesn't know: props, fences): no routes for LOST_PAUSE s
    NAV_FAILS = 3,                    -- failed patrol routes in a row: the car patrols without routes for NAV_OFF s
    NAV_OFF = 20,
    -- pursuitlevels heat_01..05 `cops` {car, count, chance %}: which cars a pursuit of that heat brings
    CARS = {
        { { "copmidsize", 5, 100 } },
        { { "copghost", 5, 80 }, { "copsuvl", 2, 60 } },
        { { "copgto", 8, 80 }, { "copsuvl", 2, 60 } },
        { { "copgtoghost", 7, 80 }, { "copsuvpatrol", 3, 60 } },
        { { "copsporthench", 10, 80 }, { "copsuvpatrol", 3, 50 } },
    },
    -- how hard they go, per heat (CHIP DESIGN, but ram = the heat's pursuitlevels c146fc03 and collapse =
    -- CollapseSpeed km/h): in the ramming formations the band's top speed (tm), acceleration (am) and MaxSpeed (cap)
    -- factors, the chance a car rams rather than holds its slot, how far through the PIT pushes (x the slot's side)
    -- and for how long, and from heat 4 the close cars aim at the car itself
    -- attack = the share of the cars (the nearest) that go for the car itself instead of a formation slot; close =
    -- how much faster than it they come in (m/s); back = s off after a hit before the next; turn = the least speed
    -- (m/s) the turn limit leaves them; search = m/s while it is out of sight; ahead = every how many backups come
    -- from in front; shove = how hard a hit pushes it
    AGGR = {
        { tm = 1.0, am = 1.0, cap = 1.0, ram = 0.5, collapse = 58, push = 2.5, pit = 1.5,
          attack = 0, close = 6, back = 1.5, turn = 11, search = 22, ahead = 0, shove = 0.8 },
        { tm = 1.1, am = 1.25, cap = 1.05, ram = 0.6, collapse = 68, push = 2.7, pit = 1.7,
          attack = 0.34, close = 9, back = 1.2, turn = 13, search = 26, ahead = 0, shove = 0.9 },
        { tm = 1.2, am = 1.5, cap = 1.1, ram = 0.8, collapse = 78, push = 2.9, pit = 1.9,
          attack = 0.67, close = 13, back = 0.9, turn = 16, search = 32, ahead = 3, shove = 1.1 },
        { tm = 1.25, am = 1.65, cap = 1.2, ram = 0.9, collapse = 88, push = 3.2, pit = 2.0,
          attack = 1, close = 17, back = 0.6, turn = 19, search = 40, ahead = 2, shove = 1.3 },
        { tm = 1.3, am = 1.8, cap = 1.3, ram = 1.0, collapse = 96, push = 3.5, pit = 2.2,
          attack = 1, close = 22, back = 0.45, turn = 22, search = 48, ahead = 2, shove = 1.6 },
    },
    TOP = 110,                        -- m/s: no police car is asked to go faster
    AHEAD_DIST = { 150, 110, 80 },    -- m: a backup from in front, the first with ground
    LAG_FAR = 130, LAG_TIME = 3,      -- a car this far (m) for this long, unseen, is taken out for a fresh one
    LAG_GONE = 230,                   -- (this far: seen or not)
    STUCK_UNSEEN = 3, STUCK_GONE = 6, -- s without getting anywhere in a pursuit: goes (unseen / seen or not)
    -- the Rhino: the heat's HeavySupport record of type 3 (support03..05) {chance %, seconds between tries}
    HEAVY = { [3] = { 20, 20 }, [4] = { 35, 30 }, [5] = { 35, 30 } },
    RHINO_CAR = "copsuv",
    RHINO_DIST = { 320, 260, 200, 150, 110, 80 },   -- m ahead of the suspect, the first with ground (maps are small)
    RHINO_RUN = 30,                   -- s: gives up
    RHINO_LEAVE = 8, RHINO_GONE = 25, -- s after its run: goes once unseen / goes anyway
}
AI.N = N

-- ------------------------------------------------------------------ one car
function AI.newCar(slot) for _ in next, NOJIT do end
    return { slot = slot, mode = "patrol", throttle = 0, brake = 0, steer = 0, handbrake = 0, siren = false,
        stuck = 0, reverse = 0, band = 0, seen = 99, wp = nil, av = N.AIVEH.default }
end

-- drive the car (its view: p, f, l, v, speed, gear) toward W point aim at desired speed vd (m/s)
local function drive(cop, aim, vd, dt, maxSteer) for _ in next, NOJIT do end
    local a = cop.ai
    local dx, dy = aim[1] - cop.p[1], aim[2] - cop.p[2]
    local dist = sqrt(dx * dx + dy * dy)
    local fx, fy = cop.f[1], cop.f[2]
    local fl = sqrt(fx * fx + fy * fy)
    if fl > 1e-6 then fx, fy = fx / fl, fy / fl end
    local vf = cop.v[1] * fx + cop.v[2] * fy
    a.throttle, a.brake, a.handbrake = 0, 0, 0
    -- stuck: backing out (the game's GetUnstuck, simplified: brake held = the automatic gearbox reverses)
    if a.reverse > 0 then
        a.reverse = a.reverse - dt
        local cr = dist > 1e-6 and (fx * dy - fy * dx) / dist or 0
        a.brake, a.steer = 1, cr > 0 and 1 or -1
        return dist
    end
    -- 0x417C10: the signed angle to the target over the full lock; behind (dot < -0.2): full lock
    local s, behind = 0, false
    if dist > 1e-6 then
        local cr = (fx * dy - fy * dx) / dist               -- + = the target is to the left
        local dt_ = (fx * dx + fy * dy) / dist
        s = asin(clamp(cr, -1, 1)) / (a.maxSteer or maxSteer)
        if dt_ < -0.2 then                                  -- (one side until it is round: no dithering dead astern)
            if not a.side or abs(cr) > 0.3 then a.side = cr >= 0 and 1 or -1 end
            s, behind = a.side, true
        else a.side = nil end
    end
    if cop.gear == 0 then s = -s end
    a.steer = clamp(-s, -1, 1)                              -- (+ steer = right)
    -- 0x42E5E0's turn-speed limit: the angle between the velocity and the way to go
    local sp = cop.speed
    if sp > 1 and dist > 1 then
        local c = (cop.v[1] * dx + cop.v[2] * dy) / (sp * dist)
        vd = min(vd, max(a.turnMin or 11.11, 125 - 263.9 * (1 - c) * sp / dist))
    end
    -- 0x409B10: the pedals. The chassis' automatic gearbox reverses on the brake at a standstill and brakes on the
    -- throttle while rolling back (InputPlayer), so a stop holds the handbrake once slow and rolling back takes throttle.
    -- CHIP DESIGN for a target behind: the chassis barely moves with throttle + handbrake from rest, so a slow car
    -- drives round on full lock; the handbrake slide only at speed
    if behind then
        if vf > N.SPIN_SPEED then a.brake = 1
        elseif vf > N.TURN_SPEED then a.throttle, a.handbrake = 1, 1
        else a.throttle = 1 end
    elseif vf < -1 then a.throttle = 1
    elseif vd < 0.5 then if vf > 1 then a.brake = 1 else a.handbrake = 1 end
    elseif vf <= vd then a.throttle = 1
    elseif vf - vd > 2.5 or vd < 5 then if vf > 1 then a.brake = 1 else a.handbrake = 1 end end
    -- stuck: wanting to go and slow, or crawling with no way forward (a wall)
    if (a.throttle > 0.5 or vd > 3) and (abs(vf) < 2 or (abs(vf) < 4 and a.blocked)) then a.stuck = a.stuck + dt else a.stuck = 0 end
    if a.stuck > N.STUCK_TIME then a.stuck = 0; a.reverse = N.REVERSE_TIME end
    return dist
end
AI.drive = drive

-- 0x42E5E0's wall avoidance (a ray ahead of min(|v| + 10, 80) m; the game blends its avoidance into the seek vector):
-- a blocked way to the aim turns it to the nearest clear direction (rays every 30 degrees, 5x a second per car)
local AVOID_TRY = { 0, 0.5236, -0.5236, 1.0472, -1.0472, 1.5708, -1.5708, 2.3562, -2.3562 }
local function avoid(cop, aim, env, now) for _ in next, NOJIT do end
    local a = cop.ai
    local dx, dy = aim[1] - cop.p[1], aim[2] - cop.p[2]
    local d = sqrt(dx * dx + dy * dy)
    if d < 1 or not env.ray then return aim end
    if a.avoidAt and now - a.avoidAt < 0.2 * (env.slow or 1) then
        if not a.avoidTurn or a.avoidTurn == 0 then return aim end
    else
        a.avoidAt = now
        local L = min(min(cop.speed + 10, 80), d)
        local ux, uy = dx / d, dy / d
        local from = { cop.p[1], cop.p[2], cop.p[3] + 0.5 }
        a.avoidTurn, a.blocked = nil, false
        for i, k in ipairs(AVOID_TRY) do for _ in next, NOJIT do end
            local c, s_ = cos(k), sin(k)
            local ex, ey = ux * c - uy * s_, ux * s_ + uy * c
            if env.ray(from, { from[1] + ex * L, from[2] + ey * L, from[3] }) then a.avoidTurn = k; break end
            if i == 1 then a.blocked = true end
        end
        a.avoidTurn = a.avoidTurn or 0
        a.avoidL = L
        if a.avoidTurn == 0 then return aim end
    end
    local ux, uy = dx / d, dy / d
    local k = a.avoidTurn
    local c, s_ = cos(k), sin(k)
    local L = a.avoidL or 20
    return { cop.p[1] + (ux * c - uy * s_) * L, cop.p[2] + (ux * s_ + uy * c) * L, aim[3] }
end
AI.avoid = avoid

-- a navmesh route to W point goal (env.nav: the map has one): the point to drive at and the speed for the corner
-- there, or nil (no route yet, none, or done: the caller drives straight at its goal, the fallback). Asks the server
-- for a route when there is none, the goal moved regoal m from the route's end, or the car lost the route.
local function d2_(a, b) for _ in next, NOJIT do end local x, y = a[1] - b[1], a[2] - b[2]; return x * x + y * y end
local function routeAim(cop, goal, env, now, regoal) for _ in next, NOJIT do end
    if not env.nav or not env.askRoute then return nil end
    local a = cop.ai
    if now < (a.navPause or 0) then return nil end
    local r = a.route
    if r and now - (r.used or now) > 1 then r.lost = true end   -- (not followed for a while: stale)
    if r then r.used = now end
    local need
    if not r or r.lost then need = true
    elseif r.failed then need = now - r.at > N.ROUTE_RETRY
    else need = d2_(r.goal, goal) > regoal * regoal or (r.done and d2_(cop.p, goal) > 400) end
    if need and now - (a.routeAsk or -9) > N.ROUTE_ASK then a.routeAsk = now; env.askRoute(cop, goal) end
    if not r or not r.pts or r.lost or r.done then return nil end
    local pts, i = r.pts, r.i
    local R2 = N.ROUTE_REACH * N.ROUTE_REACH
    while i <= #pts and d2_(cop.p, pts[i]) < R2 do for _ in next, NOJIT do end i = i + 1 end
    -- 4x a second: skip ahead to the farthest of the next 3 points in a clear line; lost when the next is hidden
    local every = 0.25 * (env.slow or 1)                   -- (env.slow: 2 under CPU load)
    if now - (r.seeAt or -9) >= every then
        r.seeAt = now
        local from = { cop.p[1], cop.p[2], cop.p[3] + 0.6 }
        local function clear(q) for _ in next, NOJIT do end return env.ray(from, { q[1], q[2], q[3] + 0.6 }) end
        local wide = env.rayWide or env.ray                 -- (shortcuts as wide as the car: no clipped corners)
        for j = min(#pts, i + 3), i + 1, -1 do for _ in next, NOJIT do end if wide(from, { pts[j][1], pts[j][2], pts[j][3] + 0.6 }) then i = j; break end end
        if i <= #pts and not clear(pts[i]) then r.lostT = (r.lostT or 0) + every else r.lostT = 0 end
        if r.lostT > N.ROUTE_LOST or (i <= #pts and d2_(cop.p, pts[i]) > N.ROUTE_FAR * N.ROUTE_FAR) then
            r.lost = true
            if now - (a.lostAt or -99) < N.LOST_AGAIN then a.navPause, a.route = now + N.LOST_PAUSE, nil end
            a.lostAt = now
            return nil
        end
    end
    r.i = i
    if i > #pts then r.done = true; return nil end
    -- the corner at this point: its turn sets the speed through it; braking distance to it
    local q, nx = pts[i], pts[i + 1]
    local dx, dy = q[1] - cop.p[1], q[2] - cop.p[2]
    local d = sqrt(dx * dx + dy * dy)
    local vcap = 99
    if nx and d > 0.5 then
        local bx, by = nx[1] - q[1], nx[2] - q[2]
        local lb = sqrt(bx * bx + by * by)
        if lb > 0.5 then
            local c = (dx * bx + dy * by) / (d * lb)
            local vc = N.CORNER_SLOW + (N.CORNER_FAST - N.CORNER_SLOW) * max(0, c)
            vcap = sqrt(vc * vc + 2 * N.CORNER_DECEL * d)
        end
    end
    a.onRoute = now
    return q, vcap
end
AI.routeAim = routeAim

-- 0x40C5E0: the catch-up band toward the target speed T, capped at M
local function band(a, T, M, A, dt) for _ in next, NOJIT do end
    local s = a.band or 0
    if s > T then local e = s - T; s = s - e * min(1, (0.72 * e) ^ 2 * dt) end
    s = min(max(s, T) + A * dt, M)
    a.band = s
    return s
end

-- ------------------------------------------------------------------ the director
local Dir = {}
Dir.__index = Dir
AI.Director = Dir

-- display modes: 0 none, 1 pursuit, 2 cooldown, 3 busted, 4 evaded
function Dir.new(CONFIG, o) for _ in next, NOJIT do end
    local self = setmetatable({ C = CONFIG, maxSteer = (o.maxSteer or 1) * N.MAX_STEER_DEG * math.pi / 180,
        formSeq = 0, heat = clamp(CONFIG.HEAT or 1, 1, 5), heatF = clamp(CONFIG.HEAT or 1, 1, 5), mode = 0, suspect = nil,
        bust = 0, T = 0, t = 0, pursuitT = 0, spawnAt = 0, endAt = nil, patrolAt = 0, stopped = false, forced = nil,
        form = 7, formAt = 0, formDefault = true, lastSeen = nil, cops = {} }, Dir)
    return self
end

function Dir:status() for _ in next, NOJIT do end
    local n = 0
    for _, c in pairs(self.cops) do for _ in next, NOJIT do end if c.p and not c.wrecked then n = n + 1 end end
    local ev = 0
    if self.mode == 2 then ev = self.T / N.EVADE_TIMEOUT[self.heat] elseif self.mode == 1 then ev = self.T / N.IN_SIGHT * 0.15 end
    return { heat = self.heat, mode = self.mode, bust = self.bust / N.BUST_FULL, evade = clamp(ev, 0, 1), cops = n,
        name = self.suspect and self.suspect.name or "", form = self.form }
end

local function d2(a, b) for _ in next, NOJIT do end local x, y = a[1] - b[1], a[2] - b[2]; return x * x + y * y end
local function eye(p) for _ in next, NOJIT do end return { p[1], p[2], p[3] + 1.2 } end

-- 0x418C70: does this car see point q
local function sees(cop, q, env) for _ in next, NOJIT do end
    local dx, dy = q[1] - cop.p[1], q[2] - cop.p[2]
    local d = sqrt(dx * dx + dy * dy)
    if d >= N.SIGHT then return false end
    if d > 1 and (cop.f[1] * dx + cop.f[2] * dy) / d < N.FOV_COS then return false end
    return env.los(eye(cop.p), eye(q))
end

-- a free point for a new car: d m from p along (dx, dy), turned by the tries, on the ground, SPAWN_GAP from the other
-- cars, out of the owner's view where possible
function Dir:spawnPoint(env, p, dx, dy, d) for _ in next, NOJIT do end
    local fallback
    for _, k in ipairs({ 0, N.BACKUP_TURN, -N.BACKUP_TURN, 0.6, -0.6, 1.2, -1.2 }) do for _ in next, NOJIT do end
        local c, s = cos(k), sin(k)
        local ex, ey = dx * c - dy * s, dx * s + dy * c
        local q = { p[1] + ex * d, p[2] + ey * d, p[3] }
        local z = env.ground(q)
        if z then
            q[3] = z
            local free = true
            for _, o in pairs(self.cops) do for _ in next, NOJIT do end if o.p and d2(o.p, q) < N.SPAWN_GAP * N.SPAWN_GAP then free = false; break end end
            if free then
                local e = env.eye()
                local seen = env.los(e, eye(q)) and d2(e, q) < 200 * 200
                if not seen then return q, atan2(-ey, -ex) end
                fallback = fallback or { q, atan2(-ey, -ex) }
            end
        end
    end
    if fallback then return fallback[1], fallback[2] end
end
-- a new car d m from p along (dx, dy); with a navmesh it goes on the nearest usable area (asked of the server: the
-- car comes a moment later, andThen(cop) then), else where spawnPoint found ground. Returns the car, or nil, true
-- while the navmesh spot is on its way.
function Dir:spawnCar(env, p, dx, dy, d, andThen, name, rhino) for _ in next, NOJIT do end
    name = name or self:patrolCar()
    if not env.ready(name) then return nil, true end        -- (its model is still loading)
    local q, yaw = self:spawnPoint(env, p, dx, dy, d)
    if not q then return nil end
    if env.nav and env.askSpot then
        if self.spotWait and self.t - self.spotWait < 2 then return nil, true end
        self.spotWait = self.t
        local me = self
        env.askSpot(q, yaw, function(cop) for _ in next, NOJIT do end me.spotWait = nil; if cop and andThen then andThen(cop) end end, name, rhino)
        return nil, true
    end
    local cop = env.spawn(q, yaw, name, rhino)
    if cop and andThen then andThen(cop) end
    return cop
end

-- the cars of a heat (CONFIG.CAR: that model only)
function Dir:patrolCar() for _ in next, NOJIT do end return self.C.CAR or N.CARS[self.heat][1][1] end
function Dir:pickCar(cops) for _ in next, NOJIT do end
    if self.C.CAR then return self.C.CAR end
    local have = {}
    for _, c in pairs(cops) do for _ in next, NOJIT do end if c.model and not c.rhino then have[c.model] = (have[c.model] or 0) + 1 end end
    local L, sum = {}, 0
    for _, r in ipairs(N.CARS[self.heat]) do for _ in next, NOJIT do end if (have[r[1]] or 0) < r[2] then L[#L + 1] = r; sum = sum + r[3] end end
    local x = math.random() * sum
    for _, r in ipairs(L) do for _ in next, NOJIT do end x = x - r[3]; if x <= 0 then return r[1] end end
    return self:patrolCar()
end

local function findSuspect(suspects, key) for _ in next, NOJIT do end for _, s in ipairs(suspects) do for _ in next, NOJIT do end if s.key == key then return s end end end

-- who to chase: a speeder a police car sees, or one that just hit a police car
function Dir:detect(cops, suspects, env) for _ in next, NOJIT do end
    if self.forced then local s = findSuspect(suspects, self.forced); if s then return s end end
    local grace = self.grace or {}
    local function ok(s) for _ in next, NOJIT do end return s and self.t >= (grace[s.key] or 0) end
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        local a = cop.ai
        if a and a.contactKey and self.t - (a.contactAt or -9) < 1 then
            local s = findSuspect(suspects, a.contactKey)
            if ok(s) then return s end
        end
    end
    self.scanAt = (self.scanAt or 0) - 1
    if self.scanAt > 0 then return nil end
    self.scanAt = 8 * (env.slow or 1)                       -- (frames between sight scans: traces cost)
    local lim = self.C.SPEED_LIMIT or 22
    local R = min(self.C.SIGHT or 90, N.SIGHT)
    for _, s in ipairs(suspects) do for _ in next, NOJIT do end
        if s.speed > lim and ok(s) then
            for _, cop in pairs(cops) do for _ in next, NOJIT do end
                if cop.p and d2(cop.p, s.p) < R * R and sees(cop, s.p, env) then return s end
            end
        end
    end
end

function Dir:update(dt, now, cops, suspects, env) for _ in next, NOJIT do end
    self.t = self.t + dt
    self.cops = cops
    if self.stopped then
        for _, cop in pairs(cops) do for _ in next, NOJIT do end local a = cop.ai; if a and not cop.wrecked then a.throttle, a.brake, a.steer, a.handbrake = 0, 1, 0, 0 end end
        return
    end
    local s = self.suspect and findSuspect(suspects, self.suspect.key) or nil
    if self.suspect and not s and (self.mode == 1 or self.mode == 2) then self:finish(4, env, "the suspect is gone") end
    if s then self.suspect = s end
    if self.mode == 0 then
        local d = self:detect(cops, suspects, env)
        if d then self:start(d, env) end
    elseif self.mode == 1 or self.mode == 2 then
        if s then self:pursue(dt, cops, s, env) end
    elseif self.t >= (self.endAt or 0) then
        self:goHome(cops, env)
    else
        -- busted / evaded: stop short (AIGoalStopShort), lightbars off
        for _, cop in pairs(cops) do for _ in next, NOJIT do end
            local a = cop.ai
            if a and cop.p and not cop.wrecked then a.siren = false; a.mode = "stop"; drive(cop, cop.p, 0, dt, self.maxSteer) end
        end
    end
    if self.mode == 0 then self:patrolAll(dt, cops, env) end
    self:despawnFar(cops, env)
end

-- patrol: CONFIG.PATROL cars wander round the chip, no lights
function Dir:patrolAll(dt, cops, env) for _ in next, NOJIT do end
    local count = 0
    for _, cop in pairs(cops) do for _ in next, NOJIT do end if cop.p and not cop.wrecked then count = count + 1 end end
    if count < (self.C.PATROL or 1) and self.t >= self.patrolAt then
        self.patrolAt = self.t + 3
        local ang = math.random() * math.pi * 2
        self:spawnCar(env, env.home(), cos(ang), sin(ang), 15 + math.random() * 25)
    end
    local h = env.home()
    local R = self.C.PATROL_RADIUS or 120
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        local a = cop.ai
        if a and cop.p and not cop.wrecked then
            a.mode, a.siren = "patrol", false
            local r = a.route
            if a.wp and a.wpNav and r and r.failed and r.at >= (a.wpAt or 0) and d2(r.goal, a.wp) < 4 then
                -- no route to this point: another; after NAV_FAILS in a row, patrol without routes for a while
                a.wp, a.navFails = nil, (a.navFails or 0) + 1
                if a.navFails >= N.NAV_FAILS then a.navFails, a.navOffAt = 0, self.t + N.NAV_OFF end
            elseif a.wpNav and r and r.done and r.goal and a.wp and d2(r.goal, a.wp) < 4 then
                a.wp, a.navFails = nil, 0                    -- (there: the route's end is the navmesh's nearest point)
            end
            if not a.wp or d2(cop.p, a.wp) < 100 or self.t - (a.wpAt or 0) > 40 then
                a.wp, a.wpAt = nil, self.t
                -- with a navmesh any point with ground (the route goes round what's in the way); else one in sight
                a.wpNav = env.nav and self.t >= (a.navOffAt or 0)
                for _ = 1, 4 do for _ in next, NOJIT do end
                    local ang = math.random() * math.pi * 2
                    local rr = R * (0.3 + 0.7 * math.random())
                    local q = { h[1] + cos(ang) * rr, h[2] + sin(ang) * rr, cop.p[3] }
                    local z = env.ground(q)
                    if z and (a.wpNav or env.los(eye(cop.p), { q[1], q[2], z + 1.2 })) then q[3] = z; a.wp = q; break end
                end
                a.wp = a.wp or { h[1], h[2], h[3] }
            end
            local aim, vcap = nil, 99
            if a.wpNav then aim, vcap = routeAim(cop, a.wp, env, self.t, 5) end
            if aim then a.mode = "patrol*" end
            drive(cop, avoid(cop, aim or a.wp, env, self.t), min(N.PATROL_SPEED, vcap or 99), dt, self.maxSteer)
        end
    end
end

-- cars far from the action go (only when the owner can't see them)
function Dir:despawnFar(cops, env) for _ in next, NOJIT do end
    self.farAt = (self.farAt or 0) - 1
    if self.farAt > 0 then return end
    self.farAt = 30
    local s = self.suspect
    local ref, R = env.home(), N.DESPAWN_OTHER
    if s and self.mode ~= 0 then                            -- (busted / evaded too: the cars stay till they go home)
        local h = s.f
        ref, R = { s.p[1] + h[1] * N.DESPAWN_AHEAD, s.p[2] + h[2] * N.DESPAWN_AHEAD, s.p[3] }, N.DESPAWN_PURSUIT
    end
    local e = env.eye()
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        if cop.p and d2(cop.p, ref) > R * R and not (d2(cop.p, e) < 200 * 200 and env.los(e, eye(cop.p))) then env.despawn(cop) end
    end
end

function Dir:start(s, env) for _ in next, NOJIT do end
    self.suspect, self.mode = s, 1
    self.bust, self.T, self.pursuitT = 0, 0, 0
    self.spawnAt = self.t + 1
    self.formAt, self.formDefault, self.form = self.t + N.DEFAULT_HOLD[self.heat], true, 7
    self.heatF = clamp(self.heatCmd or self.C.HEAT or 1, 1, 5)
    self.heat = floor(self.heatF)
    self.lastSeen = { s.p[1], s.p[2], s.p[3] }
    self.heavyAt, self.rhinoWant = nil, false
    for _, cop in pairs(self.cops) do for _ in next, NOJIT do end if cop.ai then cop.ai.seen = 99; cop.ai.band = cop.speed or 0 end end
    env.say("pursuit: " .. (s.name or "?") .. " (heat " .. self.heat .. ")")
end

function Dir:finish(mode, env, why) for _ in next, NOJIT do end
    self.mode = mode
    -- CHIP DESIGN: the game's pursuit ends the event; here the suspect drives on, so it isn't chased again for GRACE s
    self.grace = self.grace or {}
    if self.suspect then self.grace[self.suspect.key] = self.t + N.GRACE end
    self.endAt = self.t + N.END_LINGER
    self.forced = nil
    env.say((mode == 3 and "BUSTED" or "EVADED") .. ": " .. (self.suspect and self.suspect.name or "?") .. (why and (" (" .. why .. ")") or ""))
end

function Dir:goHome(cops, env) for _ in next, NOJIT do end
    self.mode, self.suspect, self.bust, self.T = 0, nil, 0, 0
    local keep = self.C.PATROL or 1
    local list = {}
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        if cop.rhino then env.despawn(cop) elseif not cop.wrecked then list[#list + 1] = cop end
    end
    table.sort(list, function(x, y) for _ in next, NOJIT do end return x.slot < y.slot end)
    for i, cop in ipairs(list) do for _ in next, NOJIT do end
        if i > keep then env.despawn(cop) elseif cop.ai then cop.ai.wp = nil; cop.ai.siren = false end
    end
end

-- the next formation (0x449820): the default spread for its hold time, then a weighted pick of the heat's
function Dir:nextFormation() for _ in next, NOJIT do end
    self.formSeq = self.formSeq + 1                          -- (each car decides anew whether to ram)
    if self.formDefault then
        local L, sum = N.FORMATIONS[self.heat], 0
        for _, r in ipairs(L) do for _ in next, NOJIT do end sum = sum + r[3] end
        local x = math.random() * sum
        local pick = L[1]
        for _, r in ipairs(L) do for _ in next, NOJIT do end x = x - r[3]; if x <= 0 then pick = r; break end end
        self.form = pick[1]
        local dur = pick[2]
        if pick[1] == 2 then dur = min(dur, N.BOXIN_TIME) end
        self.formAt = self.t + math.random() * 3 + dur
        self.formDefault = false
    else
        self.form = 7
        self.formAt = self.t + math.random() * 3 + N.DEFAULT_HOLD[self.heat]
        self.formDefault = true
    end
end

function Dir:pursue(dt, cops, s, env) for _ in next, NOJIT do end
    self.pursuitT = self.pursuitT + dt
    -- heat: one level per TimePerHeatLevel s (unless set by !cops heat)
    if not self.heatCmd and self.heat < (self.C.MAX_HEAT or 5) then
        self.heatF = self.heatF + dt / N.TIME_PER_HEAT[self.heat]
        if floor(self.heatF) > self.heat then self.heat = floor(self.heatF); env.say("heat " .. self.heat) end
    end
    -- sight: each car's time since it saw the suspect (traced 4x a second); T = the least
    self.sightAt = (self.sightAt or 0) - dt
    local scan = self.sightAt <= 0
    if scan then self.sightAt = 0.25 * (env.slow or 1) end
    local T = 99
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        local a = cop.ai
        if a and cop.p and not cop.wrecked then
            a.seen = (a.seen or 99) + dt
            if scan and sees(cop, s.p, env) then a.seen = 0 end
            T = min(T, a.seen)
        end
    end
    self.T = T
    if T < N.IN_SIGHT then self.lastSeen = { s.p[1], s.p[2], s.p[3] } end
    -- bust meter: the nearest car (|dz| < 1.5) within the radius and the suspect slow: up, else down
    local near = math.huge
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        if cop.p and not cop.wrecked and abs(cop.p[3] - s.p[3]) < 1.5 then near = min(near, d2(cop.p, s.p)) end
    end
    if s.speed >= N.BUST_SPEED or near >= N.BUST_RADIUS * N.BUST_RADIUS then self.bust = max(0, self.bust - N.BUST_DOWN * dt)
    else self.bust = self.bust + N.BUST_UP * dt end
    if self.bust > N.BUST_FULL then self:finish(3, env); return end
    -- evade: cooldown once unseen for IN_SIGHT s (and the gate); evaded after evadetimeout s unseen
    if self.mode == 1 then
        if T > N.IN_SIGHT and self.pursuitT > N.COOL_GATE then self.mode = 2; env.say("cooldown") end
    else
        if T < N.IN_SIGHT then self.mode = 1; env.say("pursuit again")
        elseif T >= N.EVADE_TIMEOUT[self.heat] then self:finish(4, env); return end
    end
    -- backup: up to the heat's cars, one every TimeBetweenCopSpawn s, behind the suspect
    local count = 0
    for _, cop in pairs(cops) do for _ in next, NOJIT do end if cop.p and not cop.wrecked and not cop.rhino then count = count + 1 end end
    local want = min(N.PATROL_CARS[self.heat], self.C.MAX_COPS or 4)
    if (self.mode == 1 or self.mode == 2) and count < want and self.t >= self.spawnAt and (env.level or 0) < 4 then   -- (no backups under heavy load)
        self.nextCar = self.nextCar or self:pickCar(cops)
        local name = env.ready(self.nextCar) and self.nextCar
        local sp = sqrt(s.v[1] * s.v[1] + s.v[2] * s.v[2])
        local bx, by = -s.f[1], -s.f[2]
        if sp > 2 then bx, by = -s.v[1] / sp, -s.v[2] / sp end
        local sp_ = s.speed
        if name then                                        -- (else: its model is loading, this car next frame)
            self.spawnAt, self.nextCar = self.t + N.SPAWN_EVERY[self.heat], nil
            local ag, d = N.AGGR[self.heat], N.BACKUP_DIST
            self.backups = (self.backups or 0) + 1
            local front = false
            if ag.ahead > 0 and sp > 10 and self.backups % ag.ahead == 0 then
                for _, far in ipairs(N.AHEAD_DIST) do for _ in next, NOJIT do end         -- (from in front, facing it)
                    if self:spawnPoint(env, s.p, -bx, -by, far) then bx, by, d, front = -bx, -by, far, true; break end
                end
            end
            local roll = front and 10 or sp_ + ag.close      -- (a car from behind arrives at speed)
            self:spawnCar(env, s.p, bx, by, d, function(cop) for _ in next, NOJIT do end
                cop.ai.band = sp_
                if env.launch then env.launch(cop, min(N.TOP, roll)) end
            end, name)
        end
    end
    self:heavy(cops, s, env)
    if self.t >= self.formAt then self:nextFormation() end
    self:formation(dt, cops, s, env)
end

-- every car to a slot of the formation (the nearest free slot, cars in order of distance); cars without one follow
function Dir:formation(dt, cops, s, env) for _ in next, NOJIT do end
    local sp = sqrt(s.v[1] * s.v[1] + s.v[2] * s.v[2])
    local hx, hy = s.f[1], s.f[2]
    if sp > 1.389 then hx, hy = s.v[1] / sp, s.v[2] / sp end
    local rx, ry = hy, -hx                                  -- the suspect's right
    local cool = self.mode == 2
    local list = {}
    for _, cop in pairs(cops) do for _ in next, NOJIT do end
        if cop.p and cop.ai and not cop.wrecked then
            if cop.rhino then self:rhino(dt, cop, s, env)
            else cop.dS = sqrt(d2(cop.p, s.p)); list[#list + 1] = cop end
        end
    end
    table.sort(list, function(x, y) for _ in next, NOJIT do end return x.dS < y.dS end)
    for i = #list, 1, -1 do for _ in next, NOJIT do end
        if self:hopeless(dt, list[i], s, env) then table.remove(list, i) end
    end
    local attackers = math.ceil(N.AGGR[self.heat].attack * #list - 0.01)
    local slots, taken = N.SLOTS[self.form] or N.SLOTS[7], {}
    local ag = N.AGGR[self.heat]
    local ms = self.maxSteer
    for rank, cop in ipairs(list) do for _ in next, NOJIT do end
        local a = cop.ai
        a.siren = true
        a.turnMin = ag.turn
        if cool then
            -- search: where it was last seen, then round it
            a.mode = "search"
            local g = self.lastSeen
            if d2(cop.p, g) < 400 then
                local ang = self.t * 0.2 + cop.slot * 1.7
                g = { g[1] + cos(ang) * 40, g[2] + sin(ang) * 40, g[3] }
            end
            local aim, vcap = nil, 99
            if env.nav and d2(cop.p, g) > 400 then aim, vcap = routeAim(cop, g, env, self.t, 15) end
            if aim then a.mode = "search*" end
            drive(cop, avoid(cop, aim or g, env, self.t), min(ag.search, vcap or 999), dt, ms)
        elseif rank <= attackers then
            self:attack(dt, cop, s, env, hx, hy, rx, ry)
        else
            -- the nearest free slot
            local best, bi = math.huge, nil
            for i, o in ipairs(slots) do for _ in next, NOJIT do end
                if not taken[i] then
                    local q = { s.p[1] + rx * o[1] + hx * o[2], s.p[2] + ry * o[1] + hy * o[2] }
                    local dd = d2(cop.p, q)
                    if dd < best then best, bi = dd, i end
                end
            end
            local o, ram
            if bi then taken[bi] = true; o = slots[bi]; ram = N.RAMS[self.form] else o = N.SLOTS[4][1 + cop.slot % 6]; ram = false end
            if a.rollSeq ~= self.formSeq then a.rollSeq, a.roll = self.formSeq, math.random() end
            ram = ram and a.roll < ag.ram
            local g = { s.p[1] + rx * o[1] + hx * o[2], s.p[2] + ry * o[1] + hy * o[2], s.p[3] }
            -- PIT: level with the rear quarter, then through to the push point on the other side
            if self.form == 1 and bi and ram then
                if sqrt(d2(cop.p, g)) < 2.5 then
                    a.pit = self.t
                end
                if a.pit and self.t - a.pit < ag.pit then
                    g = { s.p[1] - rx * o[1] * ag.push + hx * o[2], s.p[2] - ry * o[1] * ag.push + hy * o[2], s.p[3] }
                end
            elseif ram and ag.body and cop.dS < N.BODY_AIM then
                g = { s.p[1], s.p[2], s.p[3] }
            end
            -- lead (0x4161F0): the time to the goal along the suspect's velocity x 0.7; then the aim 1 s ahead
            local vT2 = s.v[1] * s.v[1] + s.v[2] * s.v[2]
            if vT2 > 0.01 then
                local tau = clamp(((g[1] - cop.p[1]) * s.v[1] + (g[2] - cop.p[2]) * s.v[2]) / vT2 * 0.7, 0, 4)
                g = { g[1] + s.v[1] * tau, g[2] + s.v[2] * tau, g[3] }
            end
            local aim = { g[1] + s.v[1], g[2] + s.v[2], g[3] }
            -- speed: the catch-up band (AIActionRam) toward the suspect's speed; aggressive in a ram formation
            local av = a.av
            local tm, am, cap, floor_ = av[2], av[1], 1, N.FLOOR
            if ram then tm, am, cap, floor_ = tm * ag.tm, am * ag.am, ag.cap, N.FLOOR + (ag.collapse - 58) / 3.6 end
            local M = min(av[3] / 3.6 * cap, max(sp * tm, floor_))
            local v = band(a, sp, M, N.ACCEL * am, dt)
            local dAim = sqrt(d2(cop.p, aim))
            a.mode = (ram and (self.form == 1 and "pit" or "ram") or "hold") .. (bi and "" or "+")
            -- far, and the suspect unseen or the way blocked: along a navmesh route to it (CHIP DESIGN)
            if env.nav and cop.dS > N.NAV_FAR and ((a.seen or 99) > 1 or a.blocked) then
                local ra, vcap = routeAim(cop, s.p, env, self.t, N.NAV_REGOAL)
                if ra then aim, dAim, v, a.mode = ra, 1e9, min(v, vcap), "route" end
            end
            if cop.dS > 25 then aim = avoid(cop, aim, env, self.t) else a.blocked = false end   -- (close: contact is the point)
            drive(cop, aim, min(dAim, v), dt, ms)
        end
    end
end

-- ------------------------------------------------------------------ attack (CHIP DESIGN): go for the car itself
local ATTACK_SIDE = { 0, 2.2, -2.2, 0 }               -- m: the cars come in from different sides, meeting at the car
function Dir:attack(dt, cop, s, env, hx, hy, rx, ry) for _ in next, NOJIT do end
    local a, ag = cop.ai, N.AGGR[self.heat]
    local ms = self.maxSteer
    local dx, dy = s.p[1] - cop.p[1], s.p[2] - cop.p[2]
    local d = sqrt(dx * dx + dy * dy)
    local sp = sqrt(s.v[1] * s.v[1] + s.v[2] * s.v[2])
    a.mode = "attack"
    -- after a hit: off for a moment, then in again (each run is another hit)
    if a.contactKey == s.key and self.t - (a.contactAt or -9) < 0.15 and self.t > (a.backAt or -9) + ag.back + 0.6 then
        a.backAt = self.t
        if sp < 5 then a.reverse = ag.back + 0.4 end
    end
    if sp >= 5 and a.backAt and self.t - a.backAt < ag.back then
        a.mode = "attack-off"
        drive(cop, { cop.p[1] + hx * 30, cop.p[2] + hy * 30, cop.p[3] }, max(0, sp - 5), dt, ms)
        return
    end
    -- in front of it and going its way: slow down into its path
    local along = -(dx * hx + dy * hy)                      -- m ahead of the suspect
    if sp > 8 and along > 5 and cop.f[1] * hx + cop.f[2] * hy > 0.5 then
        a.mode = "attack-check"
        local side = -(dx * rx + dy * ry)                   -- m to the suspect's right
        local aim = { cop.p[1] + hx * 20 - rx * side, cop.p[2] + hy * 20 - ry * side, cop.p[3] }
        drive(cop, aim, max(0, sp - ag.close * 0.6), dt, ms)
        return
    end
    local t = clamp(d / (ag.close + max(0, cop.speed - sp) + 1), 0, 2.5)   -- where they will meet
    local off = ATTACK_SIDE[(cop.slot - 1) % 4 + 1] * clamp((d - 8) / 30, 0, 1)
    local aim = { s.p[1] + s.v[1] * t + rx * off, s.p[2] + s.v[2] * t + ry * off, s.p[3] }
    local v = min(N.TOP, sp + ag.close + max(0, d - 20) * 0.6)
    if d > 25 then
        if env.nav and cop.dS > N.NAV_FAR and a.blocked then
            local ra, vcap = routeAim(cop, s.p, env, self.t, N.NAV_REGOAL)
            if ra then aim, v, a.mode = ra, min(v, vcap), "route" end
        end
        aim = avoid(cop, aim, env, self.t)
    else a.blocked = false end
    drive(cop, aim, v, dt, ms)
end

-- a car that gets nowhere or has been left far behind goes (a backup takes its place at once). True: gone
function Dir:hopeless(dt, cop, s, env) for _ in next, NOJIT do end
    local a = cop.ai
    if cop.dS > 12 and cop.speed < 3 and s.speed + cop.dS > 20 then a.slowT = (a.slowT or 0) + dt else a.slowT = 0 end
    if cop.dS > N.LAG_FAR then a.lagT = (a.lagT or 0) + dt else a.lagT = 0 end
    local why = a.slowT > N.STUCK_UNSEEN or a.lagT > N.LAG_TIME
    if not why then return false end
    local e = env.eye()
    local seen = d2(cop.p, e) < 200 * 200 and env.los(e, eye(cop.p))
    if seen and not (a.slowT > N.STUCK_GONE or cop.dS > N.LAG_GONE) then return false end
    env.despawn(cop)
    self.spawnAt = min(self.spawnAt, self.t + 0.5)
    return true
end

-- ------------------------------------------------------------------ the Rhino (HeavySupport type 3: the head-on SUV)
local function rhinoOf(cops) for _ in next, NOJIT do end for _, c in pairs(cops) do for _ in next, NOJIT do end if c.rhino then return c end end end

function Dir:heavy(cops, s, env) for _ in next, NOJIT do end
    local H = N.HEAVY[self.heat]
    if self.C.RHINO ~= false and H and self.mode == 1 then
        self.heavyAt = self.heavyAt or self.t + H[2]
        if self.t >= self.heavyAt then
            self.heavyAt = self.t + H[2]
            if math.random() * 100 < H[1] then self.rhinoWant = true end
        end
    end
    if not self.rhinoWant or rhinoOf(cops) or not env.ready(N.RHINO_CAR) then return end
    local sp = sqrt(s.v[1] * s.v[1] + s.v[2] * s.v[2])
    local hx, hy = s.f[1], s.f[2]
    if sp > 2 then hx, hy = s.v[1] / sp, s.v[2] / sp end
    for _, d in ipairs(N.RHINO_DIST) do for _ in next, NOJIT do end                       -- far ahead first
        if self:spawnPoint(env, s.p, hx, hy, d) then
            self.rhinoWant = false
            self:spawnCar(env, s.p, hx, hy, d, function(cop) for _ in next, NOJIT do end env.say("Rhino incoming") end, N.RHINO_CAR, true)
            return
        end
    end
end

-- head-on at the suspect as fast as the car goes (no catch-up band, no aivehicle cap: copsuv's is for roadblocks);
-- after a pass it turns round for one more, then drives off and goes
function Dir:rhino(dt, cop, s, env) for _ in next, NOJIT do end
    local a = cop.ai
    a.siren = true
    a.born = a.born or self.t
    local dx, dy = s.p[1] - cop.p[1], s.p[2] - cop.p[2]
    local d = sqrt(dx * dx + dy * dy)
    local ahead = d > 0.1 and (cop.f[1] * dx + cop.f[2] * dy) / d or 1
    if not a.leaving then
        if d < 30 and ahead > 0.5 and not (a.turnAt and self.t < a.turnAt + 1) then a.near = true end   -- (a new run at it)
        local hit = a.contactKey == s.key and self.t - (a.contactAt or -9) < 0.2
        if a.near and (hit or (ahead < -0.2 and d > 4)) then
            a.near, a.passes = false, (a.passes or 0) + 1
            a.turnAt = self.t + 1.2
        end
        if (a.passes or 0) >= 2 or self.t - a.born > N.RHINO_RUN or self.mode ~= 1 then a.leaving = self.t end
    end
    if a.leaving then
        a.mode = "rhino-leave"
        local out = { cop.p[1] + cop.f[1] * 60, cop.p[2] + cop.f[2] * 60, cop.p[3] }
        drive(cop, avoid(cop, out, env, self.t), 25, dt, self.maxSteer)
        local e, gone = env.eye(), self.t - a.leaving
        if gone > N.RHINO_GONE or (gone > N.RHINO_LEAVE and not env.los(e, eye(cop.p))) then env.despawn(cop) end
        return
    end
    a.mode = "rhino"
    if a.turnAt and self.t < a.turnAt then drive(cop, s.p, 0, dt, self.maxSteer); return end
    local t = clamp(d / (cop.speed + s.speed + 1), 0, 3)       -- where the two will meet
    local aim = { s.p[1] + s.v[1] * t, s.p[2] + s.v[2] * t, s.p[3] }
    local vd = 99
    if d > 60 then
        if env.nav and (a.blocked or not env.los(eye(cop.p), eye(s.p))) then
            local ra, vcap = routeAim(cop, s.p, env, self.t, N.NAV_REGOAL)
            if ra then aim, vd = ra, vcap end
        end
        aim = avoid(cop, aim, env, self.t)
    else a.blocked = false end
    drive(cop, aim, vd, dt, self.maxSteer)
end

-- the owner's chat commands
function Dir:command(cmd, env, suspects) for _ in next, NOJIT do end
    local w = {}
    for x in string.gmatch(cmd, "%S+") do for _ in next, NOJIT do end w[#w + 1] = x end
    local c = string.lower(w[1] or "")
    if c == "" or c == "help" then
        return "!cops chase <name> | heat <1-5> | spawn | rhino | clear | stop | go | status"
    elseif c == "chase" then
        local q = string.lower(table.concat(w, " ", 2))
        for _, s in ipairs(suspects) do for _ in next, NOJIT do end
            if q == "" or string.find(string.lower(s.name or ""), q, 1, true) then
                self.forced = s.key
                if self.mode ~= 1 then self:start(s, env) end
                return "chasing " .. (s.name or s.key)
            end
        end
        return "no suspect matches '" .. q .. "' (suspects: players in vehicles, NFSC cars)"
    elseif c == "heat" then
        local h = tonumber(w[2] or "")
        if not h then return "heat " .. self.heat end
        self.heatCmd = clamp(floor(h), 1, 5); self.heat, self.heatF = self.heatCmd, self.heatCmd
        return "heat " .. self.heat
    elseif c == "rhino" then
        if self.mode ~= 1 then return "no pursuit (!cops chase first)" end
        self.rhinoWant = true
        return "Rhino called"
    elseif c == "spawn" then
        local cop, asked = self:spawnCar(env, env.eye(), 1, 0, 20)
        return cop and ("police car " .. cop.slot) or (asked and "police car on its way (navmesh spot)") or "no room for a car (MAX_COPS, or no ground)"
    elseif c == "clear" then
        self.mode, self.suspect, self.forced = 0, nil, nil
        for _, cop in pairs(self.cops) do for _ in next, NOJIT do end env.despawn(cop) end
        return "cleared"
    elseif c == "stop" then self.stopped = true; return "police stopped"
    elseif c == "go" then self.stopped = false; return "police go"
    elseif c == "status" then
        local st = self:status()
        local cars = {}
        for _, c in pairs(self.cops) do for _ in next, NOJIT do end cars[#cars + 1] = string.format("%s %d%%", c.model or "?", floor((c.dmg or 0) * 100)) end
        return string.format("mode %d heat %d units %d bust %.2f evade %.2f formation %d %s", st.mode, st.heat, st.cops, st.bust, st.evade, st.form, st.name) .. (env.loadText and (" | " .. env.loadText()) or "") .. " | " .. table.concat(cars, ", ")
    end
    return "unknown: " .. c
end

return AI
