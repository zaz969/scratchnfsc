--@name NFSC body
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The car's body on the chip (playbook 5.2 meshes and holograms, 5.3 materials, 5.5 the atlas, 5.6 UVHack): what the
-- car draw (nfsc_draw.lua = 0x7DE460) lists, drawn with the car's own textures and light materials.
--
-- Data: <car>.dat (tools/export_chip.py): the body JSON with chip meshes, the textures' places in PNG sheets.
-- Per draw-list entry and model draw, as the web page binds them (index.html materialOf / tableTexture / texState):
--   texture = the part's texture table record for the draw's texture (0x729320), light records following the lights
--             (0x7ADC90); a hash the car doesn't hold binds the default texture (0x55CFD0 / 0x55DD60);
--   colour  = the draw's light material (solid list byte +0x1D, swapped through CRI +0x400.. by the entry's swaps,
--             SPEC 20.2), cvDiffuseMin + cvDiffuseRange at f = 1;
--   combine = the car pixel shaders' DIFFUSEMAP path (IDI_CAR_FX / IDI_CARNORMALMAP_FX technique 0): base =
--             lerp(k v1, r1 t.rgb, t.a), r1 = c10.x (v1 - W) + W, alpha = t.a v1.w; other effects tex x colour;
--   state   = the texture's render state word (0x73B9E0): alpha test (ref), blend (additive when dest = ONE).
-- DEVIATION (playbook Phase 9; post materials only, memory post-materials-only): Source lights the car
-- (VertexLitGeneric) in place of the game's light context; envmap + specular as a fixed Source cubemap (CONFIG.CUBEMAP)
-- + phong (finishOf); metallic flakes as a flake normal map under the phong (setBump); every material is two-sided (NOCULL, as the page draws).
-- Starfall limits (libs_cl/render.lua, libs_sh/mesh.lua, libs_cl/file.lua): render targets are 1024 x 1024 (the
-- atlas pages), 40 user materials, 200 holograms, 1000 meshes / 1M triangles, 256 temp files, all per owner.

local U = require("nfsc_util.lua")
local floor, min, max, sqrt, abs = math.floor, math.min, math.max, math.sqrt, math.abs
local byte, sub = string.byte, string.sub
local band, rshift = bit.band, bit.rshift

local PAGE = 1024                 -- a render target's size (Starfall: always 1024 x 1024)
local GUTTER = 4                  -- texels of each piece's edge drawn out round it (mips don't bleed)
local REPAINT_AFTER = 1             -- s: a sheet younger than this at a paint gets the pages painted again (offscreen)
local MAX_PAGES = 10               -- atlas pages = render targets (20 per owner); a repaint is done in one hook call, in place
local MAX_VERTS = 65535 - 65535 % 3
local HOLO_MODEL = "models/hunter/blocks/cube025x025x025.mdl"
local SLICE = 0.002               -- seconds of building a frame at most (playbook 5.2)
local POS_K = 1 / 4096            -- export_chip.py: int16 positions at 1/4096 m

-- Starfall's material flags (playbook 5.3)
local F_ADDITIVE, F_ALPHATEST, F_NOCULL, F_TRANSLUCENT = 128, 256, 8192, 2097152
local F_VERTEXCOLOR = 16          -- (the baked light: vertices without a colour are white)

local Body = {}
Body.__index = Body
local freeSet                                              -- (near the end: a set's meshes destroyed)


-- ------------------------------------------------------------------ the file
-- dat: the whole <car>.dat as a string. opts: {units = Source units per metre, name = a short tag for temp files}
function Body.new(dat, opts) for _ in next, NOJIT do end
    local self = setmetatable({}, Body)
    local head, base = U.head(dat)
    if not head then error("not a chip body file") end
    self.head = head
    self.dat = dat
    self.base = base                                      -- payload offset 0 = byte base + 1
    self.body = self.head.body
    self.units = opts.units
    self.look = { cube = opts.cubemap or "matsys_regressiontest/cubemap", fres = opts.fresnel or { 1, 1, 1 }, envFresnel = opts.envFresnel or 0,
        rim = opts.rim or 0, rimExp = opts.rimExp or 4, floor = opts.reflectFloor or 1 }
    -- (CONFIG.REFLECT / CONFIG.PAINT_REFLECT / CONFIG.GLOSS)
    self.finK = { env = opts.reflect or 1, envPaint = opts.paintReflect or opts.reflect or 1, spec = opts.gloss or 1,
        flake = opts.flake or 0 }
    -- metallic flakes (CONFIG.FLAKE_STYLE / FLAKE_MM / FLAKE_SPARK / FLAKE_SPARK_EXP; flakeTex(level) -> the style's
    -- flake normal map once it has arrived, else nil)
    self.look.flakeMM, self.look.flakeTex = opts.flakeMM or 1.6, opts.flakeTex
    self.look.flakeStyle, self.look.spark, self.look.sparkExp = opts.flakeStyle or "sparkle", opts.spark or 1, opts.sparkExp or 4
    self.sparks = {}                                       -- material key -> its sparkle-pass material (setSpark)
    self.matFin = {}                                       -- material -> the finish it shows (nil: plain)
    self.bumpScale = {}                                    -- material -> its flake map's $bumptransform scale
    self.tag = opts.name or self.head.car
    self.sheets = {}                                       -- sheet index (0-based) -> {path, image, copy material}
    self.pieces = {}                                       -- piece key -> {tex, col..., page, x, y, w, h, g}
    self.pageShelf = {}                                    -- page -> {x, y, row}
    self.pages = 0
    self.rt = { {} }                                       -- the page render targets
    self.rtLive = 1
    self.mats = {}                                         -- material key -> user material
    self.dynMats = {}                                      -- page material key with a G-menu paint finish -> its source
    self.matFlags = {}                                     -- material -> its $flags
    self.sets = {}                                         -- built mesh sets by signature
    self.holos = {}
    self.meshes = {}
    self.meshRef = {}                                      -- mesh -> sets using it (Autosculpt rebuilds share meshes)
    self.dirty = false                                     -- pieces placed since the last paint
    self.dead = false
    self.noShow = opts.noShow                              -- (Body:think: build only, the caller shows the sets)
    -- opts.plain (the police chip): as few materials and render targets as possible (40 / 20 per owner, shared with
    -- the car chip): no finishes (no envmap, phong, rim, flakes), every texture on the atlas at opts.texScale, one
    -- material per (kind, page), the copy material only while painting
    self.plain = opts.plain
    self.texScale = opts.plain and opts.texScale or 1
    return self
end

-- the payload's bytes [at, at + len) (0-based offsets as the exporter wrote them)
function Body:payload(at, len) for _ in next, NOJIT do end return sub(self.dat, self.base + at + 1, self.base + at + len) end

-- another chip file the body draws from (tools/export_chip_parts.py: a part's <part>.dat, the car's parts/<car>/car.dat):
-- {dat, base, head, tag}. Its models' draws carry it as d.src (addDraw reads their bytes there).
function Body.source(dat, tag) for _ in next, NOJIT do end
    local head, base = U.head(dat)
    if not head then error("not a chip data file") end
    return { dat = dat, base = base, head = head, tag = tag }
end
-- a source's textures (head.tex / head.sheets, as <car>.dat's) added to the body's: a hash the body has keeps its own.
-- A source's sheets are appended once (src.sheetOff).
local function sheetsOf(self, src) for _ in next, NOJIT do end
    if src.sheetOff then return src.sheetOff end
    local S = self.head.sheets
    local off = #S
    for i, info in ipairs(src.head.sheets or {}) do for _ in next, NOJIT do end
        S[off + i] = { at = info.at, size = info.size, w = info.w, h = info.h, src = src }
    end
    src.sheetOff = off
    return off
end
local function texCopy(t, off) for _ in next, NOJIT do end
    local c = {}
    for f, v in pairs(t) do for _ in next, NOJIT do end c[f] = v end
    c.sheet = t.sheet + off
    return c
end
function Body:addTextures(src) for _ in next, NOJIT do end
    local T = self.head.tex
    local off = sheetsOf(self, src)
    for k, t in pairs(src.head.tex or {}) do for _ in next, NOJIT do end
        if U.key(T, k) == nil then T[k] = texCopy(t, off) end
    end
end
-- the texture `hash` drawn from a PNG the chip made (the vinyl compositor's canvas, nfsc_png.lua): a sheet of its own,
-- written to a temp file of a new name (GMod keeps a material per path); png = nil puts the body's own texture back
function Body:imageTexture(hash, png, w, h) for _ in next, NOJIT do end
    local T = self.head.tex
    self.texOwn = self.texOwn or {}
    if self.texOwn[hash] == nil then self.texOwn[hash] = U.key(T, hash) or false end
    local own = self.texOwn[hash]
    local was = U.key(T, hash)
    if was and was.kid == "img" then                       -- the picture it replaces (and its patches): temp files freed later
        self.dropQ = self.dropQ or {}
        self.dropQ[#self.dropQ + 1] = was.sheet
        for _, pt in ipairs(was.patches or {}) do for _ in next, NOJIT do end self.dropQ[#self.dropQ + 1] = pt.sheet end
    end
    if not png then T[hash] = own or nil; return end
    local S = self.head.sheets
    self.images = (self.images or 0) + 1
    S[#S + 1] = { png = png, w = w, h = h, name = string.format("nfsc_%s_img%d_%d.png", self.tag, self.images, floor(timer.systime() * 1000) % 100000000) }
    T[hash] = { sheet = #S - 1, x = 0, y = 0, w = w, h = h, state = own and own.state or nil, direct = false, kid = "img" }
end
-- the pictures replaced (imageTexture) once nothing paints from them: their temp files deleted, never made again (the
-- engine keeps a material per path, but the 256 temp files per player would fill up while the vinyl editor runs)
function Body:dropPictures() for _ in next, NOJIT do end
    local used = {}
    for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end
        local t = sp.t
        if t then
            used[t.sheet] = true
            if t.patches then for _, pt in ipairs(t.patches) do for _ in next, NOJIT do end used[pt.sheet] = true end end
        end
    end
    local keep = {}
    for _, i in ipairs(self.dropQ) do for _ in next, NOJIT do end
        local info = self.head.sheets[i + 1]
        if used[i] then keep[#keep + 1] = i
        elseif info and not info.gone then
            info.gone, info.png = true, nil
            local S = self.sheets[i]
            self.sheets[i] = nil
            if S and info.name and file.deleteTemp then pcall(file.deleteTemp, info.name) end
        end
    end
    self.dropQ = #keep > 0 and keep or nil
end
-- a box of the picture `hash` (made by imageTexture) changed: png = its w x h texels at x, y, painted over the picture
-- where its pieces sit (only that rect of their page is painted again). false when a piece can't take it (a material
-- of its own, or the picture scaled on the page): then the caller makes a whole picture
function Body:imagePatch(hash, png, x, y, w, h) for _ in next, NOJIT do end
    local t = U.key(self.head.tex, hash)
    if not t or t.kid ~= "img" then return false end
    for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end
        if sp.t == t and (sp.direct or sp.w ~= t.w or sp.h ~= t.h) then return false end
    end
    local S = self.head.sheets
    self.images = (self.images or 0) + 1
    S[#S + 1] = { png = png, w = w, h = h, name = string.format("nfsc_%s_img%d_%d.png", self.tag, self.images, floor(timer.systime() * 1000) % 100000000) }
    local pt = { sheet = #S - 1, x = x, y = y, w = w, h = h }
    t.patches = t.patches or {}
    t.patches[#t.patches + 1] = pt
    for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end
        if sp.t == t and sp.page then
            self.patchQ = self.patchQ or {}
            self.patchQ[#self.patchQ + 1] = { sp = sp, pt = pt }
            self.dirty = true
        end
    end
    return true
end
-- the texture `hash` drawn from a source's texture `key` instead (the rim's DUMMY_WHEEL composite, 0x7C3E20 writing
-- level 0 of the dest): keeps the dest's own render state; src = nil puts the body's own texture back
function Body:replaceTexture(hash, src, key) for _ in next, NOJIT do end
    local T = self.head.tex
    self.texOwn = self.texOwn or {}
    if self.texOwn[hash] == nil then self.texOwn[hash] = U.key(T, hash) or false end
    local own = self.texOwn[hash]
    if not src then T[hash] = own or nil; return end
    local c = texCopy(U.key(src.head.tex, key), sheetsOf(self, src))
    if own then c.state = own.state end
    if c.lmask and band(c.state or 0, 8) ~= 0 then c.lmask = nil end   -- a blended dest: its alpha is coverage, not lightness
    T[hash] = c
end

local function texOf(self, h) for _ in next, NOJIT do end
    local t = U.key(self.head.tex, h)
    if t then return t, h end
    local d = self.body.default_texture                    -- 0x55CFD0: a hash that isn't loaded binds the default
    return U.key(self.head.tex, d), d
end

-- 0x729320 draw rule after the light update (index.html applyLights + tableTexture): per solid texture, the first
-- record of the part's table with from == hash and to != 0 swaps in `to`; a light record's `to` is its value for the
-- light state (0x7ADC90: headlights by bit 1 (the N switch), other lights by their bit of `bits`, nothing broken off-world).
local function tableTexture(self, tableKey, hash, bits) for _ in next, NOJIT do end
    local tb = tableKey and U.key(self.body.tables, tableKey)
    if not tb then return hash end
    for r, rec in ipairs(tb) do for _ in next, NOJIT do end
        local to = rec[2]
        for _, L in ipairs(self.body.lights) do for _ in next, NOJIT do end
            if L.table == tableKey and L.record + 1 == r then
                local on = band(bits, L.light == "head" and 1 or L.light) ~= 0
                to = L.values[on and 2 or 1]
                break
            end
        end
        if rec[1] == hash and to ~= "00000000" then return to end
    end
    return hash
end
-- the light bit a texture lookup depends on (nil: none); the lights of a table are tried one by one ('head' = bit 1)
local function lightBit(self, tableKey, hash) for _ in next, NOJIT do end
    if not tableKey then return nil end
    local off = tableTexture(self, tableKey, hash, 0)
    for _, L in ipairs(self.body.lights) do for _ in next, NOJIT do end
        local b = L.light == "head" and 1 or L.light
        if L.table == tableKey and tableTexture(self, tableKey, hash, b) ~= off then return b end
    end
    return nil
end

-- the light material constants of a model draw (index.html materialOf; SPEC 20.2)
local function constantsOf(self, md, d, swaps) for _ in next, NOJIT do end
    local B = self.body
    local name = d.shader ~= 0xff and md.material_names[d.shader + 1] or nil
    local sw = swaps and name and swaps[name]
    if sw then
        local k = string.lower(string.gsub(sw, "CRI%+0x", ""))
        local v = U.key(B.cri_materials, k)
        if v == "ride+0x280" then return B.ride_paint.constants, v
        elseif v == "ride+0x380" then return B.ride_paint1 and B.ride_paint1.constants, v
        elseif v then local m = U.key(B.materials, v); if m then return m.constants end end
        -- CRI field 0: the swap is skipped
    end
    local h = d.shader == 0xff and "2c420d64" or md.materials[d.shader + 1]
    local m = U.key(B.materials, h)
    return m and m.constants or nil
end

local function clamp01(x) for _ in next, NOJIT do end if x < 0 then return 0 elseif x > 1 then return 1 end return x end

-- the render state word (0x73B9E0): bit 2 alpha test (ALPHAREF bits 24..27 << 4), bit 3 blend (src bits 4..7, dest
-- bits 8..11, D3DBLEND: 2 = ONE). Kind: "add" | "blend" | "test" | "solid"; ref for "test"
local function kindOf(w) for _ in next, NOJIT do end
    if not w then return "solid", 0 end
    if band(w, 8) ~= 0 then
        if band(rshift(w, 8), 15) == 2 then return "add", 0 end
        return "blend", 0
    end
    if band(w, 4) ~= 0 then return "test", band(rshift(w, 24), 15) * 16 end
    return "solid", 0
end

-- ------------------------------------------------------------------ pieces (the atlas, playbook 5.5)
-- A piece = one texture painted with one colour rule. Placed once and kept in place, so a new piece repaints little
-- and the meshes made before keep their uvs.
-- the colour fields of a piece from its material constants (c = nil: white)
local function colourFields(c, effect) for _ in next, NOJIT do end
    local col, op = { 1, 1, 1 }, 1
    local r1 = { 1, 1, 1 }
    if c then
        for i = 1, 3 do for _ in next, NOJIT do end col[i] = clamp01(c.cvDiffuseMin[i] + c.cvDiffuseRange[i]) end
        op = clamp01(c.cvDiffuseMin[4] + c.cvDiffuseRange[4])
        local W, s = c.cvFlakes[3] + c.cvFlakes[4], c.cvVinylScales[1]
        for i = 1, 3 do for _ in next, NOJIT do end r1[i] = s * (col[i] - W) + W end
    end
    local k = effect == "CARNORMALMAP" and 0.5 or 1
    local function q(x) for _ in next, NOJIT do end return floor(clamp01(x) * 255 + 0.5) end
    return { q(k * col[1]), q(k * col[2]), q(k * col[3]) }, { q(r1[1]), q(r1[2]), q(r1[3]) },
        { q(col[1]), q(col[2]), q(col[3]) }, q(op)
end
-- The finish of a car-shader draw (reflection + gloss) as Source VertexLitGeneric parameters. CHIP DEVIATION (post
-- materials only): the car shaders' terms (IDI_CAR_FX / IDI_CARNORMALMAP_FX technique 0, tools/d3dsm.py) mapped onto
-- Source's, with a fixed cubemap (CONFIG.CUBEMAP) in place of the game's ENVIROMAP and Source's lights in place of the light context:
--   envmap   ps: + 2 env(R) v2.rgb (1 - min(t.a, cvVinylScales.z)) [back faces x 0.25]; vs: v2.rgb = cvEnvmapMin +
--            cvEnvmapRange fe, fe = min((N.V)^cvPowers.z, cvClampAndScales.y) cvClampAndScales.w. Source has one tint per
--            material: fe averaged over N.V in [0, 1] (paints: range < 0, so the game's reflection is stronger at grazing
--            angles; the average keeps its overall strength). The texture-alpha mask is left out (one tint per page).
--   specular ps: per light pow(sat(L.R), cvPowers.y) (cvSpecularMin + cvSpecularRange pow) colour (1 - min(t.a,
--            cvVinylScales.y)) -> Source phong: exponent cvPowers.y, tint cvSpecularMin + cvSpecularRange / 2, no
--            fresnel; Source's lights are far brighter than the game's garage lights (0x746A00), hence SPEC_SCALE.
-- Phong in VertexLitGeneric needs a $bumpmap: null-bumpmap (garrysmod_dir.vpk, 16 x 16 of (128, 128, 255)) is flat, so
-- the lit normal stays the mesh normal (no tangents needed).
local ENV_SCALE = 1               -- the game's 2x env term, as is, times CONFIG.REFLECT
local SPEC_SCALE = 0.125          -- Source phong boost per unit of the game's specular colour, times CONFIG.GLOSS
local FIN_Q = 8                   -- finish values rounded to 1/8, exponents to powers of 2 (similar finishes share one
                                  -- Source material: each finish is another material and hologram per page)
local FIN_MAT_CAP = 28            -- body materials at most before fixed finishes stop splitting materials (40 per
                                  -- owner; the paint's finishes always split)
local FLAKE_GAME = 0.08           -- the game's tilt per unit of cvFlakes.y (2 x 0.04, IDI_CAR_FX vs c28.z)
local FLAKE_S0, FLAKE_LEVELS = 0.02, 7   -- tools/export_chip_flakes.py S0 / LEVELS
local function finishOf(c, effect, K) for _ in next, NOJIT do end
    if not c or not (effect == "CarShader" or effect == "CARNORMALMAP") then return nil end
    local pz, cy, sw = c.cvPowers[3], c.cvClampAndScales[2], c.cvClampAndScales[4]
    local fe, N = 0, 16
    for i = 0, N - 1 do for _ in next, NOJIT do end fe = fe + min(((i + 0.5) / N) ^ pz, cy) * sw end
    fe = fe / N
    local function q(x) for _ in next, NOJIT do end return floor(max(x, 0) * FIN_Q + 0.5) / FIN_Q end
    local env, spec, any = {}, {}, false
    for i = 1, 3 do for _ in next, NOJIT do end
        -- (rounded before CONFIG's scales: the scales don't change how many finishes there are)
        env[i] = q(ENV_SCALE * 2 * (c.cvEnvmapMin[i] + c.cvEnvmapRange[i] * fe))
        spec[i] = q(SPEC_SCALE * (c.cvSpecularMin[i] + c.cvSpecularRange[i] * 0.5)) * K.spec
    end
    -- a glossy finish (paint) reflects by CONFIG.PAINT_REFLECT, one without gloss (chrome, glass) by CONFIG.REFLECT
    local ke = (spec[1] + spec[2] + spec[3] > 0) and K.envPaint or K.env
    for i = 1, 3 do for _ in next, NOJIT do end
        env[i] = env[i] * ke
        any = any or env[i] > 0 or spec[i] > 0
    end
    if not any then return nil end
    local e, fl = 0, nil
    if spec[1] + spec[2] + spec[3] > 0 then
        e = 2 ^ floor(math.log(max(c.cvPowers[2], 1)) / math.log(2) + 0.5)
        -- metallic flakes: the game tilts the specular normal by 2 x 0.04 cvFlakes.y (rgb - 0.5) of its flake volume;
        -- tools/export_chip_flakes.py bakes tilt FLAKE_S0 2^k into flake<k>.png: the nearest level, x CONFIG.FLAKE
        local ft = FLAKE_GAME * c.cvFlakes[2] * K.flake
        if ft >= FLAKE_S0 * 0.7 then fl = min(FLAKE_LEVELS - 1, floor(math.log(ft / FLAKE_S0) / math.log(2) + 0.5)) end
    end
    return { env = env, spec = spec, exp = e, flake = fl, fy = c.cvFlakes[2],
        key = table.concat({ env[1], env[2], env[3], spec[1], spec[2], spec[3], e, fl or "-" }, "/") }
end
-- a material takes a finish (nil: plain). cube: a cubemap texture path. Not "env_cubemap": Source resolves that name
-- only while a material loads (BaseShader LoadCubeMap, which also sets MATERIAL_VAR2_USES_ENV_CUBEMAP), and Starfall's
-- materials are made empty and reused, with $flags2 blocked: set later, it binds nothing (seen in GMod 2026-12-07)
-- look: {cube = the cubemap texture, fres = $phongfresnelranges {x, y, z}, envFresnel = $envmapfresnel} (CONFIG)
local DEFAULT_CUBE = "matsys_regressiontest/cubemap"
-- FLAKE_STYLE "game": the phong normal map is the flake map of the finish's level (once it has arrived) on the page's flake scale, else
-- null-bumpmap (flat). Source's phong uses the bumped normal (SDK 2013 skin_ps20b), as the game's specular uses N'.
-- (CAVEAT: Source's phong path takes the normal map's uv from $basetexturetransform, which here must stay the page's,
-- so this style's flakes are as big as the page's texels; seen 2026-12-09. "sparkle" scales its own material.)
local function setBump(m, f, look, scale) for _ in next, NOJIT do end
    local tex = look.flakeStyle == "game" and f.flake and look.flakeTex and look.flakeTex(f.flake)
    if tex then
        m:setTexture("$bumpmap", tex)
        local M = Matrix()
        M:setScale(Vector(scale or 8, scale or 8, 1))
        m:setMatrix("$bumptransform", M)
    else
        m:setTexture("$bumpmap", "null-bumpmap")
        m:setMatrix("$bumptransform", Matrix())
    end
end
-- FLAKE_STYLE "sparkle" (CHIP DEVIATION, look, 2026-12-08): the paint's own phong stays smooth (the clear coat) and a
-- second, additive material on the same meshes adds only the flakes' glints: tools/export_chip_flakes.py's sparse maps
-- (8% of the game's flakes tilted, the rest flat and masked out by the alpha, Source's phong mask), black base, phong
-- only. Tilt: the finish's level, at most SPARK_LEVEL (18 deg: steeper flakes never catch the light); strength x
-- (cvFlakes.y - SPARK_MIN) / (SPARK_FULL - SPARK_MIN), at most SPARK_MAX: METPAINT 1, MATTE 0.75, candy / rims 1.5;
-- the gloss, chrome and iridescent paints (0.1) and pearl (0) none (a solid paint has no flakes to glint).
local SPARK_MIN, SPARK_FULL, SPARK_MAX, SPARK_LEVEL = 0.1, 0.5, 1.5, 3
local function setSpark(self, key) for _ in next, NOJIT do end
    local sm, m = self.sparks[key], self.mats[key]
    if not sm or not m then return end
    local f, look = self.matFin[m], self.look
    local tex = f and f.flake and look.flakeTex and look.flakeTex(min(f.flake, SPARK_LEVEL))
    local amt = tex and min(SPARK_MAX, max(0, ((f.fy or 0) - SPARK_MIN) / (SPARK_FULL - SPARK_MIN))) * look.spark or 0
    if amt > 0.01 then
        sm:setTexture("$bumpmap", tex)
        local M, sc = Matrix(), self.bumpScale[m] or 8
        M:setScale(Vector(sc, sc, 1))
        -- Source's phong path (SDK 2013 skin_vs20 / skin_ps20b) samples the normal map with the BASE texture's uv and
        -- transform, $bumptransform is for the non-phong path only (seen in GMod 2026-12-09: 4 cm flakes = scale 1);
        -- this material's base is black, so its base transform is free to scale
        sm:setMatrix("$basetexturetransform", M)
        sm:setMatrix("$bumptransform", M)
        sm:setInt("$phong", 1)
        sm:setFloat("$phongexponent", max(1, f.exp * look.sparkExp))
        sm:setFloat("$phongboost", 1)
        sm:setVector("$phongtint", Vector(f.spec[1] * amt, f.spec[2] * amt, f.spec[3] * amt))
        sm:setVector("$phongfresnelranges", Vector(look.fres[1], look.fres[2], look.fres[3]))
    else
        sm:setTexture("$bumpmap", "null-bumpmap")
        sm:setInt("$phong", 0)                             -- (black, added: nothing)
    end
    sm:recompute()
end
local function applyFinish(m, f, look, scale) for _ in next, NOJIT do end
    if f then
        m:setTexture("$envmap", look.cube)
        -- GMod's SetTexture leaves $envmap unset for a texture it can't find (e.g. another map's "maps/<map>/c..."
        -- cube, seen 2026-12-07): fall back to the default cube, said once
        if look.cube ~= DEFAULT_CUBE and not m:getTexture("$envmap") then
            print("[nfsc] CUBEMAP \"" .. look.cube .. "\" not found on this map: using \"" .. DEFAULT_CUBE .. "\"")
            look.cube = DEFAULT_CUBE
            m:setTexture("$envmap", look.cube)
        end
        m:setVector("$envmaptint", Vector(f.env[1], f.env[2], f.env[3]))
        -- ($basealphaenvmapmask / $normalmapalphaenvmapmask are $flags bits in Source, not parameters: GMod's
        -- getKeyValues showed them nil, 2026-12-07; $flags carries neither, so the envmap isn't masked)
        local s = f.spec[1] + f.spec[2] + f.spec[3]
        if s > 0 then
            setBump(m, f, look, scale)
            m:setInt("$phong", 1)
            m:setFloat("$phongexponent", f.exp)
            m:setFloat("$phongboost", 1)
            m:setVector("$phongtint", Vector(f.spec[1], f.spec[2], f.spec[3]))
            -- Source's Fresnel (SDK 2013 common_ps_fxc.h): f = (1 - N.V)^2, lerp(x, y, 2f) below 0.5, else lerp(y, z,
            -- 2f - 1): x facing, z grazing (1 1 1: none); it
            -- scales the phong, and the envmap by $envmapfresnel (the phong path only; web/gmodsim models both)
            m:setVector("$phongfresnelranges", Vector(look.fres[1], look.fres[2], look.fres[3]))
            m:setFloat("$envmapfresnel", look.envFresnel)
            -- GMod ignores $envmapfresnel: the rim light (Fresnel ^ 4 x the ambient cube, + the lights by
            -- $rimlightexponent; the phong path only) gives the paint its brighter edges instead
            m:setInt("$rimlight", look.rim > 0 and 1 or 0)
            m:setFloat("$rimlightboost", look.rim)
            m:setFloat("$rimlightexponent", look.rimExp)
        else
            m:setInt("$phong", 0)
            m:setInt("$rimlight", 0)
        end
    else
        m:setUndefined("$envmap")
        m:setInt("$phong", 0)
        m:setInt("$rimlight", 0)
    end
end
Body.finishOf = finishOf

-- dyn: the paint source ("ride+0x280" / "ride+0x380") whose colours the G menu changes: its pieces are identified without
-- the colour values and repainted in place (Body:recolour), so a paint change does not rebuild any geometry
local function pieceSpec(self, texHash, c, effect, dyn) for _ in next, NOJIT do end
    local t, h = texOf(self, texHash)
    local car = effect == "CarShader" or effect == "CARNORMALMAP"
    local kind, ref = kindOf(t and t.state)
    -- (a texture opaque in the game whose sheet alpha holds its lightness, export_chip.py lmask: drawn solid; an alpha
    -- test of it cut nothing, at most a stray texel)
    if t and t.lmask then kind, ref = "solid", 0 end
    -- a texture larger than a page draws through its own material (the car shaders' lerp with t.a = 1 is r1 t.rgb: the
    -- material's colour), unless it has alpha for the lerp to show the paint through (a generic vinyl skin): then it goes
    -- on a page of its own, scaled to the page (CHIP DEVIATION: Starfall's render targets are 1024 x 1024)
    local direct = t and t.direct and not (car and t.format ~= "DXT1")
    local fill, mul, colq, a = colourFields(c, effect)
    local spec = { tex = h, want = texHash, t = t, car = car, kind = kind, ref = ref, direct = direct, dyn = dyn, effect = effect,
        fill = fill, mul = mul, col = colq, a = a, fin = dyn and finishOf(c, effect, self.finK) or nil }
    if self.plain then
        spec.direct, spec.fin = false, nil
        spec.ref = spec.kind == "test" and 128 or 0
    end
    -- (a picture the chip makes, kid "img": one identity for every new picture, so a new one repaints the piece in place)
    local tk = t and (((dyn or t.kid == "img") and t.kid) or (t.sheet .. "/" .. t.x .. "/" .. t.y)) or "-"
    if dyn then
        spec.key = table.concat({ h, tk, car and "c" or "m", kind, dyn }, ",")
    else
        spec.key = table.concat({ h, tk, car and "c" or "m", kind, fill[1], fill[2], fill[3], mul[1], mul[2],
            mul[3], colq[1], colq[2], colq[3], a }, ",")
    end
    return spec
end

-- place a piece on the pages: skyline bottom-left packing (pieces arrive one by one and keep their places; never
-- halved: a texture bigger than a page is drawn through its own material)
local function skylineFit(sky, W, H) for _ in next, NOJIT do end
    local bestY, bestX, bestI = nil, nil, nil
    for i = 1, #sky do for _ in next, NOJIT do end
        local x = sky[i].x
        if x + W <= PAGE then
            local y, j, reach = 0, i, x + W
            while j <= #sky and sky[j].x < reach do for _ in next, NOJIT do end
                if sky[j].y > y then y = sky[j].y end
                j = j + 1
            end
            if y + H <= PAGE and (bestY == nil or y < bestY or (y == bestY and x < bestX)) then bestY, bestX, bestI = y, x, i end
        end
    end
    return bestX, bestY, bestI
end
local function skylineAdd(sky, x, y, W, H) for _ in next, NOJIT do end
    local out, reach = {}, x + W
    for _, s in ipairs(sky) do for _ in next, NOJIT do end
        local e = s.x + s.w
        if e <= x or s.x >= reach then out[#out + 1] = s
        else
            if s.x < x then out[#out + 1] = { x = s.x, y = s.y, w = x - s.x } end
            if e > reach then out[#out + 1] = { x = reach, y = s.y, w = e - reach } end
        end
    end
    out[#out + 1] = { x = x, y = y + H, w = W }
    table.sort(out, function(a, b) for _ in next, NOJIT do end return a.x < b.x end)
    -- neighbours at the same height merged
    local m = {}
    for _, s in ipairs(out) do for _ in next, NOJIT do end
        local l = m[#m]
        if l and l.y == s.y and l.x + l.w == s.x then l.w = l.w + s.w else m[#m + 1] = { x = s.x, y = s.y, w = s.w } end
    end
    return m
end
local function place(self, sp) for _ in next, NOJIT do end
    local t, k = sp.t, self.texScale
    local w, h = min(max(1, floor(t.w * k + 0.5)), PAGE), min(max(1, floor(t.h * k + 0.5)), PAGE)  -- (past a page: scaled to it)
    local gx = w + 2 * GUTTER <= PAGE and GUTTER or floor((PAGE - w) / 2)
    local gy = h + 2 * GUTTER <= PAGE and GUTTER or floor((PAGE - h) / 2)
    local W, H = w + 2 * gx, h + 2 * gy
    for p = 1, MAX_PAGES do for _ in next, NOJIT do end
        local sky = self.pageShelf[p]
        if not sky then sky = { { x = 0, y = 0, w = PAGE } }; self.pageShelf[p] = sky end
        local x, y = skylineFit(sky, W, H)
        if x then
            self.pageShelf[p] = skylineAdd(sky, x, y, W, H)
            if p > self.pages then self.pages = p end
            sp.page, sp.x, sp.y, sp.w, sp.h, sp.gx, sp.gy = p, x + gx, y + gy, w, h, gx, gy
            return
        end
    end
    error("the car's pieces need more than " .. MAX_PAGES .. " atlas pages")
end

function Body:piece(texHash, c, effect, dyn) for _ in next, NOJIT do end
    local sp = pieceSpec(self, texHash, c, effect, dyn)
    local had = self.pieces[sp.key]
    if had then
        if dyn then self:setPieceColours(had, sp) end
        return had
    end
    if not sp.t then return nil end                        -- no texture at all (no default either): not drawn
    if not sp.direct then place(self, sp); self.dirty = true; self.allDirty = true end
    self.pieces[sp.key] = sp
    return sp
end

-- a dynamic piece takes new colours (and texture) in place: its page is repainted, its place and uvs stay
local function setDirtyPage(self, sp) for _ in next, NOJIT do end
    if not self.allDirty and sp.page then self.dirtyPages = self.dirtyPages or {}; self.dirtyPages[sp.page] = true end
    self.dirty = true
end
function Body:setPieceColours(sp, new) for _ in next, NOJIT do end
    local same = sp.a == new.a and sp.t == new.t
    for i = 1, 3 do for _ in next, NOJIT do end same = same and sp.fill[i] == new.fill[i] and sp.mul[i] == new.mul[i] and sp.col[i] == new.col[i] end
    local finSame = (sp.fin and sp.fin.key) == (new.fin and new.fin.key)
    if same and finSame then return true end
    if sp.direct ~= new.direct or (sp.direct and sp.t ~= new.t) then return false end    -- a material of its own holds the texture
    sp.fill, sp.mul, sp.col, sp.a, sp.t, sp.fin = new.fill, new.mul, new.col, new.a, new.t, new.fin
    if sp.direct then
        local m = self.mats["direct:" .. sp.key]
        if m then
            self.matFin[m] = sp.fin
            applyFinish(m, sp.fin, self.look, self.bumpScale[m])
            setSpark(self, "direct:" .. sp.key)
            local c = sp.car and sp.mul or sp.col
            m:setVector("$color2", Vector(c[1] / 255, c[2] / 255, c[3] / 255))
            if sp.kind ~= "solid" then m:setFloat("$alpha", sp.a / 255) end
            m:recompute()
        end
    elseif not same then
        setDirtyPage(self, sp)                             -- (a page material's finish: Body:recolour sets it)
    end
    return true
end
-- the paint (or a texture of a dynamic piece) changed: every dynamic piece takes its source's colours as they are now.
-- false when something needs a rebuild instead (the caller then invalidates)
function Body:recolour() for _ in next, NOJIT do end
    local B = self.body
    local ok, stale = true, {}
    for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end
        if sp.dyn then
            local c = sp.dyn == "ride+0x280" and B.ride_paint and B.ride_paint.constants
                or sp.dyn == "ride+0x380" and B.ride_paint1 and B.ride_paint1.constants or nil
            -- (the hash the draw asked for: one missing at build time was drawn with the default texture)
            local new = pieceSpec(self, sp.want or sp.tex, c, sp.effect, sp.dyn)
            if new.key ~= sp.key then
                -- a later build already made the piece it now resolves to: this one is left over (a set built before the
                -- texture existed), so it goes instead of forcing another rebuild
                if self.pieces[new.key] then stale[#stale + 1] = sp.key else ok = false end
            elseif not sp.direct and (sp.fin == nil) ~= (new.fin == nil) then ok = false   -- (plain <-> finish material)
            elseif not self:setPieceColours(sp, new) then ok = false end
        else
            local t = texOf(self, sp.want or sp.tex)
            if t ~= sp.t then
                if t and sp.t and t.kid == "img" and sp.t.kid == "img" and not sp.direct and t.w == sp.t.w and t.h == sp.t.h
                    and kindOf(t.state) == sp.kind then
                    sp.t = t; setDirtyPage(self, sp)               -- a new picture of the same size: repainted in place
                else ok = false end
            end
        end
    end
    if #stale > 0 then
        for _, k in ipairs(stale) do for _ in next, NOJIT do end self.pieces[k] = nil end
        -- (cached sets may still use them: only the shown one is kept)
        for sig, set in pairs(self.sets) do for _ in next, NOJIT do end if set ~= self.current then freeSet(self, set); self.sets[sig] = nil end end
    end
    -- the page materials that follow a paint source take its finish as it is now
    for key, dyn in pairs(self.dynMats) do for _ in next, NOJIT do end
        local m = self.mats[key]
        local c = dyn == "ride+0x280" and B.ride_paint and B.ride_paint.constants
            or dyn == "ride+0x380" and B.ride_paint1 and B.ride_paint1.constants or nil
        local f = finishOf(c, "CarShader", self.finK)
        if m and f then self.matFin[m] = f; applyFinish(m, f, self.look, self.bumpScale[m]); m:recompute(); setSpark(self, key) end
    end
    return ok
end

-- ------------------------------------------------------------------ sheets: the PNGs as image materials
function Body:sheet(i) for _ in next, NOJIT do end
    local S = self.sheets[i]
    if S then return S end
    local info = self.head.sheets[i + 1]
    if info.gone then return nil end                       -- (a freed picture: never made again)
    local src = info.src
    local name, png
    if info.png then
        name = info.name
        local data = info.png
        png = function() for _ in next, NOJIT do end info.png = nil; return data end
    elseif src then
        name = "nfsc_" .. src.tag .. "_" .. src.head.stamp .. "_" .. info.at .. ".png"
        png = function() for _ in next, NOJIT do end return sub(src.dat, src.base + info.at + 1, src.base + info.at + info.size) end
    else
        name = "nfsc_" .. self.tag .. "_" .. self.head.stamp .. "_" .. i .. ".png"
        png = function() for _ in next, NOJIT do end return self:payload(info.at, info.size) end
    end
    local path = (not info.name and file.existsTemp(name)) or file.writeTemp(name, png())
    local image = material.createFromImage(path, "smooth")
    S = { path = path, image = image, w = info.w, h = info.h, warm = false, fresh = timer.realtime() + REPAINT_AFTER }
    -- (offscreen: the pages painted from it before `fresh` are painted again after it)
    self.sheets[i] = S
    return S
end

-- the copy material: an image's own can't be changed, so a user material takes each sheet's texture in turn and reads
-- and writes in gamma space (playbook 5.5)
function Body:copyMaterial() for _ in next, NOJIT do end
    if self.copy then return self.copy end
    local m = material.create("UnlitGeneric")
    m:setInt("$flags", 16 + 32 + 32768)                     -- VERTEXCOLOR + VERTEXALPHA + IGNOREZ
    m:setInt("$gammacolorread", 1)
    m:setInt("$linearwrite", 1)
    m:recompute()
    self.copy = m
    return m
end

local function bind(self, S) for _ in next, NOJIT do end
    local m = self.copy
    m:setTexture("$basetexture", S.image:getTexture("$basetexture"))
    m:recompute()
    render.setMaterial(m)
end

-- the piece's texture (its sheet sub-rect) over x, y, w, h and its edges out into the gutter (UVHack, 5.6)
-- (a patch: its rect at x, y with the gutter only on the sides it shares with the piece: gl, gr, gt, gb)
local function coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1) for _ in next, NOJIT do end
    render.drawTexturedRectUVFast(x, y, w, h, u0, v0, u1, v1, true)
    if gl > 0 then render.drawTexturedRectUVFast(x - gl, y, gl, h, u0, v0, u0, v1, true) end
    if gr > 0 then render.drawTexturedRectUVFast(x + w, y, gr, h, u1, v0, u1, v1, true) end
    if gt > 0 then render.drawTexturedRectUVFast(x - gl, y - gt, w + gl + gr, gt, u0, v0, u1, v0, true) end
    if gb > 0 then render.drawTexturedRectUVFast(x - gl, y + h, w + gl + gr, gb, u0, v1, u1, v1, true) end
end
-- ------------------------------------------------------------------ painting (renderoffscreen hook)
-- Warm one frame (the first draw of a new image comes out empty while Source uploads it), paint the next (5.5).
-- A sheet made less than REPAINT_AFTER s before a paint may still not be uploaded (a part's sheets, made by the rebuild
-- of a G-menu preview under load): its pieces could come out empty, so the pages are painted again once that time is up.
function Body:offscreen() for _ in next, NOJIT do end
    if self.dead then return end
    if not self.dirty then
        if not self.repaintAt or timer.realtime() < self.repaintAt then return end
        -- the pages painted from a sheet that was still fresh: painted again (only those)
        local rp = self.repaintPages
        self.repaintAt, self.repaintPages = nil, nil
        self.dirty = true
        if not self.allDirty then
            self.dirtyPages = self.dirtyPages or {}
            for p in pairs(rp or {}) do for _ in next, NOJIT do end self.dirtyPages[p] = true end
        end
    end
    self:copyMaterial()
    local buf = 1
    if not self.warmed then
        local sheets, warmed = self.head.sheets, false
        for i = 0, #sheets - 1 do for _ in next, NOJIT do end
            if not sheets[i + 1].gone then
                local S = self.sheets[i]
                if not S then return end                   -- the build makes them (think)
                if not S.warm then
                    local rt = self:target(buf, 1)
                    render.selectRenderTarget(rt)
                    bind(self, S)
                    render.setRGBA(255, 255, 255, 255)
                    render.drawTexturedRectFast(0, 0, 1, 1)
                    render.selectRenderTarget()
                    S.warm, warmed = true, true
                end
            end
        end
        self.warmed = true
        if warmed then return end                          -- (painted next frame, once uploaded; else painted now)
    end
    local only = not self.allDirty and (self.dirtyPages or {}) or nil
    local done, n = {}, 0
    for p = 1, self.pages do for _ in next, NOJIT do end
        if not only or only[p] or not self.rt[buf][p] then done[p] = {}; n = n + 1 end
    end
    if n > 0 then
        for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end                 -- (the pieces of the pages painted, in one pass)
            local L = sp.page and done[sp.page]
            if L then L[#L + 1] = sp end
        end
        for p = 1, self.pages do for _ in next, NOJIT do end
            local L = done[p]
            if L then
                render.selectRenderTarget(self:target(buf, p))
                render.clearRGBA(0, 0, 0, 0, true)
                for i = 1, #L do for _ in next, NOJIT do end self:paintPiece(L[i]) end
                render.overrideBlend(false)
            end
        end
    end
    -- patches (Body:imagePatch) on the pages not painted whole: only their rects
    local Q = self.patchQ
    if Q then
        local cur
        for _, q in ipairs(Q) do for _ in next, NOJIT do end
            local p = q.sp.page
            if p and not done[p] and self.pieces[q.sp.key] == q.sp and self.rt[buf][p] then
                if cur ~= p then render.selectRenderTarget(self.rt[buf][p]); cur = p end
                self:paintPatch(q.sp, q.pt)
            end
        end
        render.overrideBlend(false)
        self.patchQ = nil
    end
    self.dirtyPages, self.allDirty = nil, false
    render.selectRenderTarget()
    self.rtLive = buf
    -- the page materials take their render target (once: the targets keep their names)
    local bound = self.matBound or {}
    self.matBound = bound
    for key, m in pairs(self.mats) do for _ in next, NOJIT do end
        local page = bound[key]
        if page == nil then page = tonumber(string.match(key, "#(%d+)$")) or false; bound[key] = page end
        if page and self.rt[buf][page] and bound[m] ~= self.rt[buf][page] then
            m:setTextureRenderTarget("$basetexture", self.rt[buf][page]); m:recompute()
            bound[m] = self.rt[buf][page]
        end
    end
    self.dirty, self.warmed = false, false
    self.painted = true
    -- pages painted from a sheet made less than REPAINT_AFTER ago (maybe not uploaded yet): painted again after it
    local now, at, rp = timer.realtime(), self.repaintAt or 0, self.repaintPages
    for _, sp in pairs(self.pieces) do for _ in next, NOJIT do end
        local p = sp.page
        if p and (done[p] or (Q and not (rp and rp[p]))) then
            local t = sp.t
            local S = self.sheets[t.sheet]
            local f = S and S.fresh or 0
            if t.patches then
                for _, pt in ipairs(t.patches) do for _ in next, NOJIT do end local P = self.sheets[pt.sheet]; if P and P.fresh > f then f = P.fresh end end
            end
            if f > now then
                rp = rp or {}; rp[p] = true
                if f > at then at = f end
            end
        end
    end
    self.repaintPages, self.repaintAt = rp, rp and at or nil
    if self.plain and not self.repaintAt and self.copy then self.copy:destroy(); self.copy = nil end
end

-- the user materials and render targets this body holds now
function Body:resources() for _ in next, NOJIT do end
    local m, r = self.copy and 1 or 0, 0
    for _ in pairs(self.mats) do for _ in next, NOJIT do end m = m + 1 end
    for _ in pairs(self.sparks) do for _ in next, NOJIT do end m = m + 1 end
    for _ in pairs(self.rt[1]) do for _ in next, NOJIT do end r = r + 1 end
    return m, r
end

function Body:target(buf, page) for _ in next, NOJIT do end
    local B = self.rt[buf]
    if not B[page] then
        local name = "nfsc_" .. self.tag .. "_" .. page
        render.createRenderTarget(name)                    -- named only once made (a failed create keeps no name)
        B[page] = name
    end
    return B[page]
end

-- CHIP DEVIATION (look, user 2026-12-08): the reflection mask. Source's phong path multiplies the envmap by the base
-- texture's alpha (SDK 2013 skin_ps20b.fxc: fEnvMapMask = baseColor.a without $normalmapalphaenvmapmask), and an opaque
-- material uses that alpha for nothing else, so a solid car piece's page alpha is its per-pixel reflection:
-- mask = floor + (1 - floor) l(colour), l = (linear Rec.709 luminance)^(1/2.2) (multiplicative: l(a b) = l(a) l(b)).
-- The envmap is added, so a flat amount reads as chrome on black and vanishes on white; by lightness it shows evenly.
-- (The game masks it by 1 - min(t.a, cvVinylScales.z) instead.) Lightness of a texture comes from its sheet alpha
-- (export_chip.py lmask); of another texture's covered part, l(colour) x LMASK_GUESS.
local LIN = {}
for i = 0, 255 do for _ in next, NOJIT do end local v = i / 255; LIN[i] = v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
local function ell(c) for _ in next, NOJIT do end
    local y = 0.2126 * LIN[c[1]] + 0.7152 * LIN[c[2]] + 0.0722 * LIN[c[3]]
    return y > 0 and y ^ (1 / 2.2) or 0
end
local LMASK_GUESS = 0.6
local function q255(x) for _ in next, NOJIT do end return floor(clamp01(x) * 255 + 0.5) end

-- the piece's colour rule over one rect of its texture: the sheet S's u0..u1, v0..v1 drawn at x, y, w, h (gutters gl gr gt gb)
local function paintRect(self, sp, S, x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1) for _ in next, NOJIT do end
    local opaque = sp.kind == "solid"
    if sp.car and opaque then
        -- base = lerp(k v1, r1 t.rgb, t.a) as below; alpha = the reflection mask (above)
        local F = self.look.floor
        local lm = sp.t and sp.t.lmask
        render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
        render.setRGBA(sp.fill[1], sp.fill[2], sp.fill[3], q255(lm and F or F + (1 - F) * ell(sp.fill)))
        render.drawRectFast(x - gl, y - gt, w + gl + gr, h + gt + gb)
        bind(self, S)
        if lm then
            -- (t.a was 1 in the game: r1 t.rgb over all; then alpha += (1 - floor) l(t) l(r1))
            render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD)
            render.setRGBA(sp.mul[1], sp.mul[2], sp.mul[3], 255)
            coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ONE, BLEND.ONE, BLENDFUNC.ADD)
            render.setRGBA(255, 255, 255, q255((1 - F) * ell(sp.mul)))
            coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
        else
            render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE_MINUS_SRC_ALPHA, BLENDFUNC.ADD, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD)
            render.setRGBA(sp.mul[1], sp.mul[2], sp.mul[3], 255)
            coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
            -- alpha = lerp(the paint's mask, the guess for the texture, t.a)
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ZERO, BLEND.ONE_MINUS_SRC_ALPHA, BLENDFUNC.ADD)
            render.setRGBA(255, 255, 255, 255)
            coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ONE, BLEND.ONE, BLENDFUNC.ADD)
            render.setRGBA(255, 255, 255, q255(F + (1 - F) * ell(sp.mul) * LMASK_GUESS))
            coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
        end
    elseif sp.car then
        -- base = lerp(k v1, r1 t.rgb, t.a): the paint, then the texture over it by its own alpha
        render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
        render.setRGBA(sp.fill[1], sp.fill[2], sp.fill[3], 0)
        render.drawRectFast(x - gl, y - gt, w + gl + gr, h + gt + gb)
        bind(self, S)
        render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE_MINUS_SRC_ALPHA, BLENDFUNC.ADD, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD)
        render.setRGBA(sp.mul[1], sp.mul[2], sp.mul[3], 255)
        coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
        -- alpha = t.a v1.w, the colour kept
        render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
        render.setRGBA(255, 255, 255, sp.a)
        coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
    else
        -- tex x colour (alpha x opacity)
        bind(self, S)
        render.overrideBlend(true, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
        render.setRGBA(sp.col[1], sp.col[2], sp.col[3], opaque and 255 or sp.a)
        coverRect(x, y, w, h, gl, gr, gt, gb, u0, v0, u1, v1)
        if opaque then
            render.overrideBlend(true, BLEND.ZERO, BLEND.ONE, BLENDFUNC.ADD, BLEND.ONE, BLEND.ZERO, BLENDFUNC.ADD)
            render.setRGBA(255, 255, 255, 255)
            render.drawRectFast(x - gl, y - gt, w + gl + gr, h + gt + gb)
        end
    end
end
-- a patch of the piece's picture (Body:imagePatch) over its rect: the piece's gutter on the sides it shares
function Body:paintPatch(sp, pt) for _ in next, NOJIT do end
    local P = self:sheet(pt.sheet)
    if not P then return end
    local t = sp.t
    local gl = pt.x == 0 and sp.gx or 0
    local gr = pt.x + pt.w == t.w and sp.gx or 0
    local gt = pt.y == 0 and sp.gy or 0
    local gb = pt.y + pt.h == t.h and sp.gy or 0
    paintRect(self, sp, P, sp.x + pt.x, sp.y + pt.y, pt.w, pt.h, gl, gr, gt, gb, 0, 0, 1, 1)
end
function Body:paintPiece(sp) for _ in next, NOJIT do end
    local S = self:sheet(sp.t.sheet)
    if not S then return end                               -- (a stale piece of a freed picture)
    local t = sp.t
    local gx, gy = sp.gx, sp.gy
    paintRect(self, sp, S, sp.x, sp.y, sp.w, sp.h, gx, gx, gy, gy, t.x / S.w, t.y / S.h, (t.x + t.w) / S.w, (t.y + t.h) / S.h)
    if t.patches then for _, pt in ipairs(t.patches) do for _ in next, NOJIT do end self:paintPatch(sp, pt) end end
end

-- ------------------------------------------------------------------ materials
local KIND_FLAGS = { solid = F_NOCULL, test = F_NOCULL + F_ALPHATEST, blend = F_NOCULL + F_TRANSLUCENT, add = F_NOCULL + F_ADDITIVE }

-- the material of a piece: atlas pieces share one per (kind, alpha ref, page); a texture larger than a page has its
-- own (its image's texture, the colour as $color2)
-- (a page material per finish too: "~" the finish key, or "~dyn:" the paint source, whose finish follows the G menu's
-- paint (Body:recolour); past FIN_MAT_CAP materials a new fixed finish shares the plain material)
function Body:materialFor(sp, fin) for _ in next, NOJIT do end
    local key
    fin = sp.dyn and sp.fin or fin
    if self.plain then fin = nil end
    if sp.direct then
        key = "direct:" .. sp.key .. (fin and not sp.dyn and ("~" .. fin.key) or "")
    else
        local fk = fin and (sp.dyn and ("dyn:" .. sp.dyn) or fin.key) or nil
        key = sp.kind .. ":" .. sp.ref .. (fk and ("~" .. fk) or "") .. "#" .. sp.page
        if fk and not sp.dyn and not self.mats[key] and (self.matN or 0) >= FIN_MAT_CAP then
            key = sp.kind .. ":" .. sp.ref .. "#" .. sp.page
        end
    end
    local m = self.mats[key]
    if m then return m, key end
    m = material.create("VertexLitGeneric")
    self.matN = (self.matN or 0) + 1
    if string.find(key, "~", 1, true) or sp.direct then self.matFin[m] = fin; applyFinish(m, fin, self.look) end
    if sp.dyn and string.find(key, "~dyn:", 1, true) then self.dynMats[key] = sp.dyn end
    local flags = KIND_FLAGS[sp.kind] + (self.bake and F_VERTEXCOLOR or 0)
    m:setInt("$flags", flags)
    self.matFlags[m] = flags
    if sp.kind == "test" then m:setFloat("$alphatestreference", sp.ref / 255) end
    if sp.direct then
        local S = self:sheet(sp.t.sheet)
        m:setTexture("$basetexture", S.image:getTexture("$basetexture"))
        local c = sp.car and sp.mul or sp.col
        m:setVector("$color2", Vector(c[1] / 255, c[2] / 255, c[3] / 255))
        if sp.kind ~= "solid" then m:setFloat("$alpha", sp.a / 255) end
    elseif self.painted and self.rt[self.rtLive][sp.page] then
        m:setTextureRenderTarget("$basetexture", self.rt[self.rtLive][sp.page])
    end                                                    -- (a new page's material gets it at the next paint)
    m:recompute()
    self.mats[key] = m
    -- the sparkle pass's material: solid pieces whose finish has flakes, and the G-menu paint (it may get them later)
    if self.look.flakeStyle == "sparkle" and self.look.spark > 0 and self.finK.flake > 0 and sp.kind == "solid" and (sp.dyn or (fin and fin.flake))
        and self.matN < 38 then
        local sm = material.create("VertexLitGeneric")
        self.matN = self.matN + 1
        sm:setInt("$flags", F_NOCULL + F_ADDITIVE)
        sm:setTexture("$basetexture", "tools/toolsblack")
        sm:setVector("$color2", Vector(0, 0, 0))
        self.sparks[key] = sm
        setSpark(self, key)
    end
    return m, key
end

-- ------------------------------------------------------------------ meshes
-- D3D row-vector matrices (p' = p M), 1-based 16-arrays
local function mmulRaw(a, b) for _ in next, NOJIT do end
    local o = {}
    for r = 0, 3 do for _ in next, NOJIT do end
        local r4 = r * 4
        local a0, a1, a2, a3 = a[r4 + 1], a[r4 + 2], a[r4 + 3], a[r4 + 4]
        for c = 1, 4 do for _ in next, NOJIT do end o[r4 + c] = a0 * b[c] + a1 * b[4 + c] + a2 * b[8 + c] + a3 * b[12 + c] end
    end
    return o
end
-- inverse of a rigid matrix (rotation rows orthonormal): R^T and -t R^T
local function invRigid(m) for _ in next, NOJIT do end
    local o = { m[1], m[5], m[9], 0, m[2], m[6], m[10], 0, m[3], m[7], m[11], 0, 0, 0, 0, 1 }
    local tx, ty, tz = m[13], m[14], m[15]
    o[13] = -(tx * o[1] + ty * o[5] + tz * o[9])
    o[14] = -(tx * o[2] + ty * o[6] + tz * o[10])
    o[15] = -(tx * o[3] + ty * o[7] + tz * o[11])
    return o
end
Body.mmul, Body.invRigid = mmulRaw, invRigid

-- the triangles of one model draw, as Starfall mesh vertices in the frame R (a D3D matrix taking model space to the
-- holder's frame, W metres; nil = identity), on the piece's place. Appends to list; yields as it goes.
-- decode tables (built once, inside the first build's coroutine): int16 position * POS_K, u16 / 65535, int8 / 127
local POS16, UV16, NRM8
local function decodeTables() for _ in next, NOJIT do end
    POS16, UV16, NRM8 = {}, {}, {}
    for v = 0, 255 do for _ in next, NOJIT do end NRM8[v] = (v >= 128 and v - 256 or v) / 127 end
    local P, T = {}, {}
    for v = 0, 65535 do for _ in next, NOJIT do end
        P[v] = (v >= 32768 and v - 65536 or v) * POS_K
        T[v] = v / 65535
        if v % 16384 == 16383 then coroutine.yield() end
    end
    POS16, UV16 = P, T
end
-- ao: the draw's baked light, one byte a vertex (tools/bake_ao.py; nil: none), as the vertex colour
-- den: a {world area m^2, uv area} sum to add the triangles to, and then the vertices get tangents (the flake normal
-- map, Source's userdata: any frame around N will do, the flakes being white noise); nil: neither
local function addDraw(self, list, d, sp, R, ao, den) for _ in next, NOJIT do end
    if not UV16 then decodeTables() end
    local U_ = self.units
    local src = d.src or self                              -- a part's draw reads its own file
    local base = src.base + d.at
    local s = src.dat
    local verts = {}
    local u0, v0, us, vs = 0, 0, 1, 1
    if not sp.direct then u0, v0, us, vs = sp.x / PAGE, sp.y / PAGE, sp.w / PAGE, sp.h / PAGE end
    local r1, r2, r3, r5, r6, r7, r9, r10, r11, t1, t2, t3 = 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0
    if R then r1, r2, r3, r5, r6, r7, r9, r10, r11, t1, t2, t3 = R[1], R[2], R[3], R[5], R[6], R[7], R[9], R[10], R[11], R[13], R[14], R[15] end
    local MD = d.morphD                                    -- Autosculpt: the base solid's offsets (nfsc_sculpt.lua geometry)
    -- what the file says about this draw never changes: decoded once into flat arrays (8 numbers a vertex: model-space
    -- position, normal, uv; 6 for a morph draw's sources: 3 group vertices and their weights) and the index list
    local BC, IX = d._bc, d._ix
    if not BC then
        BC, IX = {}, {}
        local p, k = base + 1, 0
        for i = 1, d.nv do for _ in next, NOJIT do end
            local x0, x1, y0, y1, z0, z1, nx, ny, nz, a0, a1, b0, b1 = byte(s, p, p + 12)
            BC[k + 1], BC[k + 2], BC[k + 3] = POS16[x0 + x1 * 256], POS16[y0 + y1 * 256], POS16[z0 + z1 * 256]
            BC[k + 4], BC[k + 5], BC[k + 6] = NRM8[nx], NRM8[ny], NRM8[nz]
            BC[k + 7], BC[k + 8] = UV16[a0 + a1 * 256], UV16[b0 + b1 * 256]
            k = k + 8; p = p + 13
            if i % 400 == 0 then coroutine.yield() end
        end
        p = src.base + d.ia + 1                            -- the indices (2-aligned after the vertices)
        for i = 1, d.ni do for _ in next, NOJIT do end
            local a, b = byte(s, p, p + 1)
            IX[i] = a + b * 256 + 1
            p = p + 2
            if i % 1200 == 0 then coroutine.yield() end
        end
        d._bc, d._ix = BC, IX
    end
    local MC = MD and d._mc
    if MD and not MC then
        MC = {}
        local pp, k = src.base + d.prov + 1, 0
        for i = 1, d.nv do for _ in next, NOJIT do end
            -- the vertex's sources (3 x u32 group vertex, 2 x u16 weights / 65535)
            local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15, b16 = byte(s, pp, pp + 15)
            local w1, w2 = (b13 + b14 * 256) / 65535, (b15 + b16 * 256) / 65535
            MC[k + 1] = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
            MC[k + 2] = b5 + b6 * 256 + b7 * 65536 + b8 * 16777216
            MC[k + 3] = b9 + b10 * 256 + b11 * 65536 + b12 * 16777216
            MC[k + 4], MC[k + 5], MC[k + 6] = 1 - w1 - w2, w1, w2
            k = k + 6; pp = pp + 16
            if i % 400 == 0 then coroutine.yield() end
        end
        d._mc = MC
    end
    local k, m = 0, 0
    for i = 1, d.nv do for _ in next, NOJIT do end
        local x, y, z, nx, ny, nz = BC[k + 1], BC[k + 2], BC[k + 3], BC[k + 4], BC[k + 5], BC[k + 6]
        local u, v = BC[k + 7], BC[k + 8]
        k = k + 8
        if MD then
            -- the sources' offsets, weighted
            local c1, c2, c3, c4, c5, c6, c7, c8, hit = 0, 0, 0, 0, 0, 0, 0, 0, false
            for q = 1, 3 do for _ in next, NOJIT do end
                local w = MC[m + 3 + q]
                local dd = w ~= 0 and MD[MC[m + q]]
                if dd then
                    hit = true
                    c1, c2, c3, c4 = c1 + w * dd[1], c2 + w * dd[2], c3 + w * dd[3], c4 + w * dd[4]
                    c5, c6, c7, c8 = c5 + w * dd[5], c6 + w * dd[6], c7 + w * dd[7], c8 + w * dd[8]
                end
            end
            m = m + 6
            if hit then
                x, y, z = x + c1, y + c2, z + c3
                nx, ny, nz = nx + c4, ny + c5, nz + c6
                local l = sqrt(nx * nx + ny * ny + nz * nz)
                if l > 0 then nx, ny, nz = nx / l, ny / l, nz / l end
                u, v = clamp01(u + c7), clamp01(v + c8)
                if c7 == 0 and c8 == 0 then u, v = BC[k - 1], BC[k] end   -- (du = dv = 0: no clamp, as before)
            end
        end
        verts[i] = { pos = Vector((x * r1 + y * r5 + z * r9 + t1) * U_, (x * r2 + y * r6 + z * r10 + t2) * U_, (x * r3 + y * r7 + z * r11 + t3) * U_),
            normal = Vector(nx * r1 + ny * r5 + nz * r9, nx * r2 + ny * r6 + nz * r10, nx * r3 + ny * r7 + nz * r11),
            u = u0 + u * us, v = v0 + v * vs }
        if ao then local a = byte(ao, i) or 255; verts[i].color = Color(a, a, a, 255) end
        if den then
            local wx, wy, wz = nx * r1 + ny * r5 + nz * r9, nx * r2 + ny * r6 + nz * r10, nx * r3 + ny * r7 + nz * r11
            local tx, ty, tz = wy, -wx, 0                  -- N x up, or N x forward when N is near up
            if wz > 0.9 or wz < -0.9 then tx, ty, tz = 0, wz, -wy end
            local l = sqrt(tx * tx + ty * ty + tz * tz)
            if l > 0 then verts[i].userdata = { tx / l, ty / l, tz / l, 1 } end
        end
        if i % 200 == 0 then coroutine.yield() end
    end
    local n = #list
    for i = 1, d.ni do for _ in next, NOJIT do end
        n = n + 1
        list[n] = verts[IX[i]]
        if i % 600 == 0 then coroutine.yield() end
    end
    if den then
        -- the texel density the flake map's $bumptransform follows (Body:flakeScales)
        local wa, ua, iu = 0, 0, 1 / U_
        for i = 1, d.ni - 2, 3 do for _ in next, NOJIT do end
            local a, b, c = verts[IX[i]], verts[IX[i + 1]], verts[IX[i + 2]]
            local pa, pb, pc = a.pos, b.pos, c.pos
            local ax, ay, az = pb[1] - pa[1], pb[2] - pa[2], pb[3] - pa[3]
            local bx, by, bz = pc[1] - pa[1], pc[2] - pa[2], pc[3] - pa[3]
            local cx, cy, cz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
            wa = wa + sqrt(cx * cx + cy * cy + cz * cz) * 0.5 * iu * iu
            ua = ua + abs((b.u - a.u) * (c.v - a.v) - (c.u - a.u) * (b.v - a.v)) * 0.5
            if i % 900 == 1 then coroutine.yield() end
        end
        den[1], den[2] = den[1] + wa, den[2] + ua
    end
end

-- a group's vertex list as meshes of at most MAX_VERTS (created here, kept in self.meshes)
local function makeMeshes(self, list, out) for _ in next, NOJIT do end
    for from = 1, #list, MAX_VERTS do for _ in next, NOJIT do end
        local part = {}
        for i = from, min(#list, from + MAX_VERTS - 1) do for _ in next, NOJIT do end part[#part + 1] = list[i] end
        if #part >= 3 then
            while not U.mayBig("mesh", #part) do for _ in next, NOJIT do end coroutine.yield() end
            local m = U.big("mesh", #part, mesh.createFromTable, part, true)
            self.meshes[#self.meshes + 1] = m
            self.meshRef[m] = 1
            out[#out + 1] = m
        end
        coroutine.yield()
    end
end

-- ------------------------------------------------------------------ building a draw list's set
-- The draw list's signature: what is drawn (slot, model, the moving entries' identity). Lights are not part of it:
-- a light-driven draw is built in both states and switched by visibility.
local function signature(self, list) for _ in next, NOJIT do end
    -- the draw list is rebuilt every tick but rarely changes: compare field by field with the last one (no strings)
    local c = self.sigC
    if not c then c = { n = 0, str = "" }; self.sigC = c end
    local same, n = true, 0
    for _, e in ipairs(list) do for _ in next, NOJIT do end
        if e.model ~= "DEBUG_LOD_CUBE" then
            n = n + 1
            local r = c[n]
            if not r then r = {}; c[n] = r; same = false end
            local w, d, t = e.wheel or "", e.dual or "", e.tip or ""
            if r[1] ~= e.slot or r[2] ~= e.model or r[3] ~= w or r[4] ~= d or r[5] ~= t then
                same = false
                r[1], r[2], r[3], r[4], r[5] = e.slot, e.model, w, d, t
            end
        end
    end
    if same and n == c.n then return c.str end
    local t = {}
    for i = 1, n do for _ in next, NOJIT do end local r = c[i]; t[i] = r[1] .. ":" .. r[2] .. ":" .. r[3] .. ":" .. r[4] .. ":" .. r[5] end
    for i = n + 1, c.n do for _ in next, NOJIT do end c[i] = nil end
    c.n = n
    c.str = table.concat(t, "|")
    return c.str
end
local function movingKey(e) for _ in next, NOJIT do end return e.slot .. ":" .. e.wheel .. ":" .. (e.dual or 0) end

-- groups[key] = {mat, list, light = nil | {bit, state}}; key = material key .. "|" .. light .. "|" .. state
local function groupAdd(groups, key, mat, light, kind) for _ in next, NOJIT do end
    local g = groups[key]
    if not g then g = { mat = mat, list = {}, light = light, kind = kind }; groups[key] = g end
    return g
end

-- the pieces of one model draw: one, or one per state of the light bit its texture follows
-- CHIP DEVIATION (look, user 2026-12-08): the tyre draws (texture slot TIRE_STYLE01/02, bStringHash, before the
-- table swaps, so ExtendedCustomization tyres count too) take no finish: the game's small specular, x CONFIG.GLOSS
-- under Source's sun at exponent 2, read as glare over the whole rubber
local RUBBER = { e4cea024 = true, e4cea025 = true }
local function drawPieces(self, e, md, d) for _ in next, NOJIT do end
    local part = nil
    for _, p in ipairs(self.body.parts) do for _ in next, NOJIT do end if p.slot == e.slot then part = p; break end end
    local partTable = e.table or (part and part.table and part.table[1]) or nil
    local tex0 = d.tex and d.tex[1]
    if not tex0 then return {} end
    local c, dyn = constantsOf(self, md, d, e.swaps)
    local fin = not dyn and not RUBBER[tex0] and finishOf(c, d.effect, self.finK) or nil
    local bit_ = lightBit(self, partTable, tex0)
    if not bit_ then
        local sp = self:piece(tableTexture(self, partTable, tex0, 0), c, d.effect, dyn)
        return sp and { { sp = sp, fin = fin } } or {}
    end
    local out = {}
    for state = 0, 1 do for _ in next, NOJIT do end
        local sp = self:piece(tableTexture(self, partTable, tex0, state == 1 and bit_ or 0), c, d.effect, dyn)
        if sp then out[#out + 1] = { sp = sp, fin = fin, light = { bit = bit_, state = state } } end
    end
    return out
end
Body._addDraw, Body._drawPieces = addDraw, drawPieces   -- (tools/bake_ao.py's dump in the mock)

-- the coroutine body: every non-moving entry merged into groups in the body pivot's frame (Md), every moving entry
-- (wheels, brakes) its own groups in model space, placed by render matrix each frame
-- old: the shown set (a G-menu change: parts swapped, Autosculpt values): a group whose content key (its entries,
-- their matrices, draws and atlas pieces) matches the old set's group keeps its meshes (shared, refcounted); groups
-- with morphable draws are always rebuilt. Aftermarket parts' draws group apart from the stock ones, so a part swap
-- leaves the stock groups alone.
local pieceIds = setmetatable({}, { __mode = "k" })
local nextPiece = 0
local function pieceId(sp) for _ in next, NOJIT do end
    local id = pieceIds[sp]
    if not id then nextPiece = nextPiece + 1; id = nextPiece; pieceIds[sp] = id end
    return id
end
function Body:buildSet(list, Md, old) for _ in next, NOJIT do end
    local set = { groups = {}, moving = {}, holos = {} }
    for i = 0, #self.head.sheets - 1 do for _ in next, NOJIT do end
        local sh = self.head.sheets[i + 1]
        if not sh.gone then
            local kind, size = sh.png and "picture" or "image", sh.png and 1 or (sh.size or 100000)
            while not self.sheets[i] and not U.mayBig(kind, size) do for _ in next, NOJIT do end coroutine.yield() end
            U.big(kind, size, self.sheet, self, i); coroutine.yield()
        end
    end   -- temp files written here, not in a render hook
    local Mi = invRigid(Md)
    local managed = {}
    for _, p in ipairs(self.body.parts or {}) do for _ in next, NOJIT do end if p.managed then managed[p.slot] = true end end
    local plan, dirtyG, cks, dens = {}, {}, {}, {}
    for _, e in ipairs(list) do for _ in next, NOJIT do end
        local md = e.model ~= "DEBUG_LOD_CUBE" and U.key(self.body.models, e.model) or nil
        if md then
            local moving = e.wheel ~= nil
            local R = (not moving) and mmulRaw(e.matrix, Mi) or nil
            local ek = e.slot .. ":" .. e.model .. ":" .. (e.wheel or "") .. ":" .. (e.dual or "") .. ":" .. (e.tip or "") ..
                (R and (":" .. table.concat(R, ",")) or "")
            local fam = managed[e.slot] and "|p" or ""
            local holder, hk = set.groups, "G"
            if moving then
                local k = movingKey(e)
                set.moving[k] = set.moving[k] or { groups = {} }
                holder, hk = set.moving[k].groups, k
            end
            for di, d in ipairs(md.draws) do for _ in next, NOJIT do end
                local morph = d.prov and d.group and "|m" or ""   -- morphable draws in their own groups
                for _, P in ipairs(drawPieces(self, e, md, d)) do for _ in next, NOJIT do end
                    local _, mkey = self:materialFor(P.sp, P.fin)
                    local lk = P.light and (P.light.bit .. ":" .. P.light.state) or "-"
                    local gk = mkey .. "|" .. lk .. fam .. morph
                    local g = groupAdd(holder, gk, mkey, P.light, P.sp.kind)
                    g.hk, g.gk = hk, gk
                    if morph ~= "" then dirtyG[g] = true end
                    local c = cks[g]; if not c then c = {}; cks[g] = c end
                    -- the baked light of a fixed draw (tools/bake_ao.py key: slot:model:wheel:dual:tip:draw)
                    local ao = (not moving) and self.bake and self.bake[e.slot .. ":" .. e.model .. ":" .. (e.wheel or "") .. ":" ..
                        (e.dual or "") .. ":" .. (e.tip or "") .. ":" .. di] or nil
                    c[#c + 1] = ek .. "#" .. di .. "#" .. pieceId(P.sp) .. (ao and "#ao" or "")
                    -- (paint and flaked finishes: tangents + texel density, Body:flakeScales)
                    local fl = self.finK.flake > 0 and (P.sp.dyn or (P.fin and P.fin.flake))
                    if fl and not dens[mkey] then dens[mkey] = { 0, 0 } end
                    plan[#plan + 1] = { g, d, P.sp, R, ao, fl and dens[mkey] or nil }
                end
            end
        end
        coroutine.yield()
    end
    for g, c in pairs(cks) do for _ in next, NOJIT do end g.ck = table.concat(c, "|") end
    -- the old set's group for g, when its meshes are all still alive
    local function oldOf(g) for _ in next, NOJIT do end
        if not old or dirtyG[g] then return nil end
        local og
        if g.hk == "G" then og = old.groups[g.gk] else og = old.moving[g.hk] and old.moving[g.hk].groups[g.gk] end
        if not og or og.ck ~= g.ck or not og.meshes or #og.meshes == 0 then return nil end
        for _, m in ipairs(og.meshes) do for _ in next, NOJIT do end if not self.meshRef[m] then return nil end end
        return og
    end
    local keep = {}
    for _, gs in ipairs({ set.groups }) do for _ in next, NOJIT do end for _, g in pairs(gs) do for _ in next, NOJIT do end keep[g] = oldOf(g) end end
    for _, mv in pairs(set.moving) do for _ in next, NOJIT do end for _, g in pairs(mv.groups) do for _ in next, NOJIT do end keep[g] = oldOf(g) end end
    for _, it in ipairs(plan) do for _ in next, NOJIT do end
        if not keep[it[1]] then addDraw(self, it[1].list, it[2], it[3], it[4], it[5], it[6]) end
    end
    local function finish(groups) for _ in next, NOJIT do end
        for _, g in pairs(groups) do for _ in next, NOJIT do end
            g.meshes = {}
            local og = keep[g]
            if og and oldOf(g) then
                for i, m in ipairs(og.meshes) do for _ in next, NOJIT do end g.meshes[i] = m; self.meshRef[m] = self.meshRef[m] + 1 end
            else
                if og then for _, it in ipairs(plan) do for _ in next, NOJIT do end if it[1] == g then addDraw(self, g.list, it[2], it[3], it[4], it[5], it[6]) end end end
                makeMeshes(self, g.list, g.meshes)
            end
            g.list = nil
        end
    end
    finish(set.groups)
    for _, m in pairs(set.moving) do for _ in next, NOJIT do end finish(m.groups) end
    self:flakeScales(dens)
    return set
end

-- the flake map's scale per material: flakes of CONFIG.FLAKE_MM on the material's mean texel density (sqrt(world area /
-- uv area), metres per uv unit; the tile is FLAKE_TILE texels). A material whose groups were all kept keeps its scale.
local FLAKE_TILE = 128
function Body:flakeScales(dens) for _ in next, NOJIT do end
    for key, dn in pairs(dens) do for _ in next, NOJIT do end
        local m = self.mats[key]
        if m and dn[1] > 0 and dn[2] > 0 then
            local sc = sqrt(dn[1] / dn[2]) * 1000 / (FLAKE_TILE * self.look.flakeMM)
            if self.bumpScale[m] ~= sc then
                self.bumpScale[m] = sc
                local f = self.matFin[m]
                if f and f.flake then setBump(m, f, self.look, sc); m:recompute() end
                setSpark(self, key)
            end
        end
    end
end
-- DIAGNOSTIC (flakes not seen in GMod, 2026-12-09; remove once they show): what the sparkle pass has, one line
function Body:flakeReport() for _ in next, NOJIT do end
    local out, holos = {}, 0
    for _, h in ipairs(self.holos) do for _ in next, NOJIT do end if self.sparkHolo and self.sparkHolo[h] then holos = holos + 1 end end
    for key, sm in pairs(self.sparks) do for _ in next, NOJIT do end
        local m = self.mats[key]
        local f = m and self.matFin[m]
        local M = sm:getMatrix("$basetexturetransform")
        out[#out + 1] = string.format("%s: fy %s lv %s exp %s phong %s tint %s bump %s scale %s",
            string.sub(key, 1, 18), tostring(f and f.fy), tostring(f and f.flake), tostring(sm:getFloat("$phongexponent")),
            tostring(sm:getInt("$phong")), tostring(sm:getVector("$phongtint")), tostring(sm:getTexture("$bumpmap")),
            M and string.format("%.1f", M:getField(1, 1)) or "?")
    end
    local pc = self.body.ride_paint and self.body.ride_paint.constants
    return string.format("style %s FLAKE %s, paint fy %s, %d sparkle holograms | %s", tostring(self.look.flakeStyle),
        tostring(self.finK.flake), tostring(pc and pc.cvFlakes and pc.cvFlakes[2]), holos, table.concat(out, " | "))
end
-- a flake map arrived: the materials whose finish wants one take it
function Body:refreshFlakes() for _ in next, NOJIT do end
    for m, f in pairs(self.matFin) do for _ in next, NOJIT do end
        if f and f.flake then setBump(m, f, self.look, self.bumpScale[m]); m:recompute() end
    end
    for key in pairs(self.sparks) do for _ in next, NOJIT do end setSpark(self, key) end
end

-- holograms for a built set (in think: holograms can't be made in a render hook). pivot: the body's frame.
function Body:showSet(set, pivot) for _ in next, NOJIT do end
    local size = Vector(400, 400, 200)
    local function holo(g, parent) for _ in next, NOJIT do end
        local made = {}
        for _, m in ipairs(g.meshes) do for _ in next, NOJIT do end
            local h = holograms.create(parent:getPos(), parent:getAngles(), HOLO_MODEL)
            h:setRenderBounds(-size, size)
            h:setMesh(m)
            h:setMeshMaterial(self.mats[g.mat])
            h:setParent(parent)
            if g.kind == "blend" or g.kind == "add" then h:setRenderGroup(RENDERGROUP.TRANSLUCENT) end
            self.holos[#self.holos + 1] = h
            made[#made + 1] = h
            local sm = self.sparks[g.mat]
            if sm then                                     -- the sparkle pass: the same mesh, additive, drawn after
                local h2 = holograms.create(parent:getPos(), parent:getAngles(), HOLO_MODEL)
                h2:setRenderBounds(-size, size)
                h2:setMesh(m)
                h2:setMeshMaterial(sm)
                h2:setParent(parent)
                h2:setRenderGroup(RENDERGROUP.TRANSLUCENT)
                self.sparkHolo = self.sparkHolo or setmetatable({}, { __mode = "k" }); self.sparkHolo[h2] = true
                self.holos[#self.holos + 1] = h2
                made[#made + 1] = h2
            end
        end
        g.holos = made
    end
    for _, g in pairs(set.groups) do for _ in next, NOJIT do end holo(g, pivot) end
    for _, mv in pairs(set.moving) do for _ in next, NOJIT do end
        for _, g in pairs(mv.groups) do for _ in next, NOJIT do end holo(g, pivot) end
    end
    set.shown = true
end

-- ------------------------------------------------------------------ per frame
-- A frame's D3D matrix (W metres) as the VMatrix Source applies to a hologram's model (column vectors, units)
local function vmatrix(m, units, out) for _ in next, NOJIT do end
    out:setUnpacked(m[1], m[5], m[9], m[13] * units,
                    m[2], m[6], m[10], m[14] * units,
                    m[3], m[7], m[11], m[15] * units,
                    0, 0, 0, 1)
    return out
end
Body.vmatrix = vmatrix

-- think: build the set the draw list asks for (paced), show it once the atlas is painted, place the moving parts.
-- list: nfsc_draw.lua's draw list (W); Md: the body frame matrix the list's body entries are relative to;
-- pivot: the hologram standing at Md (the caller moves it); lights: pkt.lightsOn.
function Body:think(list, Md, pivot, lights) for _ in next, NOJIT do end
    if self.dead then return false end
    if self.dropQ and not self.dirty and not self.repaintAt and self.painted then self:dropPictures() end
    if self.dirty and self.painted then                    -- a repaint with new images (recolour, patches): their sheets made here
        local t0 = timer.systime()
        for i = 0, #self.head.sheets - 1 do for _ in next, NOJIT do end
            if not self.sheets[i] and not self.head.sheets[i + 1].gone then
                local sh = self.head.sheets[i + 1]
                -- (the chip's own pictures: a cost per call of their own, so small patches don't skew the sheets' per-byte cost)
                local kind, size = sh.png and "picture" or "image", sh.png and 1 or (sh.size or 100000)
                if not U.mayBig(kind, size) then break end
                U.big(kind, size, self.sheet, self, i)
                if timer.systime() - t0 >= min(0.003, U.left()) then break end   -- (more next frame)
            end
        end
    end
    local sg = signature(self, list)
    if sg ~= self.sigS or self.geomVer ~= self.sigG then self.sigS, self.sigG = sg, self.geomVer; self.sigFull = sg .. "#" .. (self.geomVer or 0) end
    local sig = self.sigFull    -- geomVer: the parts' shapes (Autosculpt) changed
    local set = self.sets[sig]
    if not set and not self.thread then
        local L, M = list, Md
        local cur = self.current
        local old = cur and cur ~= self.retired and not self.dirty and cur or nil
        self.thread = coroutine.create(function() for _ in next, NOJIT do end self.sets[sig] = self:buildSet(L, M, old) end)
    end
    if self.thread then
        local from = timer.systime()
        local slice = U.slice(SLICE)
        while self.thread and slice > 0 and timer.systime() - from < slice do for _ in next, NOJIT do end
            local ok, res = pcall(coroutine.resume, self.thread)
            if not ok then self.dead = true; self.thread = nil; error("the car's body failed: " .. tostring(type(res) == "table" and (res.message or res[1]) or res)) end
            -- (Starfall's resume is unprotected and returns only what's yielded: the set is stored by the coroutine)
            if coroutine.status(self.thread) == "dead" then self.thread = nil end
        end
    end
    -- the asked set once built and painted, else the one shown (its pieces keep their places through a repaint)
    set = self.sets[sig]
    if not set or self.dirty or not self.painted then set = self.current end
    -- settled: the asked set is built, painted and shown (nothing left for later frames)
    self.settled = self.sets[sig] ~= nil and self.sets[sig] == set and not self.thread and not self.dirty and self.painted == true
    if not set then return false end
    -- a shared body (opts.noShow: the police chip's master, nfsc_police_draw.lua): only builds and paints; each car
    -- shows the current set with holograms of its own
    if self.noShow then
        if set ~= self.current then self.current = set; set.used = timer.realtime(); self:evict() end
        return true
    end
    if not set.shown then self:showSet(set, pivot) end
    if set ~= self.current then
        -- the set it replaces lets its holograms go (200 per owner); its meshes stay cached for a while (KEEP_SETS)
        if self.current then
            if self.retired == self.current then freeSet(self, self.current); self.retired = nil
            else self:dropHolos(self.current) end
        end
        self.current = set
        set.used = timer.realtime()
        self:evict()
        for _, g in pairs(set.groups) do for _ in next, NOJIT do end for _, h in ipairs(g.holos) do for _ in next, NOJIT do end h:setNoDraw(false) end end
    end
    -- moving parts: their render matrices relative to the pivot; light-driven groups by the light state
    local Mi = invRigid(Md)
    self.vm = self.vm or {}
    local seen = {}
    for _, e in ipairs(list) do for _ in next, NOJIT do end
        if e.wheel ~= nil then
            local mv = set.moving[movingKey(e)]
            if mv then
                local k = movingKey(e)
                seen[k] = true
                local vm = self.vm[k] or Matrix()
                self.vm[k] = vmatrix(mmulRaw(e.matrix, Mi), self.units, vm)
                for _, g in pairs(mv.groups) do for _ in next, NOJIT do end
                    for _, h in ipairs(g.holos) do for _ in next, NOJIT do end h:setRenderMatrix(vm); h:setNoDraw(false) end
                end
            end
        end
    end
    for k, mv in pairs(set.moving) do for _ in next, NOJIT do end
        if not seen[k] then for _, g in pairs(mv.groups) do for _ in next, NOJIT do end for _, h in ipairs(g.holos) do for _ in next, NOJIT do end h:setNoDraw(true) end end end
    end
    local function lit(g) for _ in next, NOJIT do end
        if not g.light then return true end
        local on = band(lights or 0, g.light.bit) ~= 0
        return on == (g.light.state == 1)
    end
    for _, g in pairs(set.groups) do for _ in next, NOJIT do end
        if g.light then local show = lit(g); for _, h in ipairs(g.holos) do for _ in next, NOJIT do end h:setNoDraw(not show) end end
    end
    for k, mv in pairs(set.moving) do for _ in next, NOJIT do end
        if seen[k] then for _, g in pairs(mv.groups) do for _ in next, NOJIT do end if g.light then local show = lit(g); for _, h in ipairs(g.holos) do for _ in next, NOJIT do end h:setNoDraw(not show) end end end end
    end
    return true
end

-- a set's holograms removed (it can be shown again: showSet makes them anew from its meshes)
function Body:dropHolos(set) for _ in next, NOJIT do end
    local function drop(g) for _ in next, NOJIT do end
        for _, h in ipairs(g.holos or {}) do for _ in next, NOJIT do end
            if h:isValid() then h:remove() end
            for i = #self.holos, 1, -1 do for _ in next, NOJIT do end if self.holos[i] == h then table.remove(self.holos, i); break end end
        end
        g.holos = nil
    end
    for _, g in pairs(set.groups) do for _ in next, NOJIT do end drop(g) end
    for _, mv in pairs(set.moving) do for _ in next, NOJIT do end for _, g in pairs(mv.groups) do for _ in next, NOJIT do end drop(g) end end
    set.shown = false
end
-- a set's meshes destroyed (its holograms first)
freeSet = function(self, set) for _ in next, NOJIT do end
    if set.shown then self:dropHolos(set) end
    local function free(g) for _ in next, NOJIT do end
        for _, m in ipairs(g.meshes or {}) do for _ in next, NOJIT do end
            local c = (self.meshRef[m] or 1) - 1
            if c > 0 then self.meshRef[m] = c else
                self.meshRef[m] = nil
                m:destroy()
                for k = #self.meshes, 1, -1 do for _ in next, NOJIT do end if self.meshes[k] == m then table.remove(self.meshes, k); break end end
            end
        end
        g.meshes = {}
    end
    for _, g in pairs(set.groups) do for _ in next, NOJIT do end free(g) end
    for _, mv in pairs(set.moving) do for _ in next, NOJIT do end for _, g in pairs(mv.groups) do for _ in next, NOJIT do end free(g) end end
end
-- the meshes of all but the KEEP_SETS most recently shown sets destroyed (1000 meshes / 1M triangles per owner)
local KEEP_SETS = 3
-- The shadow passes of the car draw (nfsc_draw.lua shadowCall: the stock shadow, or EC's neon): strips of the 4 x 4 grid,
-- the pass's texture over the whole grid x vertex colour (ABGR; 0x80 = 1), alpha blended, depth tested, not written
-- (index.html drawShadows). toWorld(x, y, z) -> Vector. Returns the quads drawn.
function Body:shadowReady(passes) for _ in next, NOJIT do end                           -- the passes' sheets (a temp file: not in a render hook)
    local done = self.shadowDone
    if not done then done = {}; self.shadowDone = done end
    for _, p in ipairs(passes) do for _ in next, NOJIT do end
        if not done[p.tex] then
            local t = U.key(self.head.tex, string.format("%08x", p.tex))
            if not t then done[p.tex] = true
            elseif self.sheets[t.sheet] then done[p.tex] = true
            else
                local sh = self.head.sheets[t.sheet + 1]
                if U.mayBig("image", sh.size or 100000) then U.big("image", sh.size or 100000, self.sheet, self, t.sheet) end
            end
        end
    end
end
function Body:drawShadows(passes, toWorld) for _ in next, NOJIT do end
    local drawn = 0
    for _, p in ipairs(passes) do for _ in next, NOJIT do end
        local t = U.key(self.head.tex, string.format("%08x", p.tex))
        local S = t and self.sheets[t.sheet]
        if S and #p.strips > 0 then
            local u0, v0, u1, v1 = t.x / S.w, t.y / S.h, (t.x + t.w) / S.w, (t.y + t.h) / S.h
            local c = p.colour
            local cr, cg, cb = min(255, band(c, 0xFF) * 2), min(255, band(rshift(c, 8), 0xFF) * 2), min(255, band(rshift(c, 16), 0xFF) * 2)
            local ca = band(rshift(c, 24), 0xFF)
            local W = {}
            for i, v in ipairs(p.verts) do for _ in next, NOJIT do end W[i] = toWorld(v[1], v[2], v[3]) end
            local n = #p.strips * 3
            render.setMaterial(S.image)
            render.overrideBlend(true, BLEND.SRC_ALPHA, BLEND.ONE_MINUS_SRC_ALPHA, BLENDFUNC.ADD)
            mesh.generate(nil, MATERIAL.QUADS, n, function() for _ in next, NOJIT do end
                for _, r in ipairs(p.strips) do for _ in next, NOJIT do end
                    for j = 0, 2 do for _ in next, NOJIT do end
                        local a, b, d, e = r * 4 + j + 1, (r + 1) * 4 + j + 1, (r + 1) * 4 + j + 2, r * 4 + j + 2   -- a b d e: one winding
                        for _, q in ipairs({ a, b, d, e }) do for _ in next, NOJIT do end
                            local uv = p.uvs[q]
                            mesh.writePosition(W[q]); mesh.writeColor(cr, cg, cb, ca)
                            mesh.writeUV(0, u0 + uv[1] * (u1 - u0), v0 + uv[2] * (v1 - v0))
                            mesh.advanceVertex()
                        end
                    end
                end
            end)
            render.overrideBlend(false)
            drawn = drawn + n
        end
    end
    return drawn
end

function Body:evict() for _ in next, NOJIT do end
    local list = {}
    for sig, set in pairs(self.sets) do for _ in next, NOJIT do end list[#list + 1] = { sig = sig, set = set } end
    if #list <= KEEP_SETS then return end
    table.sort(list, function(a, b) for _ in next, NOJIT do end return (a.set.used or 0) > (b.set.used or 0) end)
    for i = KEEP_SETS + 1, #list do for _ in next, NOJIT do end
        local set = list[i].set
        if set ~= self.current then
            freeSet(self, set)
            self.sets[list[i].sig] = nil
        end
    end
end
-- the body's colours changed (the G menu's paint / tint: body.cri_materials, body.ride_paint): every built set is
-- stale. The shown one stays up until its rebuild is painted, then goes; a nearly full atlas starts over (one repaint).
function Body:invalidate() for _ in next, NOJIT do end
    self.thread = nil
    self.settled = false
    for _, set in pairs(self.sets) do for _ in next, NOJIT do end if set ~= self.current then freeSet(self, set) end end
    self.sets = {}
    if self.current then self.retired = self.current end
    if self.pages >= MAX_PAGES - 1 then
        self.pieces, self.pageShelf, self.pages, self.painted, self.dirty, self.allDirty = {}, {}, 0, false, true, true
    end
end

-- the car's baked light arrived (tools/bake_ao.py: {key: hex, one byte a vertex}): the sets are built again with it
-- as vertex colours. CHIP LOOK CHOICE (user 2026-12-07), not the game's: the stock car's own shape at rest, so parts
-- and Autosculpt keep the stock values where their draws match (a swapped part's draws have other keys: no bake)
function Body:setBake(t) for _ in next, NOJIT do end
    local b = {}
    for k, hex in pairs(t) do for _ in next, NOJIT do end
        b[k] = (string.gsub(hex, "%x%x", function(h) for _ in next, NOJIT do end return string.char(tonumber(h, 16)) end))
    end
    self.bake = b
    for _, m in pairs(self.mats) do for _ in next, NOJIT do end
        local flags = self.matFlags[m]
        if flags and band(flags, F_VERTEXCOLOR) == 0 then
            self.matFlags[m] = flags + F_VERTEXCOLOR
            m:setInt("$flags", flags + F_VERTEXCOLOR); m:recompute()
        end
    end
    self:invalidate()
end

-- out of sight (a far watcher, Phase 14): the shown set's holograms go, its meshes stay cached; think shows it again
function Body:hide() for _ in next, NOJIT do end
    if self.current then self:dropHolos(self.current); self.current = nil end
end

-- everything let go: holograms, meshes, materials, render targets, images (playbook 5.2 'Unloading')
function Body:destroy() for _ in next, NOJIT do end
    self.dead, self.thread = true, nil
    for _, h in ipairs(self.holos) do for _ in next, NOJIT do end if h:isValid() then h:remove() end end
    for _, m in ipairs(self.meshes) do for _ in next, NOJIT do end m:destroy() end
    for _, m in pairs(self.mats) do for _ in next, NOJIT do end m:destroy() end
    for _, m in pairs(self.sparks) do for _ in next, NOJIT do end m:destroy() end
    if self.copy then self.copy:destroy() end
    for _, name in pairs(self.rt[1]) do for _ in next, NOJIT do end pcall(render.destroyRenderTarget, name) end
    self.holos, self.meshes, self.mats, self.sets, self.current, self.meshRef = {}, {}, {}, {}, nil, {}
    self.dynMats, self.matN, self.matFlags, self.sparks = {}, 0, {}, {}
end

return Body
