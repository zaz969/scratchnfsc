--@name NFSC HUD (client)
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The in-drive HUD on the chip (playbook Phase 4 'HUD on the chip', 5.10 hooks): HUD_SingleRace on the FEng engine
-- (nfsc_fengine.lua, nfsc_hud.lua: bit-identical to the web port's polys, tools/parity.py --hud), drawn as the web
-- page's FE drawer (web/nfsc_fedraw.js) draws the game's FE poly list:
--   FEShader (IDI_FE_FX): colour.rgb x 2 (clamped), colour.a x 1, pixel = texture x colour;
--   FE_MASK (0x721F40): rgb = tex0.rgb x colour.rgb, a = tex0.a x tex1.a x colour.a;
--   texture state (0x7141D0): +0x3A blend 0 off, 1 SRCALPHA/INVSRCALPHA, 2 SRCALPHA/ONE, 3 ZERO/INVSRCCOLOR,
--   5 DESTALPHA/INVDESTALPHA, 6 DESTALPHA/ONE; +0x33 bit 0 / 1 = U / V wrap (else clamp); polys in submission order.
-- The game's 640 x 480 virtual screen is stretched over the screen, as the D3D viewport (and the page) does.
-- Chip specifics (Starfall): drawPoly takes one texture and one colour, so a masked poly is composited first into a
-- render target (tex0 x colour, then alpha x the mask texture's alpha at its own uvs) in renderoffscreen and drawn from
-- there; a poly's colour is its first vertex's (the HUD's polys have one colour each: checked offline).
-- DEVIATION (Starfall): a texture with only one wrapped axis wraps both ("noclamp" is the only wrap flag image
-- materials take); the alpha test (state +0x39, ALPHAREF 0x5F) is not applied (no HUD texture uses it).

local U = require("nfsc_util.lua")
local FE = require("nfsc_fengine.lua")
local HUD = require("nfsc_hud.lua")
local CAM = require("nfsc_camera.lua")
local f32, trunc = U.f32, U.trunc
local band, rshift = bit.band, bit.rshift
local min, max, floor = math.min, math.max, math.floor

local RT_SIZE = 1024
local WRITES_PER_FRAME = 2              -- texture temp files written per frame at most (playbook 5.1: pace writes)

local H = {}
H.__index = H

-- dat: the whole <set>.dat (tools/export_chip_fe.py); car: the car the HUD reads (the driver's or the proxy)
-- (yields between the head's decode and the engine's build when run in a coroutine: H.loader)
function H.new(dat, car, tag, yielding) for _ in next, NOJIT do end
    local self = setmetatable({}, H)
    local head, base = U.head(dat)
    local n = base - 8
    self.head = head
    if yielding then coroutine.yield() end
    self.dat, self.base, self.tag = dat, 8 + n, tag or "hud"
    local hd = self.head
    FE.init(hd.index, CAM)
    self.data = { index = hd.index, packages = hd.packages, fonts = hd.fonts, strings = hd.strings, tex = hd.tex,
        languageSlots = { "Global", "InGame" } }
    self.eng = FE.Engine.new(self.data)
    self.eng.cull = true                                   -- off-screen text gets no glyphs (nfsc_fengine.lua textOff)
    self.pkg = self.eng:openPackage("HUD_SingleRace.fng", 0)
    self.hud = HUD.Hud.new(self.pkg, self.data.strings, { car = car })
    self.car = car
    self.mats = {}                       -- texture key -> image material (nil while its file isn't written)
    self.polys = {}
    return self
end

-- H.new over two frames: step() returns the HUD once built, else nil
function H.loader(dat, car, tag) for _ in next, NOJIT do end
    local out
    local co = coroutine.create(function() for _ in next, NOJIT do end out = H.new(dat, car, tag, true) end)
    return { step = function() for _ in next, NOJIT do end
        if out then return out end
        coroutine.resume(co)                               -- (Starfall's resume is unprotected: an error goes up)
        return out
    end }
end

local function key(h) for _ in next, NOJIT do end return string.format("%08x", U.u32(h)) end

-- the texture's image material, its temp file written here (think) when missing; nil until then, false for a texture
-- the set doesn't have (drawn as nothing, never asked again)
function H:material(h, allowWrite) for _ in next, NOJIT do end
    local k = key(h)
    local m = self.mats[k]
    if m ~= nil then return m end
    if not allowWrite then return nil end
    local T = self.head.tex.textures
    local t = U.key(T, k) or U.key(T, self.head.tex.defaultalpha)
    if not t then self.mats[k] = false; return false end
    local name = "nfsc_fe_" .. self.head.stamp .. "_" .. k .. ".png"
    local path = file.existsTemp(name)
    if not path then
        if self.writes >= WRITES_PER_FRAME then return nil end
        self.writes = self.writes + 1
        path = file.writeTemp(name, string.sub(self.dat, self.base + t.png.at + 1, self.base + t.png.at + t.png.size))
    end
    local st = t.state or {}
    m = material.createFromImage(path, (st.wrap and st.wrap ~= 0) and "smooth noclamp" or "smooth")
    self.mats[k] = { m = m, state = st }
    return self.mats[k]
end

-- think: the HUD's frame (0x5E6F70), the FEng tick (ftol([0xA99A5C] x 1200): 0x5BB510 -> 0x600C90) and the render
function H:frame(car, dt) for _ in next, NOJIT do end
    self.hud:update(car)
    self.eng:tick(trunc(f32(dt * 1200.0)))
    self.polys = self.eng:render()
    self:layout()
end
-- the textures of self.polys (temp files paced) and the masked polys' places in the render target; the G menu's drawer
-- (nfsc_menucl.lua) shares this and the draw with its own poly list.
-- The engine keeps an object's polys (o.ro) until the object changes, so a list of the same poly tables as the last
-- one is the same picture: nothing is laid out, composited or rebuilt for it (chip cost; the draw is unchanged).
-- CHIP (cost): a poly wholly outside the 640 x 480 FE screen (stretched over the whole screen) draws nothing, so the
-- drawer leaves it out (a long list's rows past the visible ones: the car list had ~1500 such glyphs). Kept on the
-- poly: the engine keeps an unchanged poly's object and makes a new one when it changes.
local function offScreen(p) for _ in next, NOJIT do end
    local o = p._off
    if o ~= nil then return o end
    local V = p.verts
    local v = V[1]
    local x0, y0, x1, y1 = v.x, v.y, v.x, v.y
    for i = 2, #V do for _ in next, NOJIT do end
        v = V[i]
        local x, y = v.x, v.y
        if x < x0 then x0 = x elseif x > x1 then x1 = x end
        if y < y0 then y0 = y elseif y > y1 then y1 = y end
    end
    o = x1 <= 0 or y1 <= 0 or x0 >= 640 or y0 >= 480
    p._off = o
    return o
end

function H:layout() for _ in next, NOJIT do end
    local P, last = self.polys, self.lastPolys
    if last and not self.pending and #last == #P then
        local same = true
        for i = 1, #P do for _ in next, NOJIT do end if P[i] ~= last[i] then same = false; break end end
        if same then return end
    end
    self.lastPolys = P
    self.writes = 0
    local pending = false
    for _, p in ipairs(P) do for _ in next, NOJIT do end
        if not offScreen(p) then
            local m = self:material(p.tex, true)
            if m == nil then pending = true end
            if p.mask and self:material(p.mask, true) == nil then pending = true end
        end
    end
    self.pending = pending
    -- the masked polys' places in the render target (shelves by their 640 x 480 bounding boxes)
    local x, y, row = 0, 0, 0
    for _, p in ipairs(P) do for _ in next, NOJIT do end
        p.rt = nil
        if p.mask and not p._off then
            local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
            for _, v in ipairs(p.verts) do for _ in next, NOJIT do end x0 = min(x0, v.x); y0 = min(y0, v.y); x1 = max(x1, v.x); y1 = max(y1, v.y) end
            local w, h = floor(x1) - floor(x0) + 2, floor(y1) - floor(y0) + 2
            if x + w > RT_SIZE then x = 0; y = y + row; row = 0 end
            if y + h <= RT_SIZE and w <= RT_SIZE then
                p.rt = { dx = x - floor(x0) + 1, dy = y - floor(y0) + 1 }
                x = x + w
                if h > row then row = h end
            end
        end
    end
    self.rtDirty = true
    self.batch = nil
end

-- the FE vertex colour (ARGB, RGB halved) as FEShader uses it
local function colour(c) for _ in next, NOJIT do end
    local a = rshift(c, 24)
    local r, g, b = band(rshift(c, 16), 255), band(rshift(c, 8), 255), band(c, 255)
    return min(255, r * 2), min(255, g * 2), min(255, b * 2), a
end
-- the blend of state +0x3A (0x7141D0); 1 is the surface library's own blend
local function blend(mode) for _ in next, NOJIT do end
    if mode == 1 then render.overrideBlend(false); return true end
    if mode == 2 then render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE, BLENDFUNC.ADD); return true end
    if mode == 3 then render.overrideBlend(true, BLEND.ZERO, BLEND.ONE_MINUS_SRC_COLOR, BLENDFUNC.ADD); return true end
    if mode == 5 then render.overrideBlend(true, BLEND.DST_ALPHA, BLEND.ONE_MINUS_DST_ALPHA, BLENDFUNC.ADD); return true end
    if mode == 6 then render.overrideBlend(true, BLEND.DST_ALPHA, BLEND.ONE, BLENDFUNC.ADD); return true end
    render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)   -- 0: off
    return true
end
-- a poly's vertices for drawPoly, clockwise on the screen (surface.DrawPoly draws clockwise polygons only)
local function polyVerts(p, sx, sy, ox, oy, uvOf) for _ in next, NOJIT do end
    local out = {}
    for i, v in ipairs(p.verts) do for _ in next, NOJIT do end
        local u, w = uvOf(v)
        out[i] = { x = (v.x + ox) * sx, y = (v.y + oy) * sy, u = u, v = w }
    end
    local a = 0
    for i = 1, #out do for _ in next, NOJIT do end local q, r = out[i], out[i % #out + 1]; a = a + q.x * r.y - r.x * q.y end
    if a < 0 then local r = {}; for i = #out, 1, -1 do for _ in next, NOJIT do end r[#r + 1] = out[i] end; return r end
    return out
end
local function feUV(v) for _ in next, NOJIT do end return v.u, v.v end
local function maskUV(v) for _ in next, NOJIT do end return v.u2, v.v2 end

-- renderoffscreen: the masked polys composited (tex0 x colour, alpha x mask alpha), only when the list changed (the
-- render target keeps its picture) and again every RT_REFRESH seconds in case Source dropped it
local RT_REFRESH = 2
function H:offscreen() for _ in next, NOJIT do end
    local now = timer.realtime()
    if not self.rtDirty and now - (self.rtAt or 0) < RT_REFRESH then return end
    local any = false
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end if p.rt then any = true; break end end
    if not any then self.rtDirty = false; return end
    if not self.rt then
        self.rt = "nfsc_hud_" .. self.tag
        render.createRenderTarget(self.rt)
    end
    render.selectRenderTarget(self.rt)
    render.clearRGBA(0, 0, 0, 0)
    local all = true
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        local m0, m1 = p.rt and self.mats[key(p.tex)], p.rt and self.mats[key(p.mask)]
        if m0 and m1 then
            local o = p.rt
            if not o.v0 then o.v0 = polyVerts(p, 1, 1, o.dx, o.dy, feUV); o.v1 = polyVerts(p, 1, 1, o.dx, o.dy, maskUV) end
            render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
            render.setMaterial(m0.m)
            render.setRGBA(colour(p.verts[1].color))
            render.drawPoly(o.v0)
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ZERO, BLEND.SRC_ALPHA, BLENDFUNC.ADD)
            render.setMaterial(m1.m)
            render.setRGBA(255, 255, 255, 255)
            render.drawPoly(o.v1)
            if not p.composed then p.composed = true; self.batch = nil end
        elseif p.rt then all = false end
    end
    render.overrideBlend(false)
    render.selectRenderTarget()
    self.rtDirty = not all                                 -- textures still loading: composite again next frame
    self.rtAt = now
end

-- the draw list for a screen size: per poly its blend, texture (material or the render target), colour and screen
-- vertices, made once per laid-out list; the draw then sets only what changes from one poly to the next
function H:buildBatch(W, Hh) for _ in next, NOJIT do end
    local sx, sy = W / 640, Hh / 480
    local B = { W = W, H = Hh }
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        local m = not p._off and self.mats[key(p.tex)]
        if m then
            if p.mask then
                if p.rt and p.composed then
                    local dx, dy = p.rt.dx, p.rt.dy
                    if p.rt.W ~= W or p.rt.H ~= Hh then p.rt.dc = nil end
                    p.rt.W, p.rt.H = W, Hh
                    p.rt.dc = p.rt.dc or { blend = m.state.blend or 1, rt = true, r = 255, g = 255, b = 255, a = 255,
                        v = polyVerts(p, sx, sy, 0, 0, function(v) for _ in next, NOJIT do end return (v.x + dx) / RT_SIZE, (v.y + dy) / RT_SIZE end) }
                    B[#B + 1] = p.rt.dc
                end
            else
                local d = p.dc                                 -- kept on the poly (the engine keeps unchanged polys)
                if not d or d.W ~= W or d.H ~= Hh or d.mat ~= m.m then
                    local r, g, b, a = colour(p.verts[1].color)
                    d = { W = W, H = Hh, blend = m.state.blend or 1, mat = m.m, r = r, g = g, b = b, a = a, v = polyVerts(p, sx, sy, 0, 0, feUV) }
                    p.dc = d
                end
                B[#B + 1] = d
            end
        end
    end
    return B
end

-- drawhud: every poly in submission order
function H:draw() for _ in next, NOJIT do end
    local W, Hh = render.getResolution()
    local B = self.batch
    if not B or B.W ~= W or B.H ~= Hh then B = self:buildBatch(W, Hh); self.batch = B end
    local curBlend, curTex, cr, cg, cb, ca = nil, nil, -1, -1, -1, -1
    local rt = self.rt
    for i = 1, #B do for _ in next, NOJIT do end
        local d = B[i]
        if d.blend ~= curBlend then blend(d.blend); curBlend = d.blend end
        local tex = d.rt and rt or d.mat
        if tex ~= curTex then
            if d.rt then render.setRenderTargetTexture(rt) else render.setMaterial(d.mat) end
            curTex = tex
        end
        if d.r ~= cr or d.g ~= cg or d.b ~= cb or d.a ~= ca then
            render.setRGBA(d.r, d.g, d.b, d.a); cr, cg, cb, ca = d.r, d.g, d.b, d.a
        end
        render.drawPoly(d.v)
    end
    render.overrideBlend(false)
end

function H:destroy() for _ in next, NOJIT do end
    if self.rt then pcall(render.destroyRenderTarget, self.rt) end
    for _, e in pairs(self.mats or {}) do for _ in next, NOJIT do end if e and e.m then pcall(e.m.destroy, e.m) end end   -- (engine-side textures)
    self.mats, self.polys, self.lastPolys, self.batch = {}, {}, nil, nil
end

return H
