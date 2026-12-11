--@name NFSC police navmesh
--@server
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Routes over the map's navmesh for the police cars. CHIP DESIGN: Carbon's cops follow its road network; GMod maps
-- have none, so a map's navmesh (made for people on foot) stands in where there is one. The owner's client asks
-- (npol_route: a route between two points, or a spot to spawn a car on); the server answers with world points.
-- A* over the nav areas: areas are read once when first reached and kept; a search runs a slice per server tick
-- inside a CPU budget. A map without a navmesh gives NAV.ok = false: the cars drive straight at their goals with
-- wall avoidance (the fallback, nfsc_police_ai.lua), as they also do when a route fails.
--
-- (StarfallEx's NavArea:getAdjacentAreas() has lacked its return in some builds; getAdjacentAreasAtSide ignores its
-- side there and gives every neighbour, so it stands in.)

return function(CONFIG) for _ in next, NOJIT do end
local NAV = { ok = false, searches = 0, failed = 0, expanded = 0 }
local UNITS = CONFIG.UNITS
local sqrt, min, max, floor, abs = math.sqrt, math.min, math.max, math.floor, math.abs

local loaded = false
pcall(function() for _ in next, NOJIT do end loaded = navmesh and navmesh.isLoaded() and (navmesh.getNavAreaCount() or 0) > 0 end)
if not loaded or CONFIG.NAVMESH == false then return NAV end
NAV.ok = true

-- areas a car can't use: CROUCH 1, JUMP 2, AVOID 128, STAIRS 4096, OBSTACLE_TOP 16384 (NAV_MESH flags)
local BAD = 1 + 2 + 128 + 4096 + 16384
local STEP_UP = 0.9 * UNITS          -- the highest kerb / step between areas a car takes
local DROP = 4 * UNITS               -- the highest ledge it drives off
local NARROW = 2.2 * UNITS           -- an area narrower than this costs NARROW_COST x (a car is ~2 m wide)
local NARROW_COST = 4
local MAX_EXPAND = 6000              -- areas searched before a route fails
local MAX_PTS = 40                   -- points a route sends (the car asks again as it goes)
local NEAR_START = 30 * UNITS        -- the farthest area from a car / goal that counts as its area
local NEAR_GOAL = 60 * UNITS
local BUDGET = 0.0012                -- s of server CPU per tick for searches
local budget = BUDGET                -- this tick's: less as the owner's chips near the server quota
local QUEUE_MAX = 12

local nodes = {}                     -- area id -> { area, x, y, z, ok, pen, edges }
local function node(area) for _ in next, NOJIT do end
    local id = area:getID()
    local n = nodes[id]
    if n then return n end
    local c = area:getCenter()
    local narrow = min(area:getSizeX(), area:getSizeY()) < NARROW
    n = { id = id, area = area, x = c[1], y = c[2], z = c[3],
        ok = bit.band(area:getAttributes() or 0, BAD) == 0, pen = narrow and NARROW_COST or 1 }
    nodes[id] = n
    return n
end
local function edges(n) for _ in next, NOJIT do end
    local e = n.edges
    if e then return e end
    e = {}
    local list = n.area:getAdjacentAreas() or n.area:getAdjacentAreasAtSide(0) or {}
    for _, b in ipairs(list) do for _ in next, NOJIT do end
        if b and b:isValid() then
            local h = n.area:computeAdjacentConnectionHeightChange(b) or 0
            if h <= STEP_UP and h >= -DROP then e[#e + 1] = node(b) end
        end
    end
    n.edges = e
    return e
end
-- the crossing between two neighbouring areas: halfway between each one's nearest point to the other's centre
local function portal(a, b) for _ in next, NOJIT do end
    local p = a.area:getClosestPointOnArea(Vector(b.x, b.y, b.z))
    local q = b.area:getClosestPointOnArea(Vector(a.x, a.y, a.z))
    return { (p[1] + q[1]) * 0.5, (p[2] + q[2]) * 0.5, (p[3] + q[3]) * 0.5 }
end

-- a binary heap of nodes by f
local function push(h, n, f) for _ in next, NOJIT do end
    local i = #h + 1
    h[i] = { f, n }
    while i > 1 do for _ in next, NOJIT do end
        local p = floor(i / 2)
        if h[p][1] <= h[i][1] then break end
        h[p], h[i] = h[i], h[p]; i = p
    end
end
local function pop(h) for _ in next, NOJIT do end
    local top = h[1]
    local last = h[#h]; h[#h] = nil
    if #h > 0 then
        h[1] = last
        local i, n = 1, #h
        while true do for _ in next, NOJIT do end
            local l, r, s = i * 2, i * 2 + 1, i
            if l <= n and h[l][1] < h[s][1] then s = l end
            if r <= n and h[r][1] < h[s][1] then s = r end
            if s == i then break end
            h[s], h[i] = h[i], h[s]; i = s
        end
    end
    return top[2]
end

local function nearest(v, R) for _ in next, NOJIT do end
    local a = navmesh.getNearestNavArea(v, R, false, true)
    if a and a:isValid() then return a end
end

-- A* from world point fv to tv (yields when the tick's budget is spent); a list of world points or nil
local function search(fv, tv) for _ in next, NOJIT do end
    local A, B = nearest(fv, NEAR_START), nearest(tv, NEAR_GOAL)
    if not A or not B then return nil end
    local s, t = node(A), node(B)
    local gp = B:getClosestPointOnArea(tv)
    local goal = { gp[1], gp[2], gp[3] }
    if s == t then return { goal } end
    if not t.ok then return nil end
    local g, from, closed, heap = { [s] = 0 }, {}, {}, {}
    local tx, ty, tz = t.x, t.y, t.z
    push(heap, s, 0)
    local count = 0
    while #heap > 0 do for _ in next, NOJIT do end
        local n = pop(heap)
        if n == t then break end
        if not closed[n] then
            closed[n] = true
            count = count + 1
            if count > MAX_EXPAND then NAV.expanded = NAV.expanded + count; return nil end
            if count % 32 == 0 and cpuUsed() > budget then coroutine.yield() end
            local gn = g[n]
            for _, b in ipairs(edges(n)) do for _ in next, NOJIT do end
                if b.ok and not closed[b] then
                    local dx, dy, dz = b.x - n.x, b.y - n.y, b.z - n.z
                    local gb = gn + sqrt(dx * dx + dy * dy + dz * dz) * b.pen
                    if not g[b] or gb < g[b] then
                        g[b], from[b] = gb, n
                        local hx, hy, hz = tx - b.x, ty - b.y, tz - b.z
                        push(heap, b, gb + sqrt(hx * hx + hy * hy + hz * hz))
                    end
                end
            end
        end
    end
    NAV.expanded = NAV.expanded + count
    if not from[t] then return nil end
    local chain, n = {}, t
    while n do for _ in next, NOJIT do end table.insert(chain, 1, n); n = from[n] end
    -- the crossings, then the goal; points on a near-straight line dropped (the client skips ahead on sight too)
    local pts = {}
    for i = 1, #chain - 1 do for _ in next, NOJIT do end
        if i % 16 == 0 and cpuUsed() > budget then coroutine.yield() end
        pts[#pts + 1] = portal(chain[i], chain[i + 1])
    end
    pts[#pts + 1] = goal
    local out, px, py = {}, fv[1], fv[2]
    for i = 1, #pts do for _ in next, NOJIT do end
        local p, q = pts[i], pts[i + 1]
        local keep = true
        if q then
            local ax, ay, bx, by = p[1] - px, p[2] - py, q[1] - p[1], q[2] - p[2]
            local la, lb = sqrt(ax * ax + ay * ay), sqrt(bx * bx + by * by)
            if la > 1 and lb > 1 and (ax * bx + ay * by) / (la * lb) > 0.99 and abs(q[3] - p[3]) < STEP_UP then keep = false end
        end
        if keep then
            out[#out + 1] = p
            px, py = p[1], p[2]
            if #out >= MAX_PTS then break end
        end
    end
    return out
end

-- the owner's requests: one per car slot (the newest wins), searched in turn
local queue, job = {}, nil
local function reply(kind, slot, seq, pts) for _ in next, NOJIT do end
    local own = owner()
    if not own or not own:isValid() then return end
    pts = pts or {}
    if net.getBytesLeft() < 64 + #pts * 12 then return end
    net.start("npol_route")
    net.writeUInt(kind, 8); net.writeUInt(slot, 8); net.writeUInt(seq, 8)
    net.writeUInt(#pts, 8)
    for _, p in ipairs(pts) do for _ in next, NOJIT do end net.writeVector(Vector(p[1], p[2], p[3])) end
    net.send(own)
end

net.receive("npol_route", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local kind, slot, seq = net.readUInt(8), net.readUInt(8), net.readUInt(8)
    local a, b = net.readVector(), net.readVector()
    if kind == 1 then
        -- a spot for a new car: the nearest usable area's nearest point (one lookup, answered now)
        local area = nearest(a, NEAR_GOAL)
        local ok_ = area and node(area).ok
        local p = ok_ and area:getClosestPointOnArea(a)
        reply(1, slot, seq, p and { { p[1], p[2], p[3] } } or {})
        return
    end
    for i = #queue, 1, -1 do for _ in next, NOJIT do end if queue[i].slot == slot then table.remove(queue, i) end end
    if #queue >= QUEUE_MAX then table.remove(queue, 1) end
    queue[#queue + 1] = { slot = slot, seq = seq, a = a, b = b }
end)

hook.add("think", "npol_nav", function() for _ in next, NOJIT do end
    local load = cpuTotalAverage() / cpuMax()
    if load > 0.8 then return end                          -- (searches wait: routes come later)
    budget = load < 0.5 and BUDGET or BUDGET / 3
    if not job then
        local r = table.remove(queue, 1)
        if not r then return end
        job = { r = r, co = coroutine.create(search) }
    end
    -- (Starfall's coroutine.resume is unprotected: it gives the yielded / returned values and raises errors)
    local ok_, pts = pcall(coroutine.resume, job.co, job.r.a, job.r.b)
    if ok_ and coroutine.status(job.co) ~= "dead" then return end
    local r = job.r
    job = nil
    NAV.searches = NAV.searches + 1
    if not ok_ then print("NFSC police nav: " .. tostring(pts)); pts = nil end
    if not pts then NAV.failed = NAV.failed + 1 end
    reply(0, r.slot, r.seq, pts)
end)

return NAV
end
