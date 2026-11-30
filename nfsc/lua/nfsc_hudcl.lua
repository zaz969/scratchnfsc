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
function H.new(dat, car, tag) for _ in next, NOJIT do end
    local self = setmetatable({}, H)
    local n = tonumber(string.sub(dat, 1, 8))
    self.head = json.decode(string.sub(dat, 9, 8 + n), true)
    self.dat, self.base, self.tag = dat, 8 + n, tag or "hud"
    local hd = self.head
    FE.init(hd.index, CAM)
    self.data = { index = hd.index, packages = hd.packages, fonts = hd.fonts, strings = hd.strings, tex = hd.tex,
        languageSlots = { "Global", "InGame" } }
    self.eng = FE.Engine.new(self.data)
    self.pkg = self.eng:openPackage("HUD_SingleRace.fng", 0)
    self.hud = HUD.Hud.new(self.pkg, self.data.strings, { car = car })
    self.car = car
    self.mats = {}                       -- texture key -> image material (nil while its file isn't written)
    self.polys = {}
    return self
end

local function key(h) for _ in next, NOJIT do end return string.format("%08x", U.u32(h)) end

-- the texture's image material, its temp file written here (think) when missing; nil until then
function H:material(h, allowWrite) for _ in next, NOJIT do end
    local k = key(h)
    local m = self.mats[k]
    if m then return m end
    if not allowWrite then return nil end
    local T = self.head.tex.textures
    local t = U.key(T, k) or U.key(T, self.head.tex.defaultalpha)
    if not t then return nil end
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
-- (nfsc_menucl.lua) shares this and the draw with its own poly list
function H:layout() for _ in next, NOJIT do end
    self.writes = 0
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        self:material(p.tex, true)
        if p.mask then self:material(p.mask, true) end
    end
    -- the masked polys' places in the render target (shelves by their 640 x 480 bounding boxes)
    local x, y, row = 0, 0, 0
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        p.rt = nil
        if p.mask then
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

-- renderoffscreen: the masked polys composited (tex0 x colour, alpha x mask alpha)
function H:offscreen() for _ in next, NOJIT do end
    local any = false
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end if p.rt then any = true; break end end
    if not any then return end
    if not self.rt then
        self.rt = "nfsc_hud_" .. self.tag
        render.createRenderTarget(self.rt)
    end
    render.selectRenderTarget(self.rt)
    render.clearRGBA(0, 0, 0, 0)
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        local m0, m1 = p.rt and self.mats[key(p.tex)], p.rt and self.mats[key(p.mask)]
        if m0 and m1 then
            render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
            render.setMaterial(m0.m)
            render.setRGBA(colour(p.verts[1].color))
            render.drawPoly(polyVerts(p, 1, 1, p.rt.dx, p.rt.dy, feUV))
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ZERO, BLEND.SRC_ALPHA, BLENDFUNC.ADD)
            render.setMaterial(m1.m)
            render.setRGBA(255, 255, 255, 255)
            render.drawPoly(polyVerts(p, 1, 1, p.rt.dx, p.rt.dy, maskUV))
            p.composed = true
        end
    end
    render.overrideBlend(false)
    render.selectRenderTarget()
end

-- drawhud: every poly in submission order
function H:draw() for _ in next, NOJIT do end
    local W, Hh = render.getResolution()
    local sx, sy = W / 640, Hh / 480
    for _, p in ipairs(self.polys) do for _ in next, NOJIT do end
        local m = self.mats[key(p.tex)]
        if m then
            if p.mask then
                if p.rt and p.composed then
                    blend(m.state.blend or 1)
                    render.setRenderTargetTexture(self.rt)
                    render.setRGBA(255, 255, 255, 255)
                    local dx, dy = p.rt.dx, p.rt.dy
                    render.drawPoly(polyVerts(p, sx, sy, 0, 0, function(v) for _ in next, NOJIT do end return (v.x + dx) / RT_SIZE, (v.y + dy) / RT_SIZE end))
                end
            else
                blend(m.state.blend or 1)
                render.setMaterial(m.m)
                render.setRGBA(colour(p.verts[1].color))
                render.drawPoly(polyVerts(p, sx, sy, 0, 0, feUV))
            end
        end
    end
    render.overrideBlend(false)
end

function H:destroy() for _ in next, NOJIT do end
    if self.rt then pcall(render.destroyRenderTarget, self.rt) end
    self.mats, self.polys = {}, {}
end

return H
