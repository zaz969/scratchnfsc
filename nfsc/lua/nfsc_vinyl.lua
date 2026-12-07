--@name NFSC vinyl
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_vinyl.js (tools/vinyl.py): the layered vinyl compositor 0xB76860 (start 0x7D1320,
-- step 0x7DBA00 / 0x7B2B30, layer setup 0x7D09D0, rasteriser 0x7C7C00 passes 1..14) and the FE record -> ride rebuild
-- 0x4AE930 (rideFromRecord). Every float operation is binary32 (x87 at 24-bit precision); _ftol2 truncates. Same results
-- as the JS for the same canvas size (tools/parity.py --vinyl).
-- CHIP DEVIATION (PORT_EXCEPTIONS 29, user 2026-11-30): the chip composites on a 1024 x 1024 canvas instead of the
-- skin's 2048 x 2048 (the game's 4096 x 4096 masks don't fit Starfall's Lua memory); the shapes, colours and passes are
-- the same, at half the resolution.
-- Cost (not in the JS): the masks are cleared only where the last shape wrote (the rest is still zero), the AA fill
-- reads its blend results from tables (the same binary32 operations, done once per coverage / byte value), the
-- distance pass derives the old bit patterns only for the pixels it reads. The work yields (coroutine) when the
-- caller's deadline passes (M.deadline). The masks, blend buffer, canvas and LOWER are built once and kept; a run
-- restores only the 32 x 32 tiles the last one wrote.
-- Library: vinyl/lib.dat (tools/export_chip_custom.py vinyl): head {consts, fit_table, index: {name: {at, len}}},
-- payload the shapes' points (u16), then one JSON blob per vinyl {cx, cy, fit, shapes: [{contours, c07, s08, s09,
-- s0A, s0B, s0C, at, n}]}, decoded when the vinyl is first drawn.
local U = require("nfsc_util.lua")
local r, tr = U.f32, U.trunc
local floor, min, max, abs, sqrt = math.floor, math.min, math.max, math.abs, math.sqrt
local band, bor, rshift, lshift, arshift, tobit = bit.band, bit.bor, bit.rshift, bit.lshift, bit.arshift, bit.tobit
local byte = string.byte
local yield = coroutine.yield
local now = (timer and timer.systime) or os.clock

local M = {}

local DL = math.huge                                       -- the running slice's end (never yields without one)
function M.deadline(t) for _ in next, NOJIT do end DL = t or math.huge end
-- (also near the CPU quota, whatever the deadline says: the rest of the frame has spent the headroom)
local avg, quota = cpuTotalAverage, cpuMax
local function tick() for _ in next, NOJIT do end if now() >= DL or (avg and DL < math.huge and avg() > 0.88 * quota()) then yield() end end
local CHUNK = 16384
-- t[0 .. n-1] = 0 for the entries not made yet (o.made counts them, so a run cut off goes on where it stopped)
local function make(o, t, n) for _ in next, NOJIT do end
    local i = o.made or 0
    while i < n do for _ in next, NOJIT do end
        local e = min(i + CHUNK, n)
        for k = i, e - 1 do for _ in next, NOJIT do end t[k] = 0 end
        i = e
        o.made = i
        tick()
    end
end

local K = nil                                              -- exe constants (lib consts)
local function c(a) for _ in next, NOJIT do end return K["c_" .. string.upper(string.format("%x", a))] end
local function u32(x) for _ in next, NOJIT do end return tobit(x) % 4294967296 end
local function swapRB(v) for _ in next, NOJIT do end return u32(bor(band(v, 0xFF00FF00), lshift(band(v, 0xFF), 16), band(rshift(v, 16), 0xFF))) end
local function clamp(v, lo, hi) for _ in next, NOJIT do end return min(max(v, lo), hi) end   -- 0x401110
local function s16(v) for _ in next, NOJIT do end return arshift(lshift(v, 16), 16) end
-- JS `tr(x) & 0xFF` (ToInt32 of a truncated value: NaN -> 0)
local function b8(x) for _ in next, NOJIT do end if x ~= x then return 0 end return band(tr(x), 0xFF) end
local function cbyte(col, j) for _ in next, NOJIT do end return band(rshift(col, 8 * j), 0xFF) end

-- 0x46DC30 sin of a u16 angle
local function sin16(a) for _ in next, NOJIT do end
    local x, sg = r(band(a, 0xFFFF) * c(0x9C6B7C)), 1.0
    if not (x < c(0x9C6BA4)) then x = r(x - c(0x9C6BA0))
    elseif not (x < c(0x9C33B8)) then x = r(x - c(0x9C6B9C)); sg = c(0x9C2914) end
    local x2 = r(x * x); local x3 = r(x2 * x); local x5 = r(x3 * x2); local x7 = r(x5 * x2)
    local v = r(x - r(x3 * c(0x9C6B98)))
    v = r(v + r(x5 * c(0x9C6B94)))
    v = r(v - r(x7 * c(0x9C6B90)))
    v = r(v + r(r(x7 * x2) * c(0x9C6B8C)))
    return r(v * sg)
end
local function fsin(x) for _ in next, NOJIT do end return sin16(tr(r(x * K.SIN_K))) end

-- ---------------------------------------------------------------- bit masks (0-based flat tables)
-- dirty rows: the rows written since the last clear (from column x0 on)
local Mask = {}
Mask.__index = Mask
function Mask.new(w, h) for _ in next, NOJIT do end
    local self = setmetatable({ w = w, h = h }, Mask)
    self.stride = band(rshift(w - 1, 5) + 4, bit.bnot(3))
    self.S = self.stride * 32
    self.bits = {}
    self.rows, self.x0 = {}, self.S
    return self
end
function Mask:mark(y, x) for _ in next, NOJIT do end self.rows[y] = true; if x < self.x0 then self.x0 = x end end
function Mask:clear() for _ in next, NOJIT do end
    local b, S, x0 = self.bits, self.S, self.x0
    for y in pairs(self.rows) do for _ in next, NOJIT do end
        local i0 = y * S
        for i = i0 + x0, i0 + S - 1 do for _ in next, NOJIT do end b[i] = 0 end
        tick()
    end
    self.rows, self.x0 = {}, S
end
function Mask:toggle(x, y) for _ in next, NOJIT do end
    if x < self.w and y >= 0 and y < self.h then
        local xx = max(x, 0)
        local i = y * self.S + xx
        self.bits[i] = bit.bxor(self.bits[i], 1)
        self:mark(y, xx)
    end
end
function Mask:set(x, y) for _ in next, NOJIT do end
    if x < self.w and y >= 0 and y < self.h then
        local xx = max(x, 0)
        self.bits[y * self.S + xx] = 1
        self:mark(y, xx)
    end
end
-- 0x7B40A0: inclusive prefix XOR per row over the stride (rows never written stay zero)
function Mask:parity() for _ in next, NOJIT do end
    local S, b = self.S, self.bits
    for y in pairs(self.rows) do for _ in next, NOJIT do end
        local a = 0
        local i0 = y * S
        for i = i0 + self.x0, i0 + S - 1 do for _ in next, NOJIT do end a = bit.bxor(a, b[i]); b[i] = a end
        tick()
    end
end

-- ---------------------------------------------------------------- rasteriser
local Raster = {}
Raster.__index = Raster
M.Raster = Raster
-- ws: a workspace {fill, line, stroke, blend} of this size (kept between runs), buf: the canvas buffer (px: 0-based
-- byte table B G R A)
function Raster.new(buf, w, h, ws) for _ in next, NOJIT do end
    local self = setmetatable({ buf = buf, canvas = buf.px, W = w, H = h, fill = ws.fill, line = ws.line, stroke = ws.stroke,
        blend = ws.blend, ws = ws, keys = {}, vals = {}, bb2 = { 0xFFFF, 0xFFFF, 0, 0 }, bb1 = { 0xFFFF, 0xFFFF, 0, 0 },
        ebox = { 0xFFFF, 0xFFFF, 0, 0 }, srad = 0 }, Raster)
    return self
end
-- the tiles a canvas pass is about to write (x1, y1 exclusive)
local SER = 0                                              -- the run serial (M.serial): chg[tile] = the last run writing it
function Raster:touch(x0, y0, x1, y1) for _ in next, NOJIT do end
    local b = self.buf
    local tw, used, tiles, rows, chg, ser = b.tw, b.used, b.tiles, b.rows, b.chg, SER
    for ty = rshift(y0, 5), rshift(y1 - 1, 5) do for _ in next, NOJIT do end
        rows[ty] = true
        for tx = rshift(x0, 5), rshift(x1 - 1, 5) do for _ in next, NOJIT do end local k = ty * tw + tx; used[k] = true; tiles[k] = true; chg[k] = ser end
    end
end
-- a new run's serial (call before Compositor:run): the tiles it writes are tagged with it
function M.serial() for _ in next, NOJIT do end SER = SER + 1; return SER end
function M.lastSerial() for _ in next, NOJIT do end return SER end
local function pot(n) for _ in next, NOJIT do end local p = 32; while p < n do for _ in next, NOJIT do end p = p * 2 end return p end
-- a run of n texels at x0 (a multiple of 32) as one or two power-of-two pieces {x, size, ...} inside 0..W
local function split(x0, n, W) for _ in next, NOJIT do end
    local p = pot(n)
    if p ~= n then p = p / 2 end
    local out = { min(x0, W - p), p }
    if n > p then
        local q = min(pot(n - p), W)
        out[3], out[4] = min(x0 + p, W - q), q
    end
    return out
end
-- the canvas boxes {x, y, w, h} holding every tile written by a run after serial `since` (power-of-two sides, inside
-- the canvas; columns of tiles more than one tile apart make separate groups, so a mirrored layer gives two; a group
-- is up to 2 x 2 boxes, its sides split into two powers of two rather than rounded up to one), or nil
-- when they'd cover more than `most` of the canvas (then a whole picture is cheaper)
function M.changedBoxes(b, since, most) for _ in next, NOJIT do end
    local tw, th, chg = b.tw, rshift(b.h + 31, 5), b.chg
    local lo, hi = {}, {}
    for k, s in pairs(chg) do for _ in next, NOJIT do end
        if s > since then
            local ty = floor(k / tw)
            local tx = k - ty * tw
            if not lo[tx] or ty < lo[tx] then lo[tx] = ty end
            if not hi[tx] or ty > hi[tx] then hi[tx] = ty end
        end
    end
    local boxes, area = {}, 0
    local tx = 0
    while tx < tw do for _ in next, NOJIT do end
        if lo[tx] then
            local x0, y0, y1, x1 = tx, lo[tx], hi[tx], tx
            local j = tx + 1
            while j < tw and (lo[j] or (j + 1 < tw and lo[j + 1])) do for _ in next, NOJIT do end
                if lo[j] then x1 = j; if lo[j] < y0 then y0 = lo[j] end; if hi[j] > y1 then y1 = hi[j] end end
                j = j + 1
            end
            local xs, ys = split(x0 * 32, (x1 - x0 + 1) * 32, b.w), split(y0 * 32, (y1 - y0 + 1) * 32, b.h)
            for i = 1, #xs, 2 do for _ in next, NOJIT do end
                for k = 1, #ys, 2 do for _ in next, NOJIT do end
                    boxes[#boxes + 1] = { x = xs[i], y = ys[k], w = xs[i + 1], h = ys[k + 1] }
                    area = area + xs[i + 1] * ys[k + 1]
                end
            end
            tx = j
        else
            tx = tx + 1
        end
    end
    if area > most * b.w * b.h then return nil end
    return boxes
end
function Raster:remap(key) for _ in next, NOJIT do end                                 -- 0x7B82E0
    for i = 1, #self.keys do for _ in next, NOJIT do end if self.keys[i] == key then return self.vals[i] end end
    return key
end

-- a 4-vector through a 4x4 constant matrix (rows 1-based), as the JS mv
local function mv(Mx, v) for _ in next, NOJIT do end
    local o = {}
    for i = 1, 4 do for _ in next, NOJIT do end
        local R = Mx[i]
        o[i] = r(r(r(r(R[3] * v[3]) + r(R[2] * v[2])) + r(R[4] * v[4])) + r(v[1] * R[1]))
    end
    return o
end

local function edgeSetup(x0, y0, x1, y1) for _ in next, NOJIT do end
    if y0 > y1 then x0, y0, x1, y1 = x1, y1, x0, y0 end
    local fy, dy = tr(r(y0 + 1.0)), r(y1 - y0)
    local n = tr(r((tr(r(y1 + 1.0)) - 1) - fy)) + 1
    return x0, y0, x1, y1, fy, dy, n
end
function Raster:edge1(m, X0, Y0, X1, Y1) for _ in next, NOJIT do end                    -- 0x7B81B0
    local x0, y0, x1, _, fy, dy, n = edgeSetup(X0, Y0, X1, Y1)
    if n ~= 1 then return end
    local x
    if not (dy >= K.EPS) then x = r(r(x1 + x0) * 0.5) else x = r(r(r(r(x1 - x0) / dy) * r(fy - y0)) + x0) end
    m:toggle(tr(r(x + 1.0)), fy)
end
function Raster:edgen(m, X0, Y0, X1, Y1) for _ in next, NOJIT do end                    -- 0x7B8060
    local x0, y0, x1, _, fy, dy, n = edgeSetup(X0, Y0, X1, Y1)
    local sl, x
    if not (dy >= K.EPS) then sl = 0.0; x = r(r(x1 + x0) * 0.5) else sl = r(r(x1 - x0) / dy); x = r(r(r(fy - y0) * sl) + x0) end
    for _ = 1, max(n, 0) do for _ in next, NOJIT do end m:toggle(tr(r(x + 1.0)), tr(fy)); fy = r(fy + 1.0); x = r(x + sl) end
end
local function plot(m, st, x, y) for _ in next, NOJIT do end                           -- 0x7B7F10
    if x == st[1] and y == st[2] then return end
    if abs(x - st[3]) == 1 and abs(y - st[4]) == 1 then st[1] = x; st[2] = y; return end
    m:set(st[3], st[4]); st[3] = st[1]; st[4] = st[2]; st[1] = x; st[2] = y
end

-- pass 3 0x7C6D80: path -> FILL (parity) / LINE. sh.pts(i) -> the shape's point i (u16 x, y)
function Raster:path(sh) for _ in next, NOJIT do end
    self.fill:clear(); self.line:clear()
    local Mt = self.mat
    local a, b, cc, d, tx, ty = Mt[1], Mt[2], Mt[3], Mt[4], Mt[5], Mt[6]
    local sx, sy, F, L = 2 * self.W, 2 * self.H, self.fill, self.line
    local P = sh.P
    local function tf(i) for _ in next, NOJIT do end
        local x, y = r(P[2 * i + 1] * K.K_U16), r(P[2 * i + 2] * K.K_U16)
        local X = r(r(r(y * cc) + r(x * a)) + tx)
        local Y = r(r(r(y * d) + r(x * b)) + ty)
        return r(X * sx), r(Y * sy)
    end
    local MFD, MH, MD = K.M_FD, K.M_HALF, K.M_DOUBLE
    for _, ct in ipairs(sh.contours) do for _ in next, NOJIT do end
        local first, ncurves = ct[1], ct[2]
        for ci = 0, ncurves - 1 do for _ in next, NOJIT do end
            local px, py = {}, {}
            for k = 0, 3 do for _ in next, NOJIT do end px[k + 1], py[k + 1] = tf(first + 3 * ci + k) end
            local X, Y = mv(MFD, px), mv(MFD, py)
            local dt, t = 1.0, 0.0
            local d01x, d01y = r(px[2] - px[1]), r(py[2] - py[1])
            local ax, ay = r(px[3] - px[2]), r(py[3] - py[2])
            local bx, by = r(px[4] - px[3]), r(py[4] - py[3])
            local l23 = r(sqrt(r(r(bx * bx) + r(by * by))))
            local l12 = r(sqrt(r(r(ax * ax) + r(ay * ay))))
            local l01 = r(sqrt(r(r(d01x * d01x) + r(d01y * d01y))))
            local Lr = r(r(r(l12 + l23) + l01) * c(0x9C2D70))
            if not (Lr > K.EPS) then Lr = K.EPS end
            local inv = r(1.0 / Lr)
            while inv < 1.0 do for _ in next, NOJIT do end inv = r(inv + inv); dt = r(dt * 0.5); X = mv(MH, X); Y = mv(MH, Y) end
            local lx, ly = X[4], Y[4]
            local st = { -1, -1, -1, -1 }
            local can2 = true
            local bb = self.bb2
            while t < 1.0 do for _ in next, NOJIT do end
                local nx, ny = r(X[3] + X[4]), r(Y[3] + Y[4])
                local ddx, ddy = r(nx - lx), r(ny - ly)
                local d2 = r(r(ddx * ddx) + r(ddy * ddy))
                local t2 = r(t + dt)
                if not (d2 < 1.0) or t2 > 1.0 then
                    X = mv(MH, X); Y = mv(MH, Y); dt = r(dt * 0.5); can2 = false
                else
                    local doubled = false
                    if d2 < 0.25 then
                        local dd = r(dt + dt)
                        if r(t + dd) <= 1.0 and can2 then X = mv(MD, X); Y = mv(MD, Y); dt = dd; can2 = false; doubled = true end
                    end
                    if not doubled then
                        self:edge1(F, lx, ly, nx, ny)
                        local ix, iy = tr(lx), tr(ly)
                        bb[1] = min(bb[1], ix); bb[2] = min(bb[2], iy); bb[3] = max(bb[3], ix); bb[4] = max(bb[4], iy)
                        plot(L, st, ix, iy)
                        X[3] = r(X[2] + X[3]); X[2] = r(X[2] + X[1]); X[4] = nx; lx = nx; ly = ny
                        t = t2; can2 = true
                        Y[3] = r(Y[2] + Y[3]); Y[2] = r(Y[1] + Y[2]); Y[4] = ny
                    end
                end
            end
            L:set(st[1], st[2]); L:set(st[3], st[4])          -- 0x7B7FA0
            local nxt = (ci + 1 == ncurves) and first or (first + 3 * (ci + 1))
            local qx, qy = tf(nxt)
            self:edgen(F, lx, ly, qx, qy)
            tick()
        end
    end
    F:parity()
    local W, Hh = self.W, self.H
    local function half(v) for _ in next, NOJIT do end return tr(v / 2) end
    self.bb1 = { clamp(half(self.bb2[1]), 0, W - 1), clamp(half(self.bb2[2]), 0, Hh - 1),
        clamp(half(self.bb2[3]) + 1, 0, W - 1), clamp(half(self.bb2[4]) + 1, 0, Hh - 1) }
end

-- per-texel canvas op in the game's order: each texel, then (mirror) its partner w-1-x right after (or after the row)
function Raster:ops(box, mirror, fn, afterRow) for _ in next, NOJIT do end
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    local w = self.W
    if x1 <= x0 or y1 <= y0 then return end
    self:touch(x0, y0, x1, y1)
    if mirror then self:touch(w - x1, y0, w - x0, y1) end
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        for x = x0, x1 - 1 do for _ in next, NOJIT do end fn(x, y, x); if mirror and not afterRow then fn(x, y, w - 1 - x) end end
        if mirror and afterRow then for x = x1 - 1, x0, -1 do for _ in next, NOJIT do end fn(x, y, w - 1 - x) end end
        tick()
    end
end
-- coverage count of the 2x2 mask cell of texel (x, y)
local function n4(m, x, y) for _ in next, NOJIT do end
    local S, b = m.S, m.bits
    local i = 2 * y * S + 2 * x
    return b[i] + b[i + 1] + b[i + S] + b[i + S + 1]
end
local function blendPx(cv, o, a, i, CB, CG, CR, CA) for _ in next, NOJIT do end        -- trunc(byte*i + C*a) per byte (C*a already f32)
    cv[o] = b8(r(r(cv[o] * i) + CB)); cv[o + 1] = b8(r(r(cv[o + 1] * i) + CG))
    cv[o + 2] = b8(r(r(cv[o + 2] * i) + CR)); cv[o + 3] = b8(r(r(cv[o + 3] * i) + CA))
end
-- vf+0x20 0x7B4B50: a = 64 n4 / 256 (n4 0..4): per coverage the four channels' results for every byte value
function Raster:fillAA(mask, colour, box, mirror) for _ in next, NOJIT do end
    local C = { cbyte(colour, 0), cbyte(colour, 1), cbyte(colour, 2), cbyte(colour, 3) }
    local LUT = {}
    for n = 0, 4 do for _ in next, NOJIT do end
        local a = r(r(64 * n) * K.K256)
        local i = r(1.0 - a)
        for j = 1, 4 do for _ in next, NOJIT do end
            local Ca = r(C[j] * a)
            local t = {}
            for v = 0, 255 do for _ in next, NOJIT do end t[v] = b8(r(r(v * i) + Ca)) end
            LUT[n * 4 + j] = t
        end
    end
    -- (Raster:ops unrolled, the same visit order; coverage 0 leaves every byte as it is)
    local cv, W, S, bits = self.canvas, self.W, mask.S, mask.bits
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    if x1 <= x0 or y1 <= y0 then return end
    self:touch(x0, y0, x1, y1)
    if mirror then self:touch(W - x1, y0, W - x0, y1) end
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        local m, row = 2 * y * S, 4 * y * W
        local last = row + 4 * (W - 1)
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local i = m + 2 * x
            local base = (bits[i] + bits[i + 1] + bits[i + S] + bits[i + S + 1]) * 4
            if base ~= 0 then
                local l1, l2, l3, l4 = LUT[base + 1], LUT[base + 2], LUT[base + 3], LUT[base + 4]
                local o = row + 4 * x
                cv[o] = l1[cv[o]]; cv[o + 1] = l2[cv[o + 1]]; cv[o + 2] = l3[cv[o + 2]]; cv[o + 3] = l4[cv[o + 3]]
                if mirror then
                    o = last - 4 * x
                    cv[o] = l1[cv[o]]; cv[o + 1] = l2[cv[o + 1]]; cv[o + 2] = l3[cv[o + 2]]; cv[o + 3] = l4[cv[o + 3]]
                end
            end
        end
        tick()
    end
end
function Raster:fillHard(mask, colour, box, mirror) for _ in next, NOJIT do end       -- vf+0x1C 0x7B4D80
    local b0, b1, b2, b3 = cbyte(colour, 0), cbyte(colour, 1), cbyte(colour, 2), cbyte(colour, 3)
    local cv, W, S, bits = self.canvas, self.W, mask.S, mask.bits
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    if x1 <= x0 or y1 <= y0 then return end
    self:touch(x0, y0, x1, y1)
    if mirror then self:touch(W - x1, y0, W - x0, y1) end
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        local m, row = 2 * y * S, 4 * y * W
        local last = row + 4 * (W - 1)
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local i = m + 2 * x
            if band(bits[i], bits[i + 1], bits[i + S], bits[i + S + 1]) ~= 0 then
                local o = row + 4 * x
                cv[o] = b0; cv[o + 1] = b1; cv[o + 2] = b2; cv[o + 3] = b3
            end
        end
        if mirror then
            for x = x1 - 1, x0, -1 do for _ in next, NOJIT do end
                local i = m + 2 * x
                if band(bits[i], bits[i + 1], bits[i + S], bits[i + S + 1]) ~= 0 then
                    local o = last - 4 * x
                    cv[o] = b0; cv[o + 1] = b1; cv[o + 2] = b2; cv[o + 3] = b3
                end
            end
        end
        tick()
    end
end
-- blendPx that keeps its last result: flat canvas under a flat alpha repeats the same five inputs
local function blender(cv) for _ in next, NOJIT do end
    local pa, p0, p1, p2, p3, q0, q1, q2, q3
    return function(o, a, i, CB, CG, CR, CA) for _ in next, NOJIT do end
        local c0, c1, c2, c3 = cv[o], cv[o + 1], cv[o + 2], cv[o + 3]
        if a ~= pa or c0 ~= p0 or c1 ~= p1 or c2 ~= p2 or c3 ~= p3 then
            pa, p0, p1, p2, p3 = a, c0, c1, c2, c3
            q0, q1 = b8(r(r(c0 * i) + CB)), b8(r(r(c1 * i) + CG))
            q2, q3 = b8(r(r(c2 * i) + CR)), b8(r(r(c3 * i) + CA))
        end
        cv[o] = q0; cv[o + 1] = q1; cv[o + 2] = q2; cv[o + 3] = q3
    end
end
-- (shadow, glow: alpha 0 leaves every byte as it is)
function Raster:shadow(colour, dx, dy, box, mirror) for _ in next, NOJIT do end       -- vf+0x18 0x7B4EF0
    local C1, C2, C3, C4 = cbyte(colour, 0), cbyte(colour, 1), cbyte(colour, 2), cbyte(colour, 3)
    local W, Hh, bl, blend = self.W, self.H, self.blend, blender(self.canvas)
    local pa, i, CB, CG, CR, CA
    self:ops(box, mirror, function(x, y, px) for _ in next, NOJIT do end
        local sx, sy = x + dx, y + dy
        local a = (sx >= 0 and sy >= 0 and sx < W and sy < Hh) and bl[sy * W + sx] or 0
        if a == 0 then return end
        if a ~= pa then pa, i, CB, CG, CR, CA = a, r(1.0 - a), r(C1 * a), r(C2 * a), r(C3 * a), r(C4 * a) end
        blend(4 * (y * W + px), a, i, CB, CG, CR, CA)
    end)
end
function Raster:glow(dx, dy, s1, s2, flag, colour, mask, box, mirror) for _ in next, NOJIT do end   -- vf+0x28 0x7B5100
    local fA = rshift(colour, 24)
    local Af, dd = r(fA * K.K255), r(s1 - s2)
    local k = not (abs(dd) >= K.EPS) and K.BIG or r(1.0 / r(dd * dd))
    local C1, C2, C3 = cbyte(colour, 0), cbyte(colour, 1), cbyte(colour, 2)
    local W, Hh, dd2, bl, blend = self.W, self.H, r(dd * dd), self.blend, blender(self.canvas)
    local S, bits = mask.S, mask.bits
    local pv, a, i, CB, CG, CR, CA
    self:ops(box, mirror, function(x, y, px) for _ in next, NOJIT do end
        local mi = 2 * y * S + 2 * x
        if band(bits[mi], bits[mi + 1], bits[mi + S], bits[mi + S + 1]) == 0 then return end
        local sx, sy = x + dx, y + dy
        local v = (sx >= 0 and sy >= 0 and sx < W and sy < Hh) and bl[sy * W + sx] or 0
        if v ~= pv then
            pv = v
            local e = r(v - s1)
            local T = r(r(r(abs(e) * e) + dd2) * k)
            T = T > 0 and T or 0; T = 1.0 < T and 1.0 or T
            if flag then T = r(1.0 - T) end
            a = r(T * Af)
            i, CB, CG, CR, CA = r(1.0 - a), r(C1 * a), r(C2 * a), r(C3 * a), r(a * fA)
        end
        if a == 0 then return end
        blend(4 * (y * W + px), a, i, CB, CG, CR, CA)
    end)
end
function Raster:gradient(mask, g, box, mirror) for _ in next, NOJIT do end            -- vf+0x24 0x7C5E50 (g: 1-based copy of the 10 fields)
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    local fw, fh = x1 - x0, y1 - y0
    local al, q = r(360.0 - g[1]), 0
    if al < 90.0 then q = 0
    elseif al < 180.0 then al = r(180.0 - al); q = 1
    elseif al < 270.0 then al = r(al - 180.0); q = 2
    else al = r(360.0 - al); q = 3 end
    local th = r(al * K.DEG); local thp = r(th + K.HALF_PI); local cs = fsin(thp)
    local caseB = false
    if abs(cs) >= K.EPS then caseB = r(fsin(th) * r(fw / cs)) <= fh end
    local P, V
    if caseB then
        local e = r(r(fh - r(fsin(th) * r(fw / fsin(thp)))) * 0.5); local e2 = r(e + e)
        local T = { { { x0, r(y0 + e) }, { fw, r(fh - e2) } }, { { x1, r(y0 + e) }, { -fw, r(fh - e2) } },
            { { x1, r(y1 - e) }, { -fw, r(e2 - fh) } }, { { x0, r(y1 - e) }, { fw, r(e2 - fh) } } }
        P, V = T[q + 1][1], T[q + 1][2]
    else
        local dd = r(r(fw - r(r(fsin(thp) * fh) / fsin(th))) * 0.5); local d2 = r(dd + dd)
        local T = { { { r(x0 + dd), y0 }, { r(fw - d2), fh } }, { { r(x1 - dd), y0 }, { r(d2 - fw), fh } },
            { { r(x1 - dd), y1 }, { r(d2 - fw), -fh } }, { { r(x0 + dd), y1 }, { r(fw - d2), -fh } } }
        P, V = T[q + 1][1], T[q + 1][2]
    end
    local px, py = r(r(fw * g[9]) + P[1]), r(r(fh * g[10]) + P[2])
    local vx, vy = V[1], V[2]
    local ln = r(sqrt(r(r(vy * vy) + r(vx * vx))))
    local nx, ny
    if ln == 0.0 then nx, ny = 1.0, 0.0 else local rr = r(1.0 / ln); nx = r(rr * vx); ny = r(vy * rr) end
    local iL = r(1.0 / r(sqrt(r(r(vx * vx) + r(vy * vy)))))
    local k1, k2 = r(1.0 / r(g[6] - g[5])), r(1.0 / r(g[8] - g[7]))
    local c1, c2 = g[3], g[4]
    local dx0 = r(x0 - px)
    local cols = {}
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        local u = r(r(r(dx0 * nx) + r(r(y - py) * ny)) * iL)
        local t1 = r(r(u - g[5]) * k1); local s1 = t1 <= 0 and 0.0 or (1.0 < t1 and 1.0 or t1)
        local t2 = r(r(u - g[7]) * k2); local s2 = t2 <= 0 and 0.0 or (1.0 < t2 and 1.0 or t2)
        local o1 = r(1.0 - s1)
        local v = {}
        for j = 0, 2 do for _ in next, NOJIT do end v[j] = r(r(cbyte(c1, j) * o1) + r(cbyte(c2, j) * s1)) end
        v[3] = r(r(r(1.0 - s2) * cbyte(c1, 3)) + r(cbyte(c2, 3) * s2))
        local kk1, kk2 = r(r(nx * k1) * iL), r(r(nx * k2) * iL)
        local stp = {}
        for j = 0, 2 do for _ in next, NOJIT do end stp[j] = r((cbyte(c2, j) - cbyte(c1, j)) * kk1) end
        stp[3] = r((cbyte(c2, 3) - cbyte(c1, 3)) * kk2)
        local lo, hi = {}, {}
        for j = 0, 3 do for _ in next, NOJIT do end lo[j] = min(cbyte(c1, j), cbyte(c2, j)); hi[j] = max(cbyte(c1, j), cbyte(c2, j)) end
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local o = 4 * ((y - y0) * fw + (x - x0))
            for _, j in ipairs({ 2, 1, 0, 3 }) do for _ in next, NOJIT do end
                local vv = v[j] <= lo[j] and lo[j] or v[j]
                vv = hi[j] < vv and hi[j] or vv
                cols[o + j] = tr(vv)
            end
            for j = 0, 3 do for _ in next, NOJIT do end v[j] = r(v[j] + stp[j]) end
        end
        tick()
    end
    local cv, W = self.canvas, self.W
    self:ops(box, mirror, function(x, y, pxx) for _ in next, NOJIT do end
        local o = 4 * ((y - y0) * fw + (x - x0))
        local A = cols[o + 3]
        local a = r(r(r(64 * n4(mask, x, y)) * A) * K.K65280)
        local i = r(1.0 - a)
        blendPx(cv, 4 * (y * W + pxx), a, i, r(cols[o] * a), r(cols[o + 1] * a), r(cols[o + 2] * a), r(A * a))
    end)
end
-- the blend buffer's written rectangle (ws.bd = {x0, y0, x1, y1}, exclusive ends): pass 2's clear zeroes only that
function Raster:dirtyBlend(x0, y0, x1, y1) for _ in next, NOJIT do end
    local d = self.ws.bd
    if not d then self.ws.bd = { x0, y0, x1, y1 }; return end
    d[1] = min(d[1], x0); d[2] = min(d[2], y0); d[3] = max(d[3], x1); d[4] = max(d[4], y1)
end
function Raster:clearBlend() for _ in next, NOJIT do end
    local d = self.ws.bd
    if not d then return end
    local W, bl = self.W, self.blend
    for y = max(d[2], 0), min(d[4], self.H) - 1 do for _ in next, NOJIT do end
        for i = y * W + max(d[1], 0), y * W + min(d[3], W) - 1 do for _ in next, NOJIT do end bl[i] = 0 end
        tick()
    end
    self.ws.bd = nil
end
function Raster:coverToBlend(box) for _ in next, NOJIT do end                          -- pass 4 0x7B6960 (1.0 / 0)
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    if x1 > x0 and y1 > y0 then self:dirtyBlend(x0, y0, x1, y1) end
    local W, bl, F = self.W, self.blend, self.fill
    local S, b = F.S, F.bits
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local i = 2 * y * S + 2 * x
            bl[y * W + x] = bor(b[i], b[i + 1], b[i + S], b[i + S + 1]) ~= 0 and 1.0 or 0
        end
        tick()
    end
end
function Raster:blur(s, box) for _ in next, NOJIT do end                               -- 0x7B6A40
    local q
    if s >= 2.5 then q = r(r(s * c(0x9F14A0)) - c(0x9F149C))
    else q = r(c(0x9F1490) - r(r(sqrt(r(1.0 - r(s * c(0x9F1498))))) * c(0x9F1494))) end
    local q2 = r(q * q); local q3 = r(q2 * q); local A = r(q * c(0x9F148C))
    local b1 = r(r(r(c(0x9F1488) * q3) + r(q2 * c(0x9F1484))) + A)
    local z = r(q * 0.0)
    local b2 = r(r(r(q2 * c(0x9F1480)) - r(q3 * c(0x9F1488))) + z)
    local b3c = r(q3 * c(0x9F147C))
    local b3 = r(r(r(q2 * 0.0) + b3c) + z)
    local inv = r(1.0 / r(r(r(r(q2 * c(0x9F1478)) + b3c) + A) + c(0x9F1474)))
    local B = r(1.0 - r(r(r(b3 + b2) + b1) * inv))
    local W, Hh, buf = self.W, self.H, self.blend
    local x0, x1, y0, y1 = max(box[1], 4), min(box[3], W - 4), max(box[2], 4), min(box[4], Hh - 4)
    local function exact(Y1, Y2, Y3, v, A_) for _ in next, NOJIT do end
        local S
        if A_ then S = r(r(r(Y3 * b3) + r(Y2 * b2)) + r(Y1 * b1)) else S = r(r(r(Y3 * b3) + r(Y1 * b1)) + r(Y2 * b2)) end
        return r(r(S * inv) + r(B * v))
    end
    -- the same, with U.f32's split written out (binary32 for zero and normals; a tiny result is redone exactly) and the
    -- last result kept: empty and saturated stretches feed the same four values again and again
    local m1, m2, m3, mv_, mA, mo
    local function step(Y1, Y2, Y3, v, A_) for _ in next, NOJIT do end
        if Y1 == m1 and Y2 == m2 and Y3 == m3 and v == mv_ and A_ == mA then return mo end
        local p, q, t, c
        t = Y3 * b3; c = t * 536870913; p = c - (c - t)
        if A_ then
            t = Y2 * b2; c = t * 536870913; q = c - (c - t)
            t = p + q; c = t * 536870913; p = c - (c - t)
            t = Y1 * b1
        else
            t = Y1 * b1; c = t * 536870913; q = c - (c - t)
            t = p + q; c = t * 536870913; p = c - (c - t)
            t = Y2 * b2
        end
        c = t * 536870913; q = c - (c - t)
        t = p + q; c = t * 536870913; p = c - (c - t)
        t = p * inv; c = t * 536870913; p = c - (c - t)
        t = B * v; c = t * 536870913; q = c - (c - t)
        t = p + q; c = t * 536870913; p = c - (c - t)
        if p < 1e-25 and p > -1e-25 then p = exact(Y1, Y2, Y3, v, A_) end
        m1, m2, m3, mv_, mA, mo = Y1, Y2, Y3, v, A_, p
        return p
    end
    local n = x1 - x0
    if x0 < x1 and y0 < y1 then self:dirtyBlend(x0, y0, x1, y1) end
    if y0 < y1 and n > 0 then
        local nb = n >= 4 and 4 * floor(n / 4) or 0
        for y = y0, y1 - 1 do for _ in next, NOJIT do end
            local row = y * W
            local Y1, Y2, Y3 = buf[row + x0 - 1], buf[row + x0 - 2], buf[row + x0 - 3]
            for k = 0, n - 1 do for _ in next, NOJIT do end
                local o = step(Y1, Y2, Y3, buf[row + x0 + k], k >= nb or k % 4 == 0)
                buf[row + x0 + k] = o; Y3 = Y2; Y2 = Y1; Y1 = o
            end
            Y1, Y2, Y3 = buf[row + x1], buf[row + x1 + 1], buf[row + x1 + 2]
            for k = 0, n - 1 do for _ in next, NOJIT do end
                local o = step(Y1, Y2, Y3, buf[row + x1 - 1 - k], k >= nb or k % 4 == 0)
                buf[row + x1 - 1 - k] = o; Y3 = Y2; Y2 = Y1; Y1 = o
            end
            tick()
        end
    end
    if x0 < x1 and y0 < y1 then
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local Y1, Y2, Y3 = buf[(y0 - 1) * W + x], buf[(y0 - 2) * W + x], buf[(y0 - 3) * W + x]
            for y = y0, y1 - 1 do for _ in next, NOJIT do end local o = step(Y1, Y2, Y3, buf[y * W + x], true); buf[y * W + x] = o; Y3 = Y2; Y2 = Y1; Y1 = o end
            Y1, Y2, Y3 = buf[y1 * W + x], buf[(y1 + 1) * W + x], buf[(y1 + 2) * W + x]
            for y = y1 - 1, y0, -1 do for _ in next, NOJIT do end local o = step(Y1, Y2, Y3, buf[y * W + x], true); buf[y * W + x] = o; Y3 = Y2; Y2 = Y1; Y1 = o end
            tick()
        end
    end
end
-- pass 9 0x7B71A0: the box's texels start at 0 (on a LINE cell) or (H << 16 | W), every other texel's start is the
-- bit pattern of its float (only those next to the box are read). dd = the int32 dx*dx + dy*dy of each.
function Raster:distance(box) for _ in next, NOJIT do end
    local x0, y0, x1, y1 = box[1], box[2], box[3], box[4]
    if not (y0 < y1 and x0 < x1) then return end
    local W, Hh, bl, L = self.W, self.H, self.blend, self.line
    local S, lb = L.S, L.bits
    local ws = self.ws
    local dx, dy, dd = ws.dx, ws.dy, ws.dd
    if not dx then dx, dy, dd = {}, {}, {}; ws.dx, ws.dy, ws.dd = dx, dy, dd end
    local far = bor(lshift(band(Hh, 0xFFFF), 16), band(W, 0xFFFF))
    local fx, fy = s16(far), s16(rshift(far, 16))
    local fd = tobit(fx * fx + fy * fy)
    local function outside(i) for _ in next, NOJIT do end
        local b = U.f32Bits(bl[i])
        local a, c = s16(b), s16(rshift(b, 16))
        dx[i], dy[i], dd[i] = a, c, tobit(a * a + c * c)
    end
    for x = x0, x1 - 1 do for _ in next, NOJIT do end
        if y0 > 0 then outside((y0 - 1) * W + x) end
        if y1 < Hh then outside(y1 * W + x) end
    end
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        if x0 > 0 then outside(y * W + x0 - 1) end
        if x1 < W then outside(y * W + x1) end
        local m = 2 * y * S + 2 * x0
        for i = y * W + x0, y * W + x1 - 1 do for _ in next, NOJIT do end
            if bor(lb[m], lb[m + 1], lb[m + S], lb[m + S + 1]) ~= 0 then dx[i], dy[i], dd[i] = 0, 0, 0
            else dx[i], dy[i], dd[i] = fx, fy, fd end
            m = m + 2
        end
        tick()
    end
    -- candidate (cx, cy) for texel i, from a neighbour: kept when its int32 square is less
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        local row = y * W
        for x = x0, x1 - 1 do for _ in next, NOJIT do end
            local i = row + x
            local bd = dd[i]
            if y > 0 then
                local j = i - W
                local cx, cy = dx[j], dy[j] + 1
                if cy == 32768 then cy = -32768 end
                local d = cx * cx + cy * cy
                if d >= 2147483648 then d = d - 4294967296 end
                if d < bd then bd = d; dx[i], dy[i], dd[i] = cx, cy, d end
            end
            if x > 0 then
                local j = i - 1
                local cx, cy = dx[j] + 1, dy[j]
                if cx == 32768 then cx = -32768 end
                local d = cx * cx + cy * cy
                if d >= 2147483648 then d = d - 4294967296 end
                if d < bd then dx[i], dy[i], dd[i] = cx, cy, d end
            end
        end
        for i = row + x1 - 2, row + x0, -1 do for _ in next, NOJIT do end
            local j = i + 1
            local cx, cy = dx[j] - 1, dy[j]
            if cx == -32769 then cx = 32767 end
            local d = cx * cx + cy * cy
            if d >= 2147483648 then d = d - 4294967296 end
            if d < dd[i] then dx[i], dy[i], dd[i] = cx, cy, d end
        end
        tick()
    end
    for y = y1 - 1, y0, -1 do for _ in next, NOJIT do end
        local row = y * W
        for x = x1 - 1, x0, -1 do for _ in next, NOJIT do end
            local i = row + x
            local bd = dd[i]
            if y < Hh - 1 then
                local j = i + W
                local cx, cy = dx[j], dy[j] - 1
                if cy == -32769 then cy = 32767 end
                local d = cx * cx + cy * cy
                if d >= 2147483648 then d = d - 4294967296 end
                if d < bd then bd = d; dx[i], dy[i], dd[i] = cx, cy, d end
            end
            if x < W - 1 then
                local j = i + 1
                local cx, cy = dx[j] - 1, dy[j]
                if cx == -32769 then cx = 32767 end
                local d = cx * cx + cy * cy
                if d >= 2147483648 then d = d - 4294967296 end
                if d < bd then dx[i], dy[i], dd[i] = cx, cy, d end
            end
        end
        for i = row + x0 + 1, row + x1 - 1 do for _ in next, NOJIT do end
            local j = i - 1
            local cx, cy = dx[j] + 1, dy[j]
            if cx == 32768 then cx = -32768 end
            local d = cx * cx + cy * cy
            if d >= 2147483648 then d = d - 4294967296 end
            if d < dd[i] then dx[i], dy[i], dd[i] = cx, cy, d end
        end
        tick()
    end
    self:dirtyBlend(x0, y0, x1, y1)
    local last, root
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        for i = y * W + x0, y * W + x1 - 1 do for _ in next, NOJIT do end
            local v = dd[i]
            if v ~= last then
                last = v
                if v < 0 then root = 0 / 0 else root = r(sqrt(v)) end
            end
            bl[i] = root
        end
        tick()
    end
end
local function kernel(rad) for _ in next, NOJIT do end                                 -- 0x7B64D0
    local R2, n, h = r(r(rad * rad) * 0.25), tr(rad), r(r(1.0 - rad) * 0.5)
    local pts, mnx, mny, mxx, mxy = {}, 0x7F, 0x7F, -1, -1
    local function ceil_(v) for _ in next, NOJIT do end local cv = tr(v); return cv < v and cv + 1 or cv end
    local function s8(v) for _ in next, NOJIT do end return arshift(lshift(band(v, 0xFF), 24), 24) end
    for i = 0, n - 1 do for _ in next, NOJIT do end
        local fx = r(i + h); local fx2 = r(fx * fx)
        for j = 0, n - 1 do for _ in next, NOJIT do end
            local fy = r(j + h)
            if r(r(fy * fy) + fx2) <= R2 then
                local kx, ky = s8(ceil_(fx)), s8(ceil_(fy))
                pts[#pts + 1] = { kx, ky }
                mnx = min(mnx, kx); mny = min(mny, ky); mxx = max(mxx, kx); mxy = max(mxy, ky)
            end
        end
    end
    return { pts, mnx, mny, mxx, mxy }
end
function Raster:dilate(Kr, box) for _ in next, NOJIT do end                            -- pass 13 tail 0x7B41D0
    local pts, mnx, mny, mxx, mxy = Kr[1], Kr[2], Kr[3], Kr[4], Kr[5]
    local st, ln, fl = self.stroke, self.line, self.fill
    local S = st.S
    local x0, y0 = max(box[1], 1 - mnx), max(box[2], 1 - mny)
    local x1, y1 = min(box[3], st.w - mxx - 1), min(box[4], st.h - mxy - 1)
    local mn, size = min(mnx, mny), max(mxx, mxy) - min(mnx, mny) + 1
    if y0 >= y1 then return end
    local sb, lb, fb = st.bits, ln.bits, fl.bits
    -- the rows this can write (the clear's dirty set)
    for y = y0 + min(mn, 0) - 2, y1 + max(mxx, mxy, 0) + 2 do for _ in next, NOJIT do end if y >= 0 and y < st.h then st:mark(y, 0) end end
    if size <= 32 then
        local xe = (rshift(x1, 5) + 1) * 32
        local uniq, seen = {}, {}
        for _, p in ipairs(pts) do for _ in next, NOJIT do end
            local kx_ = clamp(p[1] - mn, 0, size - 1) + mn
            local ky_ = clamp(p[2] - mn, 0, size - 1) + mn
            local key = kx_ .. "," .. ky_
            if not seen[key] then seen[key] = true; uniq[#uniq + 1] = ky_ * S + kx_ end
        end
        for y = y0, y1 - 1 do for _ in next, NOJIT do end
            for x = x0, xe - 1 do for _ in next, NOJIT do end
                local lin = y * S + x
                if lb[lin] ~= 0 then for _, o in ipairs(uniq) do for _ in next, NOJIT do end sb[lin + o] = 1 end end
            end
            tick()
        end
        for y = y0, y1 - 1 do for _ in next, NOJIT do end
            local a, b = y * S + rshift(x0, 5) * 32, y * S + (rshift(x1, 5) + 1) * 32
            for i = a, b - 1 do for _ in next, NOJIT do end sb[i] = band(sb[i], fb[i]) end
            tick()
        end
    else
        for y = y0, y1 - 1 do for _ in next, NOJIT do end
            local xe = (rshift(x1, 5) + 1) * 32
            for x = x0, xe - 1 do for _ in next, NOJIT do end
                if lb[y * S + x] ~= 0 then
                    for _, p in ipairs(pts) do for _ in next, NOJIT do end
                        local dxp, dyp = x + p[1], y + p[2]
                        if fb[dyp * S + dxp] ~= 0 and dxp < st.w and dyp >= 0 and dyp < st.h then sb[dyp * S + max(dxp, 0)] = 1 end
                    end
                end
            end
            tick()
        end
    end
end

-- one shape, passes 1..14 (gates 0x7B8470)
function Raster:shape(sh) for _ in next, NOJIT do end
    local p31, W, Hh, fW = self.param6, self.W, self.H, self.W
    for p = 1, 14 do for _ in next, NOJIT do end
        local ok
        if p >= 4 and p <= 6 then ok = not p31 and sh.s09 ~= nil
        elseif p == 7 then ok = p31 or sh.c07 ~= nil
        elseif p == 8 then ok = not p31 and sh.s0C ~= nil
        elseif p == 9 or p == 10 then ok = not p31 and (sh.s0A ~= nil or sh.s0B ~= nil)
        elseif p == 11 then ok = not p31 and sh.s0A ~= nil
        elseif p == 12 then ok = not p31 and sh.s0B ~= nil
        elseif p == 13 or p == 14 then ok = not p31 and sh.s08 ~= nil
        else ok = true end
        if ok then
            if p == 2 then
                if not p31 then self:clearBlend() end
                self.bb2 = { 0xFFFF, 0xFFFF, 0, 0 }; self.bb1 = { 0xFFFF, 0xFFFF, 0, 0 }
            elseif p == 3 then self:path(sh)
            elseif p == 4 then self:coverToBlend(self.bb1)
            elseif p == 5 then
                local s = r(fW * sh.s09[4]); local n = 3 * tr(s); local b = self.bb1
                self.ebox = { clamp(b[1] - n, 0, W - 1), clamp(b[2] - n, 0, Hh - 1), clamp(b[3] + n, 0, W - 1), clamp(b[4] + n, 0, Hh - 1) }
                if s ~= 0.0 then self:blur(s, self.ebox) end
            elseif p == 6 then
                local col = self:remap(sh.s09[1])
                local dx, dy = tr(r(fW * sh.s09[2])), tr(r(fW * sh.s09[3]))
                local e = self.ebox
                self:shadow(col, dx, dy, { clamp(e[1] - dx, 0, W - 1), clamp(e[2] - dy, 0, Hh - 1), clamp(e[3] - dx, 0, W - 1),
                    clamp(e[4] - dy, 0, Hh - 1) }, self.mirror)
            elseif p == 7 then
                local col = p31 and self.colour or self:remap(sh.c07)
                if sh.s08 == nil and not p31 then self:fillAA(self.fill, col, self.bb1, self.mirror)
                else self:fillHard(self.fill, col, self.bb1, self.mirror) end
            elseif p == 8 then
                local g = {}
                for i = 1, 10 do for _ in next, NOJIT do end g[i] = sh.s0C[i] end
                g[3] = self:remap(g[3]); g[4] = self:remap(g[4])
                self:gradient(self.fill, g, self.bb1, self.mirror)
            elseif p == 9 then
                local b = self.bb1
                self.ebox = { clamp(b[1] - 9, 0, W - 1), clamp(b[2] - 9, 0, Hh - 1), clamp(b[3] + 9, 0, W - 1), clamp(b[4] + 9, 0, Hh - 1) }
                self:distance(self.ebox)
            elseif p == 10 then self:blur(3.0, self.ebox)
            elseif p == 11 then
                local a = sh.s0A
                local s1 = r(fW * a[3])
                self:glow(0, 0, s1, r(s1 * a[4]), a[2] ~= 0, self:remap(a[1]), self.fill, self.bb1, self.mirror)
            elseif p == 12 then
                local a = sh.s0B
                local s1 = r(fW * a[4])
                self:glow(tr(r(fW * a[2])), tr(r(fW * a[3])), s1, r(s1 * a[5]), true, self:remap(a[1]), self.fill, self.bb1, self.mirror)
            elseif p == 13 then
                local rad = r(r(fW * sh.s08[2]) * 4.0); self.srad = rad
                local n, b = tr(rad) + 1, self.bb2
                local box = { clamp(b[1] - n, 0, 2 * W - 1), clamp(b[2] - n, 0, 2 * Hh - 1), clamp(b[3] + n, 0, 2 * W - 1), clamp(b[4] + n, 0, 2 * Hh - 1) }
                local Kr = kernel(rad)
                self.stroke:clear()
                self:dilate(Kr, box)
            elseif p == 14 then
                local n, b = tr(self.srad) + 1, self.bb1
                self:fillAA(self.stroke, self:remap(sh.s08[1]), { clamp(b[1] - n, 0, W - 1), clamp(b[2] - n, 0, Hh - 1),
                    clamp(b[3] + n, 0, W - 1), clamp(b[4] + n, 0, Hh - 1) }, self.mirror)
            end
        end
    end
end

-- ---------------------------------------------------------------- layer setup helpers
local function hsvFromRgb(rv, gv, bv) for _ in next, NOJIT do end                      -- 0x46E440
    local mx = rv > gv and rv or gv; mx = mx > bv and mx or bv
    local mn = rv < gv and rv or gv; mn = mn < bv and mn or bv
    local d, v = r(mx - mn), mx
    local s = mx > 0 and r(d / mx) or 0.0
    if not (d > 0) then return 0.0, s, v end
    local h
    if rv == mx then h = r(r(r(gv - bv) / d) * c(0x9C6B98)); if h < 0 then h = r(h + 1.0) end
    elseif gv == mx then h = r(r(r(r(bv - rv) / d) + 2.0) * c(0x9C6B98))
    else h = r(r(r(r(rv - gv) / d) + 4.0) * c(0x9C6B98)) end
    return h, s, v
end
local function rgbFromHsv(h, s, v, kr, kg, kb) for _ in next, NOJIT do end             -- 0x46E580
    local x = r(h * 6.0); local i = tr(x); local f = r(x - i)
    local p = r(r(1.0 - s) * v); local q = r(r(1.0 - r(s * f)) * v); local t = r(r(1.0 - r(r(1.0 - f) * s)) * v)
    if not (i >= 0 and i <= 5) then return kr, kg, kb end
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
    return v, p, q
end
local function layerTransform(d40, d44) for _ in next, NOJIT do end                    -- 0x7B0DE0 on record +0x24 / +0x28
    local x, y = s16(d40), s16(rshift(d40, 16))
    local a, b = band(d44, 0xFF), band(rshift(d44, 8), 0xFF)
    local sxb, syb = band(rshift(d44, 16), 0xFF), band(rshift(d44, 24), 0xFF)
    local SX, SY = r(band(sxb + 0x10, 0xFF) * c(0x9EF09C)), r(band(syb + 0x10, 0xFF) * c(0x9EF09C))
    local t1 = r(a * K.ANG_K); local t2 = r(t1 - r(b * K.ANG_K))
    return { r(fsin(r(t2 + K.HALF_PI)) * SX), r(fsin(t2) * SY), r(r(fsin(t1) * SX) * -1.0),
        r(fsin(r(t1 + K.HALF_PI)) * SY), r(x * c(0x9EF098)), r(y * c(0x9EF098)) }
end
local function matMul(T, Fm) for _ in next, NOJIT do end                               -- 0x7AE420
    return { r(r(Fm[2] * T[3]) + r(T[1] * Fm[1])), r(r(T[4] * Fm[2]) + r(T[2] * Fm[1])),
        r(r(T[3] * Fm[4]) + r(T[1] * Fm[3])), r(r(T[4] * Fm[4]) + r(T[2] * Fm[3])),
        r(r(r(T[3] * Fm[6]) + r(T[1] * Fm[5])) + T[5]), r(r(r(T[4] * Fm[6]) + r(T[2] * Fm[5])) + T[6]) }
end

-- ---------------------------------------------------------------- the library
-- lib.dat -> {consts, fit_table, dat, base, node(name)}; a vinyl's node is decoded and a shape's points are read
-- from the payload when first used
function M.library(dat) for _ in next, NOJIT do end
    local head, base = U.head(dat)
    local lib = { consts = head.consts, fit_table = head.fit_table, dat = dat, base = base }
    local nodes, index, whole = {}, head.index, head.vinyls
    function lib:node(name) for _ in next, NOJIT do end
        if whole then return U.key(whole, name) end         -- (an older lib.dat: every node in the head)
        local n = nodes[name]
        if n then return n end
        local e = U.key(index, name)
        if not e then return nil end
        n = json.decode(string.sub(dat, base + e[1] + 1, base + e[1] + e[2]), true)
        nodes[name] = n
        return n
    end
    return lib
end
local function shapePoints(lib, sh) for _ in next, NOJIT do end
    if sh.P then return sh.P end
    local P, dat, p = {}, lib.dat, lib.base + sh.at
    for i = 1, sh.n do for _ in next, NOJIT do end
        local a, b = byte(dat, p + 1, p + 2)
        P[i] = a + b * 256
        p = p + 2
        if i % 1024 == 0 then tick() end
    end
    sh.P = P
    return P
end

-- ---------------------------------------------------------------- the compositor (one per car)
-- ride = {slot5d, slot5e, slot5f, layers = {{part, colours = {{part|nil, byteA, byteB} x4}, d40, d44}}, mirror,
-- b7f9, b7fa, b7fb}; carMeta = vinyl/<car>.json; lib = M.library(lib.dat)
local Compositor = {}
Compositor.__index = Compositor
M.Compositor = Compositor
local serial = 0
function Compositor.new(lib, carMeta) for _ in next, NOJIT do end
    K = lib.consts
    serial = serial + 1
    local self = setmetatable({ lib = lib, car = carMeta, vparts = {}, cparts = {}, id = serial }, Compositor)
    for _, v in ipairs(carMeta.vinyls) do for _ in next, NOJIT do end self.vparts[v.part] = v end
    for _, v in ipairs(carMeta.colours) do for _ in next, NOJIT do end self.cparts[v.part] = v end
    return self
end

-- the big tables, made once per size and shared by every Compositor (one job runs at a time)
local WS, BUFS = {}, {}
-- the big buffers let go (canvas, LOWER, masks, blend: millions of table slots; the GC scans each table in one go,
-- so kept alive they cost a lump of CPU every collection cycle). The next run builds them again.
function M.release() for _ in next, NOJIT do end WS, BUFS = {}, {} end
-- the masks and blend buffer for w x h
function Compositor:workspace(w, h) for _ in next, NOJIT do end
    local key = w .. "x" .. h
    local ws = WS[key]
    if not ws then
        ws = { w = w, h = h, fill = Mask.new(2 * w, 2 * h), line = Mask.new(2 * w, 2 * h), stroke = Mask.new(2 * w, 2 * h), blend = {} }
        WS[key] = ws
    end
    -- (exactly h * S slots, the last read is bits[h * S - 1]: a tail past 2^22 would double the table's array to 2^23)
    for _, m in ipairs({ ws.fill, ws.line, ws.stroke }) do for _ in next, NOJIT do end make(m, m.bits, m.h * m.S) end
    make(ws, ws.blend, w * h)
    return ws
end
-- a canvas buffer: px; tiles = written since it last matched `base`; used = may be non-zero; rows = tile rows changed
-- since the PNG writer last read them (png = its band cache)
local function bufOf(name, w, h) for _ in next, NOJIT do end
    local key = name .. w .. "x" .. h
    local b = BUFS[key]
    if b then return b end
    local tw, th = rshift(w + 31, 5), rshift(h + 31, 5)
    b = { px = {}, w = w, h = h, tw = tw, used = {}, tiles = {}, rows = {}, png = {}, chg = {} }
    for k = 0, tw * th - 1 do for _ in next, NOJIT do end b.used[k] = true end          -- (nothing there yet: the first restore writes it all)
    BUFS[key] = b
    return b
end
-- b = src's pixels (src nil: zeros), named `base`; only the tiles that can differ are written
local function restore(b, src, base) for _ in next, NOJIT do end
    local set = b.tiles
    if b.base ~= base then
        if src then for k in pairs(src.used) do for _ in next, NOJIT do end b.used[k] = true end end
        set = b.used
    end
    b.base = nil                                            -- (cut off here: the next restore redoes every used tile)
    local px, from, w, h, tw, chg = b.px, src and src.px, b.w, b.h, b.tw, b.chg
    for k in pairs(set) do for _ in next, NOJIT do end
        chg[k] = SER
        local ty = floor(k / tw)
        local x0 = (k - ty * tw) * 32
        local n = (min(w, x0 + 32) - x0) * 4
        b.rows[ty] = true
        for y = ty * 32, min(h, ty * 32 + 32) - 1 do for _ in next, NOJIT do end
            local i0 = (y * w + x0) * 4
            if from then for i = i0, i0 + n - 1 do for _ in next, NOJIT do end px[i] = from[i] end
            else for i = i0, i0 + n - 1 do for _ in next, NOJIT do end px[i] = 0 end end
        end
        tick()
    end
    local used = {}
    if src then for k in pairs(src.used) do for _ in next, NOJIT do end used[k] = true end end
    b.used, b.tiles, b.base = used, {}, base
end

local function has(v) for _ in next, NOJIT do end return v ~= nil end
-- 0x7D09D0(tex, w, h, ride, layer, param6 = 0, colour): returns a note on failure
function Compositor:setup(R, ride, layer) for _ in next, NOJIT do end
    local part, lay = ride.slot5f, nil
    if not has(part) then
        if layer >= #ride.layers then return "no layer part" end
        lay = ride.layers[layer + 1]; part = lay.part
    end
    if not has(part) then return "no layer part" end
    local vp = self.vparts[part]
    if not vp then return "part " .. part .. " is not a vinyl of this car" end
    R.keys, R.vals = {}, {}
    for i = 1, 4 do for _ in next, NOJIT do end
        local cp = has(ride.slot5f) and nil or (lay and lay.colours[i] or nil)
        local cid = vp.color_ids[i]
        if cid and cid ~= 0 and cp and has(cp[1]) then
            local C = self.cparts[cp[1]]
            local g = C and C.rgb or { 0, 0, 0 }
            local rv, gv, bv = r(g[1] * K.K255), r(g[2] * K.K255), r(g[3] * K.K255)
            local h, s, v = hsvFromRgb(rv, gv, bv)
            local ro, go, bo = rgbFromHsv(h, r(cp[2] * K.K255), r(cp[3] * K.K255), rv, gv, bv)
            R.keys[#R.keys + 1] = swapRB(vp.color_ids[i])
            R.vals[#R.vals + 1] = u32(bor(0xFF000000, lshift(tr(r(ro * 255.0)), 16), lshift(tr(r(go * 255.0)), 8), tr(r(bo * 255.0))))
        end
    end
    R.mirror = band(rshift(ride.mirror, layer), 1) == 1
    local node = self.lib:node(vp.name)
    if not node then return "vinyl " .. vp.name .. " not in VINYLS.BIN" end
    local Fm = { 1.0, 0.0, 0.0, 1.0, 0.0, 0.0 }
    if self.lib.fit_table then
        Fm = node.fit
        if not Fm then return "vinyl " .. vp.name .. " not in the fit table 0x8003CE0D" end
    end
    local T = has(ride.slot5f) and { 1.0, 0.0, 0.0, 1.0, 0.0, 0.0 } or layerTransform(lay.d40, lay.d44)
    local ug = band(vp.upgrade_group, 0x1F)
    if ug == 0xC or ug == 0xD then
        T[1] = r(T[1] * c(0x9EEF9C)); T[3] = r(T[3] * c(0x9EEF9C)); T[2] = r(T[2] * c(0x9EF0A8)); T[4] = r(T[4] * c(0x9EF0A8))
    end
    local Mm, cx, cy = matMul(T, Fm), node.cx, node.cy
    local Xp = r(r(r(cy * T[3]) + r(cx * T[1])) + T[5])
    local Yp = r(r(r(cy * T[4]) + r(cx * T[2])) + T[6])
    R.mat = { Mm[1], Mm[2], Mm[3], Mm[4], r(T[5] + r(r(Mm[5] + cx) - Xp)), r(T[6] + r(r(Mm[6] + cy) - Yp)) }
    R.node = node; R.param6 = false; R.colour = 0
    return nil
end
function Compositor:drawLayer(R, ride, k) for _ in next, NOJIT do end
    local note = self:setup(R, ride, k)
    if note then return note end
    for _, sh in ipairs(R.node.shapes) do for _ in next, NOJIT do end
        shapePoints(self.lib, sh)
        R:shape(sh)
    end
    return nil
end
-- the LOWER cache key: the lower layers themselves (as the JS: same pixels unless the game's sum collides, TECH_DEBT 20)
local function lowerKey(ride) for _ in next, NOJIT do end
    if not has(ride.b7fa) or ride.b7fa == 0 then return nil end
    local t = {}
    for k = 1, ride.b7f9 do for _ in next, NOJIT do end
        local L = ride.layers[k]
        t[#t + 1] = tostring(L.part) .. ":" .. L.d40 .. ":" .. L.d44
        for _, cl in ipairs(L.colours) do for _ in next, NOJIT do end t[#t + 1] = tostring(cl[1]) .. "/" .. cl[2] .. "/" .. cl[3] end
    end
    t[#t + 1] = tostring(band(ride.mirror, lshift(1, ride.b7f9) - 1))
    return table.concat(t, ",")
end
-- 0x7D1320 + 0x7DBA00 loop (call inside a coroutine). Returns canvas (0-based bytes B G R A, w*h*4) or nil, and a note.
-- self.out is the canvas's buffer (for the PNG writer).
function Compositor:run(ride, w, h) for _ in next, NOJIT do end
    K = self.lib.consts
    if has(ride.slot5d) or has(ride.slot5e) then return nil, "slot 0x5D/0x5E vinyl: compositor idle (0x7D1320 -> state 0)" end
    local n = has(ride.slot5f) and 1 or #ride.layers
    if n == 0 then return nil, "no layers: not composited (state 0)" end
    local ws = self:workspace(w, h)
    local out = bufOf("canvas", w, h)
    self.out = out
    if not has(ride.b7fa) or ride.b7fa == 0 then
        restore(out, nil, "zero")                           -- state 2 / 3 fill: [0xB74D18] = 0
        local R = Raster.new(out, w, h, ws)
        for k = 0, n - 1 do for _ in next, NOJIT do end
            local note = self:drawLayer(R, ride, k)
            if note then return nil, "layer " .. k .. ": " .. note .. " (0x7D09D0 fails, compositor stops)" end
        end
        return out.px, "composited " .. n .. " layer(s)"
    end
    -- +0x7FA (editor): LOWER re-rendered unless its key matches
    local k0, key = ride.b7f9, self.id .. "|" .. lowerKey(ride)
    local lower = bufOf("lower", w, h)
    if lower.key ~= key then
        lower.key = nil                                     -- (a run cut off while filling LOWER leaves it unkeyed)
        restore(lower, nil, "zero")                         -- state 3: fill LOWER
        local RL = Raster.new(lower, w, h, ws)
        for k = 0, k0 - 1 do for _ in next, NOJIT do end
            local note = self:drawLayer(RL, ride, k)
            if note then return nil, "layer " .. k .. ": " .. note end
        end
        lower.key = key
    end
    restore(out, lower, key)                                -- state 10: 0x7B24E0 LOWER -> CANVAS
    local R = Raster.new(out, w, h, ws)
    local note = self:drawLayer(R, ride, k0)
    if note then return nil, "layer " .. k0 .. ": " .. note end
    return out.px, "editor: layers 0.." .. k0
end

-- ---------------------------------------------------------------- the FE record -> ride (0x4AE930)
-- rec: the record's layer nodes (top first: {part, x, y, a, b, sx, sy, mirror, colours = {{part, b1, b2} x 4}})
function M.rideFromRecord(rec, carMeta, editIndex, consts) for _ in next, NOJIT do end
    K = consts or K
    local n = min(#rec, carMeta.editor.max_layers)
    local ride = { layers = {}, mirror = 0, b7f9 = 0, b7fa = 0, b7fb = 0 }
    for k = 0, n - 1 do for _ in next, NOJIT do end
        local L = rec[#rec - k]                             -- ride layer k = record node count-1-k
        local d40 = u32(bor(band(L.x, 0xFFFF), lshift(band(L.y, 0xFFFF), 16)))
        local d44 = u32(bor(band(L.a, 0xFF), lshift(band(L.b, 0xFF), 8), lshift(band(L.sx, 0xFF), 16), lshift(band(L.sy, 0xFF), 24)))
        local colours = {}
        for i, cl in ipairs(L.colours) do for _ in next, NOJIT do end
            -- 0x4AEC50: byte = _ftol(255 - b * (1/14) * 255) / (255 - b * (1/9) * 255)
            local A = tr(r(c(0x9C92F0) - r(r(cl.b1 * c(0x9C5444)) * c(0x9C92F0))))
            local B = tr(r(c(0x9C92F0) - r(r(cl.b2 * c(0x9C92EC)) * c(0x9C92F0))))
            local p = cl.part
            if p == 0 then p = nil end
            colours[i] = { p, band(A, 0xFF), band(B, 0xFF) }
        end
        ride.layers[k + 1] = { part = L.part, colours = colours, d40 = d40, d44 = d44 }
        if L.mirror and L.mirror ~= 0 then ride.mirror = bor(ride.mirror, lshift(1, k)) else ride.mirror = band(ride.mirror, bit.bnot(lshift(1, k))) end
        ride.mirror = u32(ride.mirror)
    end
    if editIndex and editIndex >= 0 then                    -- 0x7B0830(count - edit - 1)
        local k = #rec - editIndex - 1
        if ride.b7fa == 0 and k >= 0 and k < n then ride.b7fa = 1; ride.b7f9 = k end
    end
    return ride
end

return M
