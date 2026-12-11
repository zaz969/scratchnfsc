--@name NFSC police server
--@server
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The police chip's server part. The cars' AI and physics run on the chip OWNER's client only (nfsc_police_cl.lua);
-- the server keeps no physics: it tells every client the setup, passes the owner's snapshots on (unreliable, thinned
-- for players far from every police car), sends the owner the suspects it can't see well (players far away are out
-- of the owner's PVS), passes crash impulses between the police cars and NFSC car chips (nfsc_bump, the main chip's
-- protocol), and takes the owner's chat commands.

return function(CONFIG) for _ in next, NOJIT do end
local U = require("nfsc_util.lua")
local NAV = require("nfsc_police_nav.lua")(CONFIG)
if NFSC_MOCK then NFSC_MOCK.nav = NAV end
local UNITS = CONFIG.UNITS
local origin = chip():getPos()
local carGen = 0
local lastSnap = nil                 -- the newest snapshot (for clients that come later)
local lastState = nil                -- the newest pursuit state (npol_state)
local copPos = {}                    -- the cars' world positions from the last snapshot (net thinning)

local function others(except) for _ in next, NOJIT do end
    local to = {}
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end if p:isValid() and p ~= except then to[#to + 1] = p end end
    return to
end

local function tellSetup(to) for _ in next, NOJIT do end
    net.start("npol_setup")
    net.writeString(CONFIG.CAR or "")
    net.writeUInt(carGen, 16)
    net.writeVector(origin)
    net.writeUInt(chip():entIndex(), 16)
    net.writeBool(NAV.ok)                                  -- (the map has a navmesh: the owner asks for routes)
    net.send(to)
end

net.receive("npol_hello", function(_, ply) for _ in next, NOJIT do end
    if not ply:isValid() then return end
    tellSetup(ply)
    if lastSnap then net.start("npol_snap"); net.writeUInt(#lastSnap, 16); net.writeData(lastSnap, #lastSnap); net.send(ply) end
    if lastState then net.start("npol_state"); net.writeUInt(#lastState, 16); net.writeData(lastState, #lastState); net.send(ply) end
end)

-- the owner's snapshots (nfsc_police_cl.lua writeSnaps: u8 count, f32 time, then 42 bytes a car, position at +4)
local FULL_RANGE, farAt = 600, {}
net.receive("npol_snap", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local n = net.readUInt(16)
    if n <= 0 or n > 2000 then return end
    local raw = net.readData(n)
    lastSnap = raw
    local cnt = string.byte(raw, 1) or 0
    copPos = {}
    for i = 0, cnt - 1 do for _ in next, NOJIT do end
        local o = 5 + i * 42                               -- (0-based: the car's record; its position at +4)
        if #raw >= o + 16 then
            -- physics frame (x right, y up, z forward) -> W (x forward, y left, z up) -> world
            local px, py, pz = U.rf32(raw, o + 4), U.rf32(raw, o + 8), U.rf32(raw, o + 12)
            copPos[#copPos + 1] = origin + Vector(pz, -px, py) * UNITS
        end
    end
    if net.getBytesLeft() < n + 200 or cpuTotalAverage() / cpuMax() > 0.9 then return end
    local to, now = {}, timer.curtime()
    local R2 = (FULL_RANGE * UNITS) ^ 2
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end
        if p:isValid() and p ~= from then
            local near = false
            local pp = p:getPos()
            for _, c in ipairs(copPos) do for _ in next, NOJIT do end if pp:getDistanceSqr(c) <= R2 then near = true; break end end
            if near or now >= (farAt[p] or 0) then to[#to + 1] = p; farAt[p] = now + 1 end
        end
    end
    if #to == 0 then return end
    net.start("npol_snap")
    net.writeUInt(n, 16)
    net.writeData(raw, n)
    net.send(to, true)
end)

-- the pursuit state (heat, who is chased, bust / evade meters): from the owner, kept and passed on
net.receive("npol_state", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local n = net.readUInt(16)
    if n <= 0 or n > 512 then return end
    lastState = net.readData(n)
    local to = others(from)
    if #to == 0 or net.getBytesLeft() < n + 200 then return end
    net.start("npol_state"); net.writeUInt(n, 16); net.writeData(lastState, n); net.send(to)
end)

-- the suspects, 5x a second, for the owner: every living player (the client picks by CONFIG.TARGET), world position,
-- velocity, in a vehicle, that vehicle's index and size
timer.create("npol_targets", 0.2, 0, function() for _ in next, NOJIT do end
    local own = owner()
    if not own or not own:isValid() then return end
    local list = {}
    for _, p in ipairs(find.allPlayers()) do for _ in next, NOJIT do end
        if p:isValid() and p:isAlive() then
            local v = p:inVehicle() and p:getVehicle() or nil
            if v and not v:isValid() then v = nil end
            local e = v or p
            -- (a vehicle parented to something moved by setPos, e.g. an NFSC car's seat, has no physics velocity:
            -- the client takes its speed from the positions)
            list[#list + 1] = { p = p, pos = e:getPos(), vel = e:getVelocity(), veh = v }
        end
    end
    if net.getBytesLeft() < 64 + #list * 40 then return end
    net.start("npol_targets")
    net.writeUInt(#list, 8)
    for _, t in ipairs(list) do for _ in next, NOJIT do end
        net.writeUInt(t.p:entIndex(), 16)
        net.writeVector(t.pos)
        net.writeVector(t.vel)
        net.writeBool(t.veh ~= nil)
        net.writeUInt(t.veh and t.veh:entIndex() or 0, 16)
    end
    net.send(own, true)
end)

-- crashes with NFSC car chips (nfsc_cl.lua COL): the police car's half of a two-body impulse, owner -> here -> that
-- chip (hook.runRemote "nfsc_bump") -> its controller; theirs comes back through the remote hook to the owner with
-- the police car's index (f[11])
net.receive("npol_bump", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local ent = entity(net.readUInt(16))
    local f = {}
    for i = 1, 10 do for _ in next, NOJIT do end f[i] = net.readFloat() end
    if not ent or not ent:isValid() or ent == chip() then return end
    pcall(hook.runRemote, ent, "nfsc_bump", f)
end)
hook.add("remote", "nfsc_bump", function(sender, _, tag, f) for _ in next, NOJIT do end
    if tag ~= "nfsc_bump" or sender == chip() or type(f) ~= "table" then return end
    local own = owner()
    if not own or not own:isValid() or net.getBytesLeft() < 200 then return end
    for i = 1, 10 do for _ in next, NOJIT do end if type(f[i]) ~= "number" then return end end
    net.start("npol_bump")
    net.writeUInt(sender:entIndex(), 16)
    net.writeUInt(U.clamp(math.floor(tonumber(f[11]) or 0), 0, 255), 8)
    for i = 1, 10 do for _ in next, NOJIT do end net.writeFloat(f[i]) end
    net.send(own)
end)
-- a police car's hit on a plain vehicle: its velocity changed here (the owner needs the right to push it: their own, or
-- prop protection's leave)
local shoveSaid = false
net.receive("npol_shove", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local ent = entity(net.readUInt(16))
    local x, y = net.readFloat(), net.readFloat()
    if not ent or not ent:isValid() or not ent:isVehicle() or x ~= x or y ~= y or x * x + y * y > 1500 * 1500 then return end
    local ok, err = pcall(function() for _ in next, NOJIT do end
        local ph = ent:getPhysicsObject()
        ph:applyForceCenter(Vector(x, y, 0) * ph:getMass())
    end)
    if not ok and not shoveSaid then
        shoveSaid = true
        print("NFSC police: can't push that vehicle (" .. tostring(type(err) == "table" and err.message or err) .. ")")
    end
end)
-- impacts heard by everyone (the owner's crashes)
net.receive("npol_hit", function(_, from) for _ in next, NOJIT do end
    if from ~= owner() then return end
    local v, x, y, z = net.readUInt(8), net.readFloat(), net.readFloat(), net.readFloat()
    local to = others(from)
    if #to == 0 or net.getBytesLeft() < 200 then return end
    net.start("npol_hit"); net.writeUInt(v, 8); net.writeFloat(x); net.writeFloat(y); net.writeFloat(z); net.send(to, true)
end)

-- the owner's chat commands (!cops ...), passed to their client where the AI runs
hook.add("PlayerSay", "npol_cmd", function(ply, text) for _ in next, NOJIT do end
    if ply ~= owner() then return end
    local cmd = string.match(text, "^[!/]cops%s*(.*)$")
    if not cmd then return end
    net.start("npol_cmd")
    net.writeString(string.sub(cmd, 1, 120))
    net.send(ply)
    return ""
end)

-- the owner sees the pursuit display (a HUD of the chip's own)
enableHud(owner(), true)
end
