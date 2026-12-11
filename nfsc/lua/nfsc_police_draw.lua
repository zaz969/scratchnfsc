--@name NFSC police draw
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The police chip's drawing helpers (not game code):
--  * Inst: one police car's holograms on a SHARED body (nfsc_body.lua with opts.noShow builds and paints one mesh set
--    per car model; every car of that model shows it with its own holograms, so N cars cost N x the holograms but one
--    set of meshes, materials and atlas pages: Starfall's 40 materials / 20 render targets per owner).
--    Inst:think mirrors Body:think's per-frame part: the moving parts (wheels) from the car's draw list, the light
--    groups by the car's light bits.
--  * Siren: one looping 3D bass channel per car near the listener (the main chip's siren voice: sample 2 of
--    siren_mb.abk, PORT_EXCEPTIONS 32, APPROX level). bass allows 20 channels per owner per machine.

local Body = require("nfsc_body.lua")
local band = bit.band
local mmul, invRigid, vmatrix = Body.mmul, Body.invRigid, Body.vmatrix

local HOLO_MODEL = "models/hunter/blocks/cube025x025x025.mdl"
local BOUNDS = Vector(400, 400, 200)

local D = {}

-- ------------------------------------------------------------------ instances
local Inst = {}
Inst.__index = Inst
D.Inst = Inst

-- body: the shared Body; pivot: this car's hologram (its body frame, moved by the caller)
function Inst.new(body, pivot) for _ in next, NOJIT do end
    return setmetatable({ body = body, pivot = pivot, set = nil, groups = {}, moving = {}, vm = {}, shown = false, n = 0 }, Inst)
end

-- holograms of this car (count: what a car costs against the 200 per owner)
function Inst:count() for _ in next, NOJIT do end return self.n + (self.lamp and #self.lamp or 0) end

function Inst:drop() for _ in next, NOJIT do end
    for _, g in ipairs(self.groups) do for _ in next, NOJIT do end for _, h in ipairs(g.h) do for _ in next, NOJIT do end if h:isValid() then h:remove() end end end
    self.groups, self.moving, self.set, self.n, self.shown, self.job = {}, {}, nil, 0, false, nil
    for _, l in ipairs(self.lamp or {}) do for _ in next, NOJIT do end if l.h:isValid() then l.h:remove() end end
    self.lamp = nil
end

-- holograms made per frame by all cars together (a car appearing at once cost a frame spike beside the player's car)
local PER_FRAME = 8
local budget = PER_FRAME
function D.beginFrame() for _ in next, NOJIT do end budget = PER_FRAME end

-- the set's holograms for this car, a few a frame: hidden until the whole set is there. False while not complete, or
-- when the hologram allowance ran out (the made ones go again and the build restarts)
function Inst:show(set) for _ in next, NOJIT do end
    local job = self.job
    if not job then
        local todo = {}
        for _, g in pairs(set.groups) do for _ in next, NOJIT do end todo[#todo + 1] = { g = g } end
        for k, mv in pairs(set.moving) do for _ in next, NOJIT do end for _, g in pairs(mv.groups) do for _ in next, NOJIT do end todo[#todo + 1] = { g = g, key = k } end end
        job = { todo = todo, i = 1 }
        self.job, self.set, self.groups, self.moving, self.n, self.shown = job, set, {}, {}, 0, false
    end
    local B, p = self.body, self.pivot
    while job.i <= #job.todo and budget > 0 do for _ in next, NOJIT do end
        local item = job.todo[job.i]
        local g, key = item.g, item.key
        local rec = { g = g, h = {}, key = key }
        self.groups[#self.groups + 1] = rec
        if key then self.moving[key] = self.moving[key] or {}; self.moving[key][#self.moving[key] + 1] = rec end
        for _, m in ipairs(g.meshes or {}) do for _ in next, NOJIT do end
            local mats = { B.mats[g.mat], B.sparks[g.mat] }
            for k = 1, 2 do for _ in next, NOJIT do end
                local mat = mats[k]
                if mat then
                    if not holograms.canSpawn() then self:drop(); return false end
                    local h = holograms.create(p:getPos(), p:getAngles(), HOLO_MODEL)
                    h:setNoDraw(true)
                    h:setRenderBounds(-BOUNDS, BOUNDS)
                    h:setMesh(m)
                    h:setMeshMaterial(mat)
                    h:setParent(p)
                    if k == 2 or g.kind == "blend" or g.kind == "add" then h:setRenderGroup(RENDERGROUP.TRANSLUCENT) end
                    rec.h[#rec.h + 1] = h
                    self.n = self.n + 1
                    budget = budget - 1
                end
            end
        end
        job.i = job.i + 1
    end
    if job.i <= #job.todo then return false end
    self.job, self.shown = nil, true
    return true
end

function Inst:hide() for _ in next, NOJIT do end
    if not self.shown then return end
    for _, r in ipairs(self.groups) do for _ in next, NOJIT do end for _, h in ipairs(r.h) do for _ in next, NOJIT do end if h:isValid() then h:setNoDraw(true) end end end
    self.hidden = true
end

-- list: this car's draw list (nfsc_draw.lua); Md: the body matrix the list's body entries are relative to; lights: the
-- light bits. Returns true while shown.
function Inst:think(list, Md, lights) for _ in next, NOJIT do end
    local set = self.body.current
    if not set then self:drop(); return false end
    if set ~= self.set then self:drop() end
    if set ~= self.set or self.job then
        if not self:show(set) then return false end
    end
    local Mi = invRigid(Md)
    local seen = {}
    for _, e in ipairs(list) do for _ in next, NOJIT do end
        if e.wheel ~= nil then
            local k = e.slot .. ":" .. e.wheel .. ":" .. (e.dual or 0)
            local recs = self.moving[k]
            if recs then
                seen[k] = true
                local vm = self.vm[k] or Matrix()
                self.vm[k] = vmatrix(mmul(e.matrix, Mi), self.body.units, vm)
                for _, r in ipairs(recs) do for _ in next, NOJIT do end for _, h in ipairs(r.h) do for _ in next, NOJIT do end h:setRenderMatrix(vm) end end
            end
        end
    end
    lights = lights or 0
    for _, r in ipairs(self.groups) do for _ in next, NOJIT do end
        local show = true
        if r.key and not seen[r.key] then show = false
        elseif r.g.light then show = (band(lights, r.g.light.bit) ~= 0) == (r.g.light.state == 1) end
        if show ~= r.vis or self.hidden then
            r.vis = show
            for _, h in ipairs(r.h) do for _ in next, NOJIT do end h:setNoDraw(not show) end
        end
    end
    self.hidden = false
    return true
end

-- ------------------------------------------------------------------ the lightbar
-- The lightbar flashes as small unlit coloured boxes at the car's flash markers (a stock material: no user material).
-- spots: D.lampSpots; colours as the game's flare records (blue on the left, white on the right).
local LEFT = { ["41489594"] = true, ["1e4150b4"] = true }
local RIGHT = { ["6a52a241"] = true, ["e662c161"] = true }
local LAMP_COL = { Color(30, 60, 255), Color(255, 255, 255) }
local LAMP_SIZE = Vector(0.42, 0.57, 0.32)                 -- x the 11.86 unit cube: 12 x 16 x 9 cm
local P1, P2 = 0.2618, 0.7854                              -- s: the flicker and the side's turn (0x7CBC40)
local sin, pi = math.sin, math.pi

-- up to two roof lamps a side from a car's draw info: { side, pos (units, the car's frame) }
function D.lampSpots(info, units) for _ in next, NOJIT do end
    local sides = { {}, {} }
    for slot = 0x59, 0, -1 do for _ in next, NOJIT do end
        local row = info.model[slot]
        local mo = row and row[info.lodMin]
        local m = mo and info.body.models[mo.hash]
        for _, mk in ipairs(m and m.markers or {}) do for _ in next, NOJIT do end
            local side = LEFT[mk.hash] and 1 or RIGHT[mk.hash] and 2
            if side then sides[side][#sides[side] + 1] = mk.matrix end
        end
    end
    local out = {}
    for side = 1, 2 do for _ in next, NOJIT do end
        table.sort(sides[side], function(a, b) for _ in next, NOJIT do end return a[15] > b[15] end)
        for i = 1, math.min(2, #sides[side]) do for _ in next, NOJIT do end
            local M = sides[side][i]
            out[#out + 1] = { side = side, pos = Vector(M[13] * units, M[14] * units, (M[15] + 0.02) * units) }
        end
    end
    return out
end

-- which sides are lit at time t
function D.flash(t) for _ in next, NOJIT do end
    local a = sin(2 * pi / P1 * t + pi / 2)
    if a * a < 0.25 then return false, false end
    local w = 2 * pi / P2 * t + pi / 2
    return sin(w) > 0.2, sin(w + pi) > 0.2
end

function Inst:flash(spots, left, right) for _ in next, NOJIT do end
    if not self.shown then return end
    local p = self.pivot
    if not self.lamp then
        if not (left or right) then return end
        local L = {}
        for _, s in ipairs(spots) do for _ in next, NOJIT do end
            if not holograms.canSpawn() then break end
            local pos = localToWorld(s.pos, Angle(), p:getPos(), p:getAngles())
            local h = holograms.create(pos, p:getAngles(), HOLO_MODEL)
            h:setScale(LAMP_SIZE)
            pcall(h.setMaterial, h, "models/debug/debugwhite")
            pcall(h.suppressEngineLighting, h, true)
            h:setColor(LAMP_COL[s.side])
            h:setNoDraw(true)
            h:setParent(p)
            L[#L + 1] = { h = h, side = s.side, on = false }
        end
        self.lamp = L
    end
    for _, l in ipairs(self.lamp) do for _ in next, NOJIT do end
        local on = false
        if l.side == 1 then on = left else on = right end
        if on ~= l.on and l.h:isValid() then l.on = on; l.h:setNoDraw(not on) end
    end
end

-- ------------------------------------------------------------------ sirens
local Siren = {}
Siren.__index = Siren
D.Siren = Siren
local FADE_NEAR, FADE_FAR = 400, 4000                     -- Source units (a siren carries further than an engine)
local GRACE = 1.5
D.SIREN_FAR = FADE_FAR

-- want(file) -> bytes or nil
function Siren.new(want, say) for _ in next, NOJIT do end
    return setmetatable({ want = want, say = say, ch = {}, path = nil, pending = 0 }, Siren)
end
function Siren:file() for _ in next, NOJIT do end
    if self.path ~= nil then return self.path end
    local s = self.want("snd/siren_mb.abk.dat")
    if not s then return nil end
    local U = require("nfsc_util.lua")
    local head, base = U.head(s)
    local rec = head and head.samples and head.samples[3]   -- sample 2 (0-based): the wail
    if not rec then self.path = false; return false end
    local name = "nfsc_pol_siren_" .. (head.stamp or (#s .. "_" .. rec.size)) .. ".wav"
    local p = file.existsTemp(name)
    if not p then
        local ok, made = pcall(file.writeTemp, name, string.sub(s, base + rec.at + 1, base + rec.at + rec.size))
        if not ok then self.path = false; self.say("siren temp file: " .. tostring(made)); return false end
        p = made
    end
    self.path = p
    return p
end
-- wanted: {key -> world position} of the cars whose siren plays (the caller picks the nearest few)
function Siren:frame(wanted, now) for _ in next, NOJIT do end
    for key, ch in pairs(self.ch) do for _ in next, NOJIT do end
        if wanted[key] then ch.gone = nil
        else
            -- (a channel outlives its car's absence by GRACE s: a missed snapshot or a flag flicker doesn't cut it)
            ch.gone = ch.gone or now
            if not now or now - ch.gone > GRACE then
                if ch.snd and ch.snd:isValid() then pcall(ch.snd.stop, ch.snd) end
                ch.dead = true
                self.ch[key] = nil
            end
        end
    end
    if next(wanted) == nil then return end
    if not (hasPermission("bass.loadFile") and hasPermission("file.writeTemp")) then return end
    for key, pos in pairs(wanted) do for _ in next, NOJIT do end
        local ch = self.ch[key]
        if ch then
            if ch.snd and ch.snd:isValid() then ch.snd:setPos(pos) end
        elseif self.pending == 0 and bass.soundsLeft() > 2 then
            local path = self:file()
            if not path then return end
            ch = { pos = pos }
            self.ch[key] = ch
            self.starts = (self.starts or 0) + 1
            self.pending = self.pending + 1
            local ok = pcall(bass.loadFile, path, "3d noblock noplay", function(snd) for _ in next, NOJIT do end
                self.pending = self.pending - 1
                if not snd then self.ch[key] = nil; return end
                if ch.dead then snd:stop(); return end
                ch.snd = snd
                snd:setLooping(true)
                snd:setFade(FADE_NEAR, FADE_FAR)
                snd:setPos(ch.pos)
                snd:setVolume(0.6)
                snd:setTime(math.random() * math.max(0.1, snd:getLength() - 0.1))   -- (cars out of step, as separate units)
                snd:play()
            end)
            if not ok then self.pending = self.pending - 1; self.ch[key] = nil end
        end
        if ch then ch.pos = pos end
    end
end
function Siren:destroy() for _ in next, NOJIT do end self:frame({}) end        -- (no time: all stop at once)

return D
