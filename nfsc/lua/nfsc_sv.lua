--@name NFSC server
--@server
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The chip's server part (playbook Phase 3): the seats, who drives, and the snapshots passed on. The car's physics
-- runs on the driver's client and every client draws its own copy; the server keeps no car numbers, only the last
-- snapshot's pose for the seats.
--  - Seats: CONFIG.SEATS, made as Starfall's prop allowance lets it, invisible, moved with the car every SEAT_SNAPS
--    snapshots. The first player in drives; with them gone, whoever has been in longest. Whoever sits is connected to
--    the chip's HUD (calcview runs only for them: playbook 5.10).
--  - Snapshots: the driver's raw bytes, passed on unreliably to everyone else.

return function(CONFIG) for _ in next, NOJIT do end
local U = require("nfsc_util.lua")
local UNITS = CONFIG.UNITS
local SNAP_BYTES = 78               -- nfsc_cl.lua writeSnap
local SEAT_SNAPS = 2
local RAD_DEG = 180 / math.pi
local sqrt, atan2 = math.sqrt, math.atan2

local origin = chip():getPos()
local seats, who, order = {}, {}, {}
local driverNow = nil
-- the controller: whoever runs the car's physics: the driver, or the last one while nobody drives (their client lets it
-- come to rest and keeps it where it stopped; playbook Phase 3)
-- From the spawn it is the chip owner: their client settles the car on its wheels and its snapshots make it appear
-- for everyone, before anyone gets in.
local controller = owner()
local lastRaw = nil                 -- the newest snapshot, for clients that come later (a resting car sends none)
local lastRec = nil                 -- the customize record the driver last closed the G menu with: {look, record}
local carGen = 0                    -- counts the car changes (nfsc_car): a client loads each generation anew
-- the car's owner (nfsc_claim): the SteamID of the player who took it at their first G; their client keeps their setups
-- (nfsc_cl.lua "saved setups") and puts them on this chip's car. Kept while the chip lives (a rejoin keeps it).
local takerId = nil

local function axesToAngle(fx, fy, fz, lz, uz) for _ in next, NOJIT do end
    return Angle(atan2(-fz, sqrt(fx * fx + fy * fy)) * RAD_DEG, atan2(fy, fx) * RAD_DEG, atan2(lz, uz) * RAD_DEG)
end
-- the seat's pose for a car pose (physics position, quaternion): the seat faces its +y, so its axes are the car's
-- right (x), forward (y) and up (z) in W = Source's axes; it sits CONFIG.SEAT_OFFSET (W metres) from the car's origin
local function seatPose(pos, q) for _ in next, NOJIT do end
    local x, y, z, w = q[1], q[2], q[3], q[4]
    -- rows of the physics matrix (0x605720): right, up, forward
    local r0 = { 1 - 2 * (z * z + y * y), 2 * (x * y + w * z), 2 * (x * z - w * y) }
    local r1 = { 2 * (x * y - w * z), 1 - 2 * (z * z + x * x), 2 * (y * z + w * x) }
    local r2 = { 2 * (w * y + x * z), 2 * (y * z - w * x), 1 - 2 * (y * y + x * x) }
    local function toW(v) for _ in next, NOJIT do end return { v[3], -v[1], v[2] } end
    local rightW, upW, fwdW = toW(r0), toW(r1), toW(r2)
    local o = CONFIG.SEAT_OFFSET
    local pw = toW(pos)
    local p = { pw[1] + fwdW[1] * o[1] - rightW[1] * o[2] + upW[1] * o[3],
                pw[2] + fwdW[2] * o[1] - rightW[2] * o[2] + upW[2] * o[3],
                pw[3] + fwdW[3] * o[1] - rightW[3] * o[2] + upW[3] * o[3] }
    return origin + Vector(p[1], p[2], p[3]) * UNITS, axesToAngle(rightW[1], rightW[2], rightW[3], fwdW[3], upW[3])
end

local function tellSetup(to) for _ in next, NOJIT do end
    net.start("nfsc_setup")
    net.writeString(CONFIG.CAR)
    net.writeUInt(carGen, 16)
    net.writeVector(origin)
    -- the entities the ground traces skip, by index (an entity just made may not have reached the client yet, so a
    -- written entity could arrive as NULL)
    local ents = { chip() }
    for _, s in ipairs(seats) do for _ in next, NOJIT do end ents[#ents + 1] = s end
    net.writeUInt(#ents, 8)
    for _, e in ipairs(ents) do for _ in next, NOJIT do end net.writeUInt(e:entIndex(), 16) end
    net.send(to)
end
local function tellDriver(to) for _ in next, NOJIT do end
    net.start("nfsc_driver")
    local d = driverNow and driverNow:isValid() and driverNow or nil
    net.writeBool(d ~= nil)
    if d then net.writeEntity(d) end
    local c = controller and controller:isValid() and controller or nil
    net.writeBool(c ~= nil)
    if c then net.writeEntity(c) end
    net.writeUInt(#seats, 8)
    for _, s in ipairs(seats) do for _ in next, NOJIT do end net.writeUInt(s:entIndex(), 16) end
    net.writeString(takerId or "")
    net.send(to)
end

-- the headlight / lightbar switch (nfsc_cl.lua, N): from the driver, kept and passed on to everyone else
local lightMode = 0
local function tellLights(to) for _ in next, NOJIT do end
    net.start("nfsc_lights")
    net.writeUInt(lightMode, 8)
    net.send(to)
end
net.receive("nfsc_lights", function(_, from) for _ in next, NOJIT do end
    if from ~= driverNow and from ~= controller then return end
    lightMode = net.readUInt(8) % 4
    local to = {}
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end if p:isValid() and p ~= from then to[#to + 1] = p end end
    if #to > 0 then tellLights(to) end
end)

net.receive("nfsc_hello", function(_, ply) for _ in next, NOJIT do end
    if not ply:isValid() then return end
    tellSetup(ply)
    tellDriver(ply)
    tellLights(ply)
    if lastRaw then
        net.start("nfsc_snap")
        net.writeData(lastRaw, SNAP_BYTES)
        net.send(ply)
    end
    if lastRec then
        net.start("nfsc_rec")
        net.writeUInt(#lastRec.look, 16)
        net.writeData(lastRec.look, #lastRec.look)
        net.writeUInt(#lastRec.rec, 16)
        net.writeData(lastRec.rec, #lastRec.rec)
        net.send(ply)
    end
end)

-- the G menu's record (nfsc_menucl.lua): from the driver (or the controller), kept and passed on to everyone else
local function isTaker(p) for _ in next, NOJIT do end return takerId ~= nil and p:isValid() and p:getSteamID() == takerId end
-- who may change the car (its record, its model): its owner once it has one, before that the driver (or controller)
local function mayChange(p) for _ in next, NOJIT do end if takerId then return isTaker(p) end return p == driverNow or p == controller end
-- Take Ownership: the driver, while the car is no one's
net.receive("nfsc_claim", function(_, from) for _ in next, NOJIT do end
    if takerId or from ~= driverNow or not from:isValid() then return end
    takerId = from:getSteamID()
    tellDriver(nil)
end)

net.receive("nfsc_rec", function(_, from) for _ in next, NOJIT do end
    if not mayChange(from) then return end
    local ln = net.readUInt(16)                             -- the look (nfsc_menucl.lua encodeLook), then the record
    local look = net.readData(ln)
    local n = net.readUInt(16)
    local rec = net.readData(n)
    lastRec = { look = look, rec = rec }
    local to = {}
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end if p:isValid() and p ~= from then to[#to + 1] = p end end
    if #to == 0 then return end
    net.start("nfsc_rec")
    net.writeUInt(ln, 16)
    net.writeData(look, ln)
    net.writeUInt(n, 16)
    net.writeData(rec, n)
    net.send(to)
end)

-- the G menu's car list (CAR SELECT, PORT_EXCEPTIONS 24): the driver's (or the controller's) choice becomes the car for
-- everyone; the record of the last car goes (the new car starts stock)
net.receive("nfsc_car", function(_, from) for _ in next, NOJIT do end
    if not mayChange(from) then return end
    local name = net.readString()
    if #name == 0 or #name > 40 or not string.match(name, "^[%w_]+$") then return end
    CONFIG.CAR = name
    carGen = (carGen + 1) % 65536
    lastRec = nil
    lightMode = 0
    tellSetup(nil)
end)

-- impacts (nfsc_cl.lua COL): the controller's, passed on to everyone else
net.receive("nfsc_hit", function(_, from) for _ in next, NOJIT do end
    if from ~= controller then return end
    local v = net.readUInt(8)
    local to = {}
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end if p:isValid() and p ~= from then to[#to + 1] = p end end
    if #to == 0 or net.getBytesLeft() < 200 then return end
    net.start("nfsc_hit")
    net.writeUInt(v, 8)
    net.send(to, true)
end)
-- a crash with another chip's car: its half of the impulse, from this car's controller to that chip, and from there to
-- that car's controller
net.receive("nfsc_bump", function(_, from) for _ in next, NOJIT do end
    if from ~= controller then return end
    local ent = entity(net.readUInt(16))
    local sub = net.readUInt(8)
    local f = {}
    for i = 1, 10 do for _ in next, NOJIT do end f[i] = net.readFloat() end
    f[11] = sub                                            -- (the police chip: which of its cars)
    if not ent or not ent:isValid() or ent == chip() then return end
    pcall(hook.runRemote, ent, "nfsc_bump", f)
end)
hook.add("remote", "nfsc_bump", function(sender, _, tag, f) for _ in next, NOJIT do end
    if tag ~= "nfsc_bump" or sender == chip() or type(f) ~= "table" then return end
    if not controller or not controller:isValid() or net.getBytesLeft() < 200 then return end
    for i = 1, 10 do for _ in next, NOJIT do end if type(f[i]) ~= "number" then return end end
    net.start("nfsc_bump")
    net.writeUInt(sender:entIndex(), 16)
    for i = 1, 10 do for _ in next, NOJIT do end net.writeFloat(f[i]) end
    net.send(controller)
end)

-- the seats, one each 0.3 s as the prop allowance lets it
local tries = 0
timer.create("nfsc_seats", 0.3, 0, function() for _ in next, NOJIT do end
    if #seats >= CONFIG.SEATS or tries > 100 then timer.remove("nfsc_seats"); return end
    tries = tries + 1
    if not prop.canSpawn() then return end
    local p, a = seatPose({ 0, 0.6, 0 }, { 0, 0, 0, 1 })
    local ok, s = pcall(prop.createSeat, p, a, CONFIG.SEAT_MODEL, true)
    if ok and s then
        pcall(s.setNoDraw, s, true)
        seats[#seats + 1] = s
        tellSetup(nil)
        tellDriver(nil)
    end
end)

-- who drives: checked each 0.2 s; the HUD connected for everyone seated
enableHud(owner(), true)
timer.create("nfsc_driver", 0.2, 0, function() for _ in next, NOJIT do end
    local changed = false
    for i, s in ipairs(seats) do for _ in next, NOJIT do end
        local d = s:isValid() and s:getDriver()
        d = d and d:isValid() and d or nil
        if who[i] ~= d then
            if who[i] and who[i]:isValid() and who[i] ~= owner() then enableHud(who[i], false) end
            for j = #order, 1, -1 do for _ in next, NOJIT do end if order[j] == who[i] then table.remove(order, j) end end
            who[i] = d
            -- a taken seat lets the use key through (and nothing traces into it), a free one can be entered
            pcall(s.setSolid, s, d == nil)
            if d then
                if d ~= owner() then enableHud(d, true) end
                order[#order + 1] = d
            end
            changed = true
        end
    end
    local driving = order[1]
    if driving ~= driverNow then driverNow = driving; changed = true end
    if driving and driving ~= controller then controller = driving; changed = true end
    if controller and not controller:isValid() then controller = nil; changed = true end
    if changed then tellDriver(nil) end
end)

-- the driver's snapshots: the seats follow every SEAT_SNAPS, everyone else gets the bytes as they came
local count = 0
local FULL_RANGE, farAt = 450, {}
net.receive("nfsc_snap", function(_, from) for _ in next, NOJIT do end
    if from ~= controller then return end
    local raw = net.readData(SNAP_BYTES)
    lastRaw = raw
    count = count + 1
    if count % SEAT_SNAPS == 0 and #seats > 0 then
        -- the bytes as nfsc_cl.lua wrote them: time, position (f32), quaternion (int16)
        local pos = { U.rf32(raw, 4), U.rf32(raw, 8), U.rf32(raw, 12) }
        local q = { U.i16(raw, 16) / 32767, U.i16(raw, 18) / 32767, U.i16(raw, 20) / 32767, U.i16(raw, 22) / 32767 }
        local p, a = seatPose(pos, q)
        for _, s in ipairs(seats) do for _ in next, NOJIT do end if s:isValid() then s:setPos(p); s:setAngles(a) end end
    end
    if net.getBytesLeft() < SNAP_BYTES + 200 or cpuTotalAverage() / cpuMax() > 0.9 then return end
    -- Phase 14: full rate within FULL_RANGE of the car, one snapshot a second beyond
    local to = {}
    local now, carPos = timer.curtime(), seats[1] and seats[1]:isValid() and seats[1]:getPos() or origin
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end
        if p:isValid() and p ~= from then
            if p:getPos():getDistance(carPos) <= FULL_RANGE * UNITS or now >= (farAt[p] or 0) then
                to[#to + 1] = p
                farAt[p] = now + 1
            end
        end
    end
    if #to == 0 then return end
    net.start("nfsc_snap")
    net.writeData(raw, SNAP_BYTES)
    net.send(to, true)
end)
end
