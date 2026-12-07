--@name NFSC sound (client)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The car's sound on the chip (playbook Phase 4 'Sound bank', 5.7; PORT_EXCEPTIONS 20). The driver is the web port's,
-- bit-identical (nfsc_sfxdrv.lua on nfsc_carsound / sfxstate / sfxctl / sfx3d: tools/parity.py --sound); its per-frame
-- output (four Ginsu streams' rpm / gain / pitch, voice operations) is played on bass channels:
--  * a Ginsu stream = the two baked steady-rpm loops around its rpm (web/bake_sound.js), equal-power crossfaded, each
--    pitched by rpm / its loop rpm (APPROX: replaces the granular synth, which bass can't run);
--  * a bank voice = its sample's WAV (a looped sample plays its loop only: APPROX, no loop points in bass);
--  * the engine low-pass (E+0x134) is not applied (no filters in bass); the skid grain chain plays its first grain
--    looped (APPROX);
--  * at most VOICES channels (bass: 20 per owner per machine, shared with every chip): the loudest voices get them.
-- Files (hosted under snd/): common.json (the driver's tables), <gin>.dat, <bank>.dat; each WAV becomes a temp file
-- when a voice first needs it (paced: WRITES per frame).
-- The driver's car plays in 2D with the chase camera as the listener; everyone else hears it in 3D at the car (bass
-- does the distance and the direction; the driver's distance gain is off for them).

local U = require("nfsc_util.lua")
local UT = require("nfsc_sfxutil.lua")
local CS = require("nfsc_carsound.lua")
local S3 = require("nfsc_sfx3d.lua")
local SS = require("nfsc_sfxstate.lua")
local X = require("nfsc_sfxctl.lua")
local D = require("nfsc_sfxdrv.lua")
local min, max, sqrt, floor = math.min, math.max, math.sqrt, math.floor

local VOICES, SPARE, PENDING, WRITES = 15, 2, 3, 2
local FADE_NEAR, FADE_FAR = 300, 2500          -- 3D fade (Source units; playbook: sound within 2500 units)
local MIN_GAIN = 0.004
local HOLD = 1.6                                 -- a voice on a channel ranks this much louder (no churn at the budget's edge)
local IDLE_KEEP = 1.5                            -- s a silent engine loop keeps its channel

local M = {}
M.__index = M

local function datOf(s) for _ in next, NOJIT do end
    local head, base = U.head(s)
    if not head then return nil end
    return { head = head, dat = s, base = base }
end

-- ctx: {want(file) -> string | nil (nfsc_cl.lua's download / local read), say(msg)}
function M.new(ctx) for _ in next, NOJIT do end
    local self = setmetatable({ ctx = ctx, files = {}, voices = {}, chans = {}, pending = 0, writes = 0, serial = 0,
        vol = 1, drv = nil, ok = true }, M)
    return self
end
function M:common() for _ in next, NOJIT do end
    if self.C then return self.C end
    local s = self.ctx.want("snd/common.json")
    if not s then return nil end
    local C = json.decode(s, true)
    CS.setConsts(C.consts); UT.setConsts(C.consts); S3.setConsts(C.consts, UT); X.setConsts(C.consts, UT)
    self.db = SS.AttribDB.new(C.attrib)
    self.fe = D.FeSfx.new(C.fe)
    self.C = C
    return C
end
function M:file(name) for _ in next, NOJIT do end
    if name == nil then return nil end
    local f = self.files[name]
    if f ~= nil then return f or nil end
    local s = self.ctx.want("snd/" .. name .. ".dat")
    if not s then return nil end
    f = datOf(s)
    self.files[name] = f or false
    return f
end

-- the driver for a car (the controller's sim car or the proxy): stock = the car's stock data (its upgrade types),
-- levels: installed levels by type (0-based keys), attrs: the installed attributes (NFSC.applyPerformance)
function M:setCar(name, stock, car, levels, attrs) for _ in next, NOJIT do end
    if not self:common() then return false end
    if self.drv and self.drv.car == car and self.carName == name and self.attrs == attrs then return true end
    self.attrs = attrs
    local ok, drv = pcall(D.CarSfx.new, { db = self.db, audiosystem = self.C.audiosystem, ftol = UT.ftol }, name, stock, car, levels, attrs)
    if not ok then self.ctx.say("no sound for " .. name .. ": " .. tostring(drv)); self.ok = false; return false end
    -- the files only the last driver used (another car's engine / exhaust banks and gins) let go, here and in the
    -- download store: they stayed for good, a few MB for every car driven this session
    local old = self.drv
    if old then
        local keep = {}
        for k = 1, 4 do for _ in next, NOJIT do end if drv.gins[k] then keep[drv.gins[k]] = true end end
        for _, b in pairs(drv.banks) do for _ in next, NOJIT do end if b then keep[b] = true end end
        local function drop(n) for _ in next, NOJIT do end
            if n and not keep[n] and self.files[n] ~= nil then
                self.files[n] = nil
                if self.ctx.forget then self.ctx.forget("snd/" .. n .. ".dat") end
            end
        end
        for k = 1, 4 do for _ in next, NOJIT do end drop(old.gins[k]) end
        for _, b in pairs(old.banks) do for _ in next, NOJIT do end drop(b) end
    end
    self.drv, self.carName, self.infoDone = drv, name, false
    self:stopCar()
    return true
end
-- the bank / gin heads into the driver once they are here
function M:prepare() for _ in next, NOJIT do end
    local drv = self.drv
    if self.infoDone or not drv then return self.infoDone end
    local mins, all = {}, true
    for k = 1, 4 do for _ in next, NOJIT do end
        local g = drv.gins[k]
        if g then local f = self:file(g); if f then mins[k] = f.head.min else all = false; mins[k] = 0 end else mins[k] = 0 end
    end
    for _, b in pairs(drv.banks) do for _ in next, NOJIT do end
        if b and not drv.bankInfo[b] then
            local f = self:file(b)
            if f then
                local info = { n = #f.head.samples }
                for i, smp in ipairs(f.head.samples) do for _ in next, NOJIT do end info[i - 1] = smp and { loop = smp.loop, rate = smp.rate, frames = smp.frames } or false end
                drv:setBankInfo(b, info)
            else all = false end
        end
    end
    if all then drv:setSynthRanges(mins); self.infoDone = true end
    return self.infoDone
end

-- ------------------------------------------------------------------ logical voices
-- voice: {file, idx (0-based sample / loop), loop, gain, pitch, pan, once (one-shot), d3 (3D)}
function M:op(o, d3, doppler) for _ in next, NOJIT do end
    local V = self.voices
    if o.op == "play" then
        local idx = o.i
        if o.seq then idx = o.seq[1] end                    -- APPROX: the grain chain's first grain, looped
        if idx == nil then return end
        local id = o.id
        if id == nil then self.serial = self.serial + 1; id = "#" .. self.serial end
        local loop = o.loop == true or o.seq ~= nil
        local old = V[id]
        V[id] = { file = o.bank, idx = idx, loop = loop, gain = o.gain or 0, pitch = o.pitch or 1, pan = o.pan or 0, once = not loop, d3 = d3, born = timer.realtime() }
        if old and old.ch then self:release(old) end
    else
        local v = V[o.id]
        if not v then return end
        if o.op == "stop" then v.gain = 0; v.dead = true
        else
            if o.gain ~= nil then v.gain = o.gain end
            if o.pitch ~= nil then v.pitch = o.pitch end
            if o.pan ~= nil then v.pan = o.pan end
        end
    end
end
-- the four Ginsu streams as baked loops: two around each stream's rpm
function M:engineVoices(out, d3) for _ in next, NOJIT do end
    local drv, V = self.drv, self.voices
    local e = out.engine
    for k = 1, 4 do for _ in next, NOJIT do end
        local g = drv.gins[k]
        local f = g and self:file(g)
        local keep = {}
        if f then
            local L = f.head.loops
            local rpm = e.rpm[k]
            local j = 1
            while j < #L - 1 and L[j + 1].rpm <= rpm do for _ in next, NOJIT do end j = j + 1 end
            local a, b = L[j], L[j + 1] or L[j]
            local w = b.rpm > a.rpm and U.clamp((rpm - a.rpm) / (b.rpm - a.rpm), 0, 1) or 0
            local base = e.gain[k]
            for n, sel in ipairs({ { j, a, sqrt(1 - w) }, { j + 1, b, sqrt(w) } }) do for _ in next, NOJIT do end
                local id = "g" .. k .. ":" .. sel[1]
                keep[id] = true
                local v = V[id]
                local gain = base * sel[3]
                local pitch = e.pitch[k] * rpm / sel[2].rpm
                if not v then v = { file = g, idx = sel[1] - 1, loop = true, gin = true, d3 = d3 }; V[id] = v end
                v.gain, v.pitch, v.pan, v.dead = gain, pitch, e.pan, nil
            end
        end
        -- loops out of use keep their channels silent for IDLE_KEEP s (rpm coming back reuses them, no reload)
        local now = timer.realtime()
        for id, v in pairs(V) do for _ in next, NOJIT do end
            if v.gin and string.sub(id, 1, #("g" .. k .. ":")) == "g" .. k .. ":" and not keep[id] then
                if v.gain > 0 or not v.idle then v.idle = now end
                v.gain = 0
                if now - v.idle > IDLE_KEEP then v.dead = true end
            elseif keep[id] then v.idle = nil end
        end
    end
end

-- ------------------------------------------------------------------ channels
local function setIf(ch, field, v, f, eps) for _ in next, NOJIT do end
    if ch[field] == nil or math.abs(ch[field] - v) > eps then ch[field] = v; f(v) end
end
function M:release(v) for _ in next, NOJIT do end
    local ch = v.ch
    v.ch = nil
    if not ch then return end
    ch.dead = true
    if ch.snd and ch.snd:isValid() then pcall(ch.snd.stop, ch.snd) end
    self.chans[ch] = nil
end
-- the voice's WAV as a temp file (paced); nil while waiting
function M:path(v) for _ in next, NOJIT do end
    local f = self:file(v.file)
    if not f then return nil end
    local list = f.head.kind == "gin" and f.head.loops or f.head.samples
    local rec = list[v.idx + 1]
    if not rec then v.dead = true; return nil end
    -- the export stamp (or, for files baked without one, the file and sample sizes) keeps an updated file from meeting
    -- an older temp copy: the hosted data folder is updated in place
    local ver = f.head.stamp or (#f.dat .. "_" .. rec.size)
    local name = "nfsc_snd_" .. string.gsub(v.file, "[^%w]", "_") .. "_" .. ver .. "_" .. v.idx .. ".wav"
    local p = file.existsTemp(name)
    if p then return p end
    if self.writes >= WRITES then return nil end
    self.writes = self.writes + 1
    local ok, made = pcall(file.writeTemp, name, string.sub(f.dat, f.base + rec.at + 1, f.base + rec.at + rec.size))
    if not ok then self.ctx.say("sound temp file: " .. tostring(made)); return nil end
    return made
end
function M:load(v, worldPos) for _ in next, NOJIT do end
    if self.pending >= PENDING then return end
    local path = self:path(v)
    if not path then return end
    local ch = { voice = v, d3 = v.d3 }
    v.ch = ch
    self.chans[ch] = true
    self.pending = self.pending + 1
    if NFSC_MOCK then NFSC_MOCK.loads = NFSC_MOCK.loads or {}; local k = (v.gin and "gin" or (v.once and "once" or "loop")) .. " " .. v.file; NFSC_MOCK.loads[k] = (NFSC_MOCK.loads[k] or 0) + 1 end
    local flags = v.d3 and "3d noblock noplay" or "noblock noplay"
    local ok = pcall(bass.loadFile, path, flags, function(snd) for _ in next, NOJIT do end
        self.pending = self.pending - 1
        if not snd then ch.dead = true; self.chans[ch] = nil; if v.ch == ch then v.ch = nil end; return end
        if ch.dead or v.ch ~= ch then snd:stop(); return end
        ch.snd = snd
        if v.loop then snd:setLooping(true) end
        if ch.d3 then snd:setFade(FADE_NEAR, FADE_FAR); if v.pos or worldPos then snd:setPos(v.pos or worldPos) end end
        snd:setVolume(0)
        snd:play()
        ch.started = timer.realtime()
        ch.len = snd:getLength()
    end)
    if not ok then self.pending = self.pending - 1; v.ch = nil; self.chans[ch] = nil end
end
function M:stopCar() for _ in next, NOJIT do end
    for id, v in pairs(self.voices) do for _ in next, NOJIT do end if not v.fe then self:release(v); self.voices[id] = nil end end
end
function M:stopAll() for _ in next, NOJIT do end
    for _, v in pairs(self.voices) do for _ in next, NOJIT do end self:release(v) end
    self.voices = {}
end

-- one render tick: the driver's frame (car sound) and the channels
-- wb: the render state's world body; view: {pos, fwd, up (physics), V, camDt} for the 2D listener, nil for 3D;
-- worldPos: the car in the world (3D); on: the car is heard at all
function M:frame(dt, wb, view, worldPos, on) for _ in next, NOJIT do end
    self.writes = 0
    local drv = self.drv
    if on and drv and self:prepare() then
        local d3 = view == nil
        local ok, out = pcall(drv.update, drv, dt, wb, view)
        if not ok then self.ctx.say("sound stopped: " .. tostring(out)); self.drv = nil; self:stopCar()
        else
            self.doppler = d3 and 1 or out.doppler
            self.master = out.master
            for _, o in ipairs(out.ops) do for _ in next, NOJIT do end self:op(o, d3) end
            self:engineVoices(out, d3)
        end
    elseif not on then self:stopCar() end
    self:sirenVoice(on and self.siren == true, view == nil)
    self:mix(worldPos)
end
-- the police siren (self.siren, set by nfsc_cl.lua): the looping wail of siren_mb.abk (sample 2). APPROX level.
function M:sirenVoice(on, d3) for _ in next, NOJIT do end
    local v = self.voices.siren
    if v and (not on or v.d3 ~= d3) then self:release(v); self.voices.siren = nil; v = nil end
    if on and not v then self.voices.siren = { file = "siren_mb.abk", idx = 2, loop = true, gain = 0.5, pitch = 1, pan = 0, d3 = d3 } end
end
-- an impact at `speed` m/s (nfsc_cl.lua COL): one of the game's collision stitch samples by strength. APPROX: the
-- stitch tables are not traced; the samples (picked by length and spectrum, web/bake_sound.js), levels and thresholds
-- are chosen.
local HITS = { { 3, 4, 22, 25 }, { 219, 222, 223, 226 }, { 324, 327, 330, 333 } }
function M:impact(speed, d3, pos) for _ in next, NOJIT do end
    local set = HITS[speed < 4 and 1 or speed < 12 and 2 or 3]
    self.serial = self.serial + 1
    self.voices["hit" .. self.serial] = { file = "stich_collision_mb.abk", idx = set[1 + self.serial % #set], loop = false, once = true,
        gain = U.clamp(speed / 12, 0.2, 0.8), pitch = 0.95 + math.random() * 0.1, pan = 0, d3 = d3, pos = pos, born = timer.realtime() }
    if NFSC_MOCK then NFSC_MOCK.impacts = (NFSC_MOCK.impacts or 0) + 1 end
end
-- an FE sound index (the G menu's ctx.onSound)
function M:feSound(i) for _ in next, NOJIT do end
    if not self:common() then return end
    for _, o in ipairs(self.fe:play(i)) do for _ in next, NOJIT do end
        if o.op == "play" and not self:file(o.bank) then return end
        self:op(o, false)
        local id = o.id
        if o.op == "play" then for _, v in pairs(self.voices) do for _ in next, NOJIT do end if v.file == o.bank and v.born and v.born >= timer.realtime() then v.fe = true end end end
        if id and self.voices[id] then self.voices[id].fe = true end
    end
end
-- the loudest voices on channels; volumes / pitches / pans sent when they change
function M:mix(worldPos) for _ in next, NOJIT do end
    local V = self.voices
    local master, dop = (self.master or D.LEVEL.master) * self.vol, self.doppler or 1
    local now = timer.realtime()
    local list = {}
    for id, v in pairs(V) do for _ in next, NOJIT do end
        local ch = v.ch
        if v.once and ch and ch.snd and ch.len and now - ch.started > ch.len / max(0.05, v.pitch * dop) + 0.1 then v.dead = true end
        if v.once and not ch and v.born and now - v.born > 1 then v.dead = true end   -- never got a channel in time
        if v.dead and (v.gain <= 0 or v.once) then self:release(v); V[id] = nil
        else
            v.eff = v.gain * master
            v.rank = v.eff * (v.ch and HOLD or 1) + (v.ch and v.idle and 1e-6 or 0)
            list[#list + 1] = v
        end
    end
    table.sort(list, function(a, b) for _ in next, NOJIT do end return a.rank > b.rank end)
    local used = 0
    for ch in pairs(self.chans) do for _ in next, NOJIT do end used = used + 1 end
    local budget = min(VOICES, used + bass.soundsLeft() - SPARE)
    for n, v in ipairs(list) do for _ in next, NOJIT do end
        local ch = v.ch
        local want = n <= budget and (v.eff > MIN_GAIN or (ch ~= nil and v.idle ~= nil))
        if want then
            if not ch then self:load(v, worldPos)
            elseif ch.snd then
                local s = ch.snd
                setIf(ch, "vol", v.eff, function(x) for _ in next, NOJIT do end s:setVolume(x) end, 0.002)
                setIf(ch, "rate", v.pitch * dop, function(x) for _ in next, NOJIT do end s:setPitch(x) end, 0.002)
                if ch.d3 then if worldPos and not v.pos then s:setPos(worldPos) end
                else setIf(ch, "pan", v.pan, function(x) for _ in next, NOJIT do end s:setPan(x) end, 0.01) end
            end
        elseif ch then self:release(v) end
    end
end

-- the FE sound table for the G menu's host (0x46BB78E9: {hash, index}), nil until common.json is here
function M:feMap() for _ in next, NOJIT do end if self:common() then return self.fe.map end return nil end
function M:destroy() for _ in next, NOJIT do end self:stopAll(); self.drv = nil end
return M
