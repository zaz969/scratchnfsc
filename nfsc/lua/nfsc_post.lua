--@name NFSC post (client)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Car light flares and the visual treatment's vignette on the chip, as materials (PORT_EXCEPTIONS 21 / 30; port of
-- web/nfsc_post.js carFlares / randFloat / flareIntensity / emitFlare and index.html drawCarFlares).
--  * flares: the CRI flare list (0x7CB9F0) from the markers of the car's lod-min models, intensities by the car's light
--    bits (0x7CBC40), quads by 0x74D330 (view 1), drawn as the 'flares' technique draws them: world billboards on the
--    camera's right / up turned by angle about the view axis, texture x vertex colour, SRCALPHA / ONE, depth tested,
--    no depth write. Nitrous light trails (0x7CCAD0): the tail flares at 8 points between each of the last 3 frames.
--    DEVIATION: game metres -> Source units by CONFIG.UNITS; no occlusion test beyond the depth buffer (as the page).
--  * vignette: VisualTreatmentShader multiplies the final colour by UVESVIGNETTE.z; drawn over the HUD as a multiply
--    (ZERO / SRC_COLOR). The LUT grade and bloom are not applied (Starfall can't read the frame: PORT_EXCEPTIONS 30);
--    the NOS blur params are only read by the enhanced technique (not ported).
-- Files (hosted under post/, tools/export_chip_post.py): post.json, flares.png, vignette.png.
local U = require("nfsc_util.lua")
local CAM = require("nfsc_camera.lua")
local f32, band, bxor, rshift, lshift = U.f32, bit.band, bit.bxor, bit.rshift, bit.lshift
local sqrt, abs, trunc, rad, cos, sin, tan = math.sqrt, math.abs, U.trunc or function(x) for _ in next, NOJIT do end return x >= 0 and math.floor(x) or math.ceil(x) end, math.rad, math.cos, math.sin, math.tan

local P = {}
P.__index = P

-- o: { want = function(file) -> bytes or nil, units = Source units per metre }
function P.new(o) for _ in next, NOJIT do end
    return setmetatable({ want = o.want, units = o.units, seed = 0x12345678, list = {}, phase = 0,
        trail = { n = 0, pos = {}, ang = {} } }, P)
end

local function image(name, bytes, params) for _ in next, NOJIT do end
    local path = file.existsTemp(name) or file.writeTemp(name, bytes)
    return material.createFromImage(path, params)
end

-- think: the files, then the materials (one per call)
function P:load() for _ in next, NOJIT do end
    if self.ready then return true end
    if not self.data then
        local s = self.want("post/post.json")
        if not s then return false end
        self.data = json.decode(s)
        local mt, strong = {}, {}
        for _, m in ipairs(self.data.markers) do for _ in next, NOJIT do end mt[m.hash] = m.type end
        for _, t in ipairs(self.data.strong) do for _ in next, NOJIT do end strong[t] = true end
        self.mtype, self.strong = mt, strong
        return false
    end
    if not self.flareMat then
        local b = self.want("post/flares.png"); if not b then return false end
        self.flareMat = image("nfsc_post_flares.png", b, "smooth nocull mips")
        return false
    end
    if not self.vigMat then
        local b = self.want("post/vignette.png"); if not b then return false end
        self.vigMat = image("nfsc_post_vignette.png", b, "smooth")
    end
    self.ready = true
    return true
end

-- the chip is going: its materials go now, not when Starfall gets to them
function P:destroy() for _ in next, NOJIT do end
    for _, h in ipairs(self.hHolo or {}) do for _ in next, NOJIT do end if h.e:isValid() then pcall(h.e.remove, h.e) end end
    for _, m in pairs(self.hMesh or {}) do for _ in next, NOJIT do end if m then pcall(m.destroy, m) end end
    if self.hMat then pcall(self.hMat.destroy, self.hMat) end
    self.hHolo, self.hMesh, self.hMat = nil, nil, nil
    for _, k in ipairs({ "flareMat", "vigMat" }) do for _ in next, NOJIT do end
        local m = self[k]
        if m then pcall(m.destroy, m); self[k] = nil end
    end
    self.ready, self.data, self.list = false, nil, {}
end

-- 0x46DB70 bRandom float on the shared seed [0xA4D3D0]
local function u32(x) for _ in next, NOJIT do end return x % 4294967296 end
function P:randFloat(n) for _ in next, NOJIT do end
    local s = u32(self.seed)
    local rem = s % 0x7FFFFFFF
    local c = u32(bxor(s, 0x1D872B41))
    local t = u32(bxor(c, rshift(c, 5)))
    self.seed = u32(bxor(bxor(t, lshift(t, 27)), c))
    return f32(f32(rem * n) * f32(4.656612873077393e-10))
end

-- 0x7CB9F0: the flare list from the markers of slots 0x59 down to 0 (lod-min models of the draw info); a new list
-- (a new car or new parts) takes a new random phase (CRI +0x33C = 0x46DB70(1.0))
function P:setCar(info) for _ in next, NOJIT do end
    if not self.ready or self.info == info then return end
    self.info = info
    local out, brake = {}, { ["7a5b2f25"] = -1, ["7adf7ef8"] = -1 }
    for slot = 0x59, 0, -1 do for _ in next, NOJIT do end
        local row = info.model[slot]
        local mo = row and row[info.lodMin]
        local m = mo and info.body.models[mo.hash]
        if m and m.markers then
            for _, mk in ipairs(m.markers) do for _ in next, NOJIT do end
                local ty = self.mtype[mk.hash]
                local ok = ty ~= nil
                if ok and brake[mk.hash] then
                    local prev = brake[mk.hash]
                    if not (prev == slot or prev <= 0) then ok = false else brake[mk.hash] = slot end
                end
                if ok then
                    local M = mk.matrix
                    out[#out + 1] = { hash = mk.hash, type = ty, flags = self.strong[ty] and 2 or 4,
                        pos = Vector(M[13], M[14], M[15]), dir = Vector(M[9], M[10], M[11]), records = self.data.records[ty + 1] or {} }
                end
            end
        end
    end
    self.list = out
    self.phase = self:randFloat(1)
    self.trail = { n = 0, pos = {}, ang = {} }
end

local function sinR(r) for _ in next, NOJIT do end return CAM.sin16(trunc(f32(r * f32(10430.3779296875)))) end   -- 0x46DCD0
local TWO_PI, HALF = f32(6.2831854820251465), f32(1.5707963705062866)
local P1, P2, PI = f32(0.2617993950843811), f32(0.7853981852531433), f32(3.1415927410125732)
local function flash(t, ph, amp) for _ in next, NOJIT do end                      -- 0x41489594 / 0x1E4150B4 / 0x6A52A241 / 0xE662C161
    local a, b = sinR((TWO_PI / P1) * t + HALF), sinR((TWO_PI / P2) * t + ph + HALF)
    return b <= f32(0.2) and 0 or a * a * amp
end
-- 0x7CBC40: one entry's intensity for light bits L / broken B at time t; p4 0 (the car) or 8 (trail copies)
local function intensity(e, L, B, t, p4, idx, off) for _ in next, NOJIT do end
    local hl, hr, b54, b4c, b48, r5c, r58, c50, c44, c3c = 1, 1, 0.5, 0, 0.5, 0, 0, 0, 0, 0
    if band(p4, 8) == 0 then
        if band(L, 1) ~= 0 then hl = 1 end; if band(B, 1) ~= 0 then hl = 0 end
        if band(L, 2) ~= 0 then hr = 1 end; if band(B, 2) ~= 0 then hr = 0 end
    else hl, hr = 0, 0 end
    if off then hl, hr, b54, b48 = 0, 0, 0, 0 end      -- lights switched off (N): brake / reverse still light
    if band(L, 0x40) ~= 0 then r5c, r58 = 1, 1 end
    if band(B, 0x40) ~= 0 then r5c, r58 = 0, 0 end
    if band(L, 8) ~= 0 then b54 = 16.5 end; if band(B, 8) ~= 0 then b54 = 0 end
    if band(L, 0x10) ~= 0 then b48 = 16.5 end; if band(B, 0x10) ~= 0 then b48 = 0 end
    if band(L, 0x20) ~= 0 then b4c = 16.5 end; if band(B, 0x20) ~= 0 then b4c = 0 end
    if band(L, 0x40) ~= 0 then r5c = r5c + 16 end; if band(B, 0x40) ~= 0 then r5c = 0 end   -- [0x9CD7A8] = 16
    if band(L, 0x80) ~= 0 then r58 = r58 + 16 end; if band(B, 0x80) ~= 0 then r58 = 0 end
    if band(L, 0x1000) ~= 0 then c50 = 1 end; if band(L, 0x2000) ~= 0 then c44 = 1 end
    local wig = band(L, 0x4000) ~= 0
    if wig then c3c = 1 end
    if band(B, 0x1000) ~= 0 then c50 = 0 end; if band(B, 0x2000) ~= 0 then c44 = 0 end; if band(B, 0x4000) ~= 0 then c3c = 0 end
    local h, I = e.hash
    if h == "7adf7ef8" then I = r58
    elseif h == "7a5b2f25" then I = r5c
    elseif h == "31a66786" then I = b54
    elseif h == "bf700a79" then I = b48
    elseif h == "a2a2fc7c" then I = b4c
    elseif h == "9db90133" or h == "d09091c6" then
        local W = wig and sinR(f32(t * 12) + HALF) or nil
        if h == "9db90133" then I = wig and W * hl or hl else I = wig and (1 - W) * hr or hr end
    elseif h == "28cd78f5" then I = 1
    elseif h == "41489594" or h == "1e4150b4" then I = flash(t, 0, c50)
    elseif h == "6a52a241" or h == "e662c161" then I = flash(t, PI, c44)
    elseif h == "b4348dba" then
        local a, c = sinR((TWO_PI / P1) * t + HALF), sinR((idx * 1.5 + t) * 12 + HALF)
        I = sinR(f32(a * a * c * c3c * 3))
    else return 0 end
    if not (I > 0) then return 0 end
    return I > 1 and 1 or I
end

local NEAR, FAR = 30000, 40000                         -- [0x9EA4D8] / [0x9EA4DC] (squared metres)
-- 0x74D330 (view 1) for one entry at world p (Source units), world direction dir; v = the view
function P:emit(e, I, p, dir, v) for _ in next, NOJIT do end
    local K = self.units
    local rel = p - v.eye
    local depth = rel:dot(v.fwd) / K
    if not (depth > v.near) then return end
    local sx, sy = rel:dot(v.right) / K / (depth * v.tx), rel:dot(v.up) / K / (depth * v.ty)
    if not (abs(sx) <= 1 and abs(sy) <= 1) then return end          -- 0x70F1A0
    local d = (v.eye - p) / K
    local d2 = f32(d:dot(d))
    if not (d2 <= FAR) then return end
    local fade = 1
    if d2 > NEAR then fade = f32(1 - (d2 - NEAR) / (FAR - NEAR)) end
    local n = sqrt(d2)
    local dn = n == 0 and Vector(1, 0, 0) or d / n
    local facing = f32(dn:dot(dir))
    if band(e.flags, 1) ~= 0 then facing = abs(facing) elseif facing < 0 then facing = 0 end
    local scale = f32(depth * f32(1 / 360))                         -- view 1: 360
    local ang = rad(f32((sx + 1) * 0.5 * 240))                      -- [0xA6C094] = 240 degrees across the screen
    local ca, sa = cos(ang), sin(ang)
    local R, Up = v.right * ca + v.up * sa, v.up * ca - v.right * sa
    local slots, mat = self.data.slots, nil
    for _, rec in ipairs(e.records) do for _ in next, NOJIT do end
        local i = I
        if band(e.flags, 4) ~= 0 then i = f32(f32(facing ^ rec.exponent) * I); if not (i < 1) then i = 1 end end
        local size = f32((rec.size1 - rec.size0) * i + rec.size0)
        if size > 0 then
            local pos = p + dn * (rec.pull * K)
            local k = scale
            if k < rec.screen_min then k = rec.screen_min end
            if k > rec.screen_max then k = rec.screen_max end
            size = f32(size * k) * K
            local function cap(x) for _ in next, NOJIT do end x = x + x; return x > 255 and 255 or x end
            local cr, cg, cb, ca = trunc(cap(i * rec.r)), trunc(cap(i * rec.g)), trunc(cap(i * rec.b)), trunc(cap(i * rec.a * fade))
            if self.sink then
                self.sink(pos, ang, size, cr, cg, cb, ca, rec.slot + 1)       -- the hologram path (P:holoFlares)
            else
                render.setRGBA(cr, cg, cb, ca)
                local r = slots[rec.slot + 1]
                local u0, u1, v0, v1 = r[1], r[2], r[3], r[4]
                local a, b = R * size, Up * size
                local c1, c2, c3, c4 = pos - a + b, pos + a + b, pos + a - b, pos - a - b
                render.draw3DQuadUV({ c1[1], c1[2], c1[3], u0, v0 }, { c2[1], c2[2], c2[3], u1, v0 },
                    { c3[1], c3[2], c3[3], u1, v1 }, { c4[1], c4[2], c4[3], u0, v1 })
            end
            self.quads = self.quads + 1
        end
    end
end

-- postdrawtranslucentrenderables: the car's flares. c = { pivot, L, B, t (s), speed (m/s), nos, off }
local function viewOf(self, origin, va, fov, znear) for _ in next, NOJIT do end
    local fovh = rad(fov or 90) / 2
    local w, h = render.getResolution()
    if not (w and h and w > 0 and h > 0) then w, h = 16, 9 end
    local tx = tan(fovh) * (w / h) / (4 / 3)                         -- Source's fov is the 4:3 width
    return { eye = origin, va = va, fwd = va:getForward(), right = va:getRight(), up = va:getUp(), tx = tx, ty = tx * h / w,
        near = (znear or 3) / self.units }
end
function P:drawFlares(c) for _ in next, NOJIT do end
    self.quads = 0
    if not self.ready or #self.list == 0 or not c.pivot or not c.pivot:isValid() then return end
    local setup = render.getViewSetup()
    local v = viewOf(self, setup.origin, setup.angles, setup.fov, setup.znear)
    render.setMaterial(self.flareMat)
    render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE, BLENDFUNC.ADD)
    self.sink = nil
    self:flares(c, v)
    render.overrideBlend(false)
end
-- the flare quads of c for the view v, each to emit (drawn, or to self.sink)
function P:flares(c, v) for _ in next, NOJIT do end
    local t = f32(c.t + self.phase)
    local K = self.units
    local pv, pa = c.pivot:getPos(), c.pivot:getAngles()
    local function emit(origin, angle, at, p4, only) for _ in next, NOJIT do end
        for idx, e in ipairs(self.list) do for _ in next, NOJIT do end
            if only == nil or e.type == only then
                local I = intensity(e, c.L, c.B, t, p4, idx - 1, c.off)
                if I ~= 0 then
                    local lp = localToWorld(e.pos * K, Angle(), origin, angle)
                    if at then lp = at + (lp - origin) end
                    local dir = localToWorld(e.dir, Angle(), Vector(), angle)
                    self:emit(e, I, lp, dir, v)
                end
            end
        end
    end
    emit(pv, pa, nil, 0)
    -- light trails (0x7CCAD0): 3 frames of the car's place; speed > 0.2 and nitrous on: 8 copies of the tail flares
    -- (type 1) between each pair, p4 = 8
    local tr = self.trail
    tr.n = (tr.n + 1) % 3
    tr.pos[tr.n] = pv; tr.ang[tr.n] = pa
    if c.speed > 0.2 and c.nos and tr.pos[0] and tr.pos[1] and tr.pos[2] then
        for j = 3, 1, -1 do for _ in next, NOJIT do end
            local i1, i2 = (tr.n + j + 1) % 3, (tr.n + j + 2) % 3
            local a, b = tr.pos[i1], tr.pos[i2]
            for k = 1, 8 do for _ in next, NOJIT do end emit(a, tr.ang[i1], a + (b - a) * (k / 8), 8, 1) end
        end
    end
end

-- The same flares as client holograms, for a player without this chip's HUD (seen in GMod 2026-12-09: others heard the
-- siren but saw no lightbar). Workshop Starfall runs the 3D render hooks (postdrawtranslucentrenderables included) only
-- with render.hud, whose default is "HUD connected": the owner and the driver. Everyone else gets these from think: one
-- hologram per quad, a unit quad mesh per flare-sheet slot, one additive material (the chip's 40 user materials are
-- nearly all the body's), the quad's colour as the hologram's colour, premultiplied by its alpha (SRC_ALPHA / ONE).
-- The view is the player's eye. c as drawFlares; call every think, or holoHide.
local HOLO_MODEL = "models/hunter/blocks/cube025x025x025.mdl"
local HOLO_MAX = 64
local F_ADDITIVE, F_NOCULL = 128, 8192
function P:holoMaterial() for _ in next, NOJIT do end
    if self.hMat == nil then
        local ok, m = pcall(material.create, "UnlitGeneric")
        if not ok then self.hMat = false; return false end
        m:setInt("$flags", F_ADDITIVE + F_NOCULL)              -- (depth tested; the bank's default is IGNOREZ)
        m:setTexture("$basetexture", self.flareMat:getTexture("$basetexture"))
        m:recompute()
        self.hMat = m
    end
    return self.hMat
end
function P:holoMesh(k) for _ in next, NOJIT do end
    self.hMesh = self.hMesh or {}
    local m = self.hMesh[k]
    if m == nil then
        local r = self.data.slots[k]
        local u0, u1, v0, v1 = r[1], r[2], r[3], r[4]
        local n = Vector(-1, 0, 0)
        -- hologram space: x towards the viewer's forward, y = -right, z = up (corner c1 = pos - R + Up as in emit)
        local a, b = { pos = Vector(0, 1, 1), normal = n, u = u0, v = v0 }, { pos = Vector(0, -1, 1), normal = n, u = u1, v = v0 }
        local c, d = { pos = Vector(0, -1, -1), normal = n, u = u1, v = v1 }, { pos = Vector(0, 1, -1), normal = n, u = u0, v = v1 }
        local ok, made = pcall(mesh.createFromTable, { a, b, c, a, c, d })
        m = ok and made or false
        self.hMesh[k] = m
    end
    return m
end
function P:holoHide(from) for _ in next, NOJIT do end
    local H = self.hHolo
    if not H then return end
    for i = from or 1, #H do for _ in next, NOJIT do end
        local h = H[i]
        if h.shown then h.shown = false; if h.e:isValid() then h.e:setNoDraw(true) end end
    end
end
function P:holoFlares(c) for _ in next, NOJIT do end
    self.quads = 0
    if not self.ready or #self.list == 0 or not c.pivot or not c.pivot:isValid() then self:holoHide(); return end
    local mat = self:holoMaterial()
    if not mat then return end
    local H = self.hHolo or {}
    self.hHolo = H
    local v = viewOf(self, eyePos(), eyeAngles(), c.fov, 3)
    local va, n = v.va, 0
    local cap = c.maxQuads or HOLO_MAX                     -- (the police chip: a share per car of the 200 holograms)
    self.sink = function(pos, ang, size, r, g, b, a, k) for _ in next, NOJIT do end
        if n >= cap then return end
        n = n + 1
        local h = H[n]
        if not h then
            if not holograms.canSpawn() then n = n - 1; return end
            local ok, e = pcall(holograms.create, pos, Angle(), HOLO_MODEL)
            if not ok then n = n - 1; return end
            e:setRenderBounds(Vector(-8, -512, -512), Vector(8, 512, 512))
            e:setMeshMaterial(mat)
            e:setRenderGroup(RENDERGROUP.TRANSLUCENT)
            h = { e = e, shown = true }
            H[n] = h
        end
        local e = h.e
        if not e:isValid() then return end
        if h.k ~= k then
            local m = self:holoMesh(k)
            if not m then return end
            h.k = k
            e:setMesh(m)
        end
        e:setPos(pos)
        e:setAngles(Angle(va[1], va[2], va[3] - math.deg(ang)))   -- roll by -ang: R = right cos + up sin
        e:setScale(Vector(1, size, size))
        local s = a / 255
        e:setColor(Color(trunc(r * s), trunc(g * s), trunc(b * s), 255))
        if not h.shown then h.shown = true; e:setNoDraw(false) end
    end
    self:flares(c, v)
    self.sink = nil
    self:holoHide(n + 1)
end

-- the headlight beam (user 2026-12-07; not the game's lighting): one white projected texture from between the
-- headlight flare markers (workshop Starfall's light.createProjected). Call every think; on = false takes it away.
local BEAM = { far = 1400, hfov = 90, vfov = 50, bright = 3, pitch = 6 }
function P:headlight(on, pivot) for _ in next, NOJIT do end
    local list = self.list
    if not (on and list and pivot and pivot:isValid()) then
        if self.beam then pcall(self.beam.remove, self.beam); self.beam = nil end
        return
    end
    if self.beamList ~= list then                          -- the markers' mean place and direction, car frame
        self.beamList, self.beamPos = list, nil
        local p, d, n = Vector(), Vector(), 0
        for _, e in ipairs(list) do for _ in next, NOJIT do end
            if e.hash == "9db90133" or e.hash == "d09091c6" then p = p + e.pos; d = d + e.dir; n = n + 1 end
        end
        if n > 0 then
            self.beamPos = p / n * self.units
            self.beamAng = Angle(BEAM.pitch, math.deg(math.atan2(d[2], d[1])), 0)
        end
    end
    if not self.beamPos then return end
    local pos, ang = localToWorld(self.beamPos, self.beamAng, pivot:getPos(), pivot:getAngles())
    pos = pos + ang:getForward() * 6
    local b = self.beam
    if not b then
        if self.beamFailed then return end
        local ok, made = pcall(light.createProjected)
        if not ok then self.beamFailed = true; return end
        b = made
        b:setTexture("effects/flashlight001")
        b:setColor(Color(255, 255, 255))
        b:setBrightness(BEAM.bright)
        b:setNearZ(8); b:setFarZ(BEAM.far)
        b:setHorizontalFOV(BEAM.hfov); b:setVerticalFOV(BEAM.vfov)
        b:setEnableShadows(false)
        self.beam = b
    end
    b:setPos(pos); b:setAngles(ang); b:update()
end

-- drawhud: the vignette multiplied over the screen
function P:drawVignette() for _ in next, NOJIT do end
    if not self.ready then return end
    local w, h = render.getResolution()
    render.setMaterial(self.vigMat)
    render.overrideBlend(true, BLEND.ZERO, BLEND.SRC_COLOR, BLENDFUNC.ADD)
    render.setRGBA(255, 255, 255, 255)
    render.drawTexturedRect(0, 0, w, h)
    render.overrideBlend(false)
end

return P
