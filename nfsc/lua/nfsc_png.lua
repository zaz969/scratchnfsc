--@name NFSC png
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- A PNG writer for pixels the chip makes itself (the vinyl compositor's canvas, nfsc_vinyl.lua): Starfall can only make
-- a texture from an image file (material.createFromImage on a temp file). 8-bit RGBA, filter 0, one zlib stream of
-- fixed-Huffman deflate blocks whose only matches repeat the previous pixel (distance 4): the canvases are mostly empty
-- or flat colour, so the runs carry most of it. Each band of 32 rows is its own block (closed by a sync flush) in its
-- own IDAT chunk, so a band that didn't change is reused with its CRC and Adler-32. Yields when the caller's deadline
-- passes (M.deadline; call inside a coroutine).
local band, bor, bxor, rshift, lshift = bit.band, bit.bor, bit.bxor, bit.rshift, bit.lshift
local char, concat = string.char, table.concat
local yield = coroutine.yield
local now = (timer and timer.systime) or os.clock

local M = {}

local DL = math.huge
function M.deadline(t) for _ in next, NOJIT do end DL = t or math.huge end
-- (also near the CPU quota, whatever the deadline says: the rest of the frame has spent the headroom)
local avg, quota = cpuTotalAverage, cpuMax
local function tick() for _ in next, NOJIT do end if now() >= DL or (avg and DL < math.huge and avg() > 0.88 * quota()) then yield() end end
local BAND = 32

local CRC = {}
for n = 0, 255 do for _ in next, NOJIT do end
    local c = n
    for _ = 1, 8 do for _ in next, NOJIT do end if band(c, 1) ~= 0 then c = bxor(0xEDB88320, rshift(c, 1)) else c = rshift(c, 1) end end
    CRC[n] = c
end
local function crc32(s, c) for _ in next, NOJIT do end
    c = bxor(c or 0, 0xFFFFFFFF)
    for i = 1, #s, 4096 do for _ in next, NOJIT do end
        local t = { s:byte(i, math.min(#s, i + 4095)) }
        for j = 1, #t do for _ in next, NOJIT do end c = bxor(CRC[band(bxor(c, t[j]), 0xFF)], rshift(c, 8)) end
        tick()
    end
    return bxor(c, 0xFFFFFFFF)
end
local function be32(v) for _ in next, NOJIT do end return char(band(rshift(v, 24), 255), band(rshift(v, 16), 255), band(rshift(v, 8), 255), band(v, 255)) end
local function chunk(kind, data) for _ in next, NOJIT do end return be32(#data) .. kind .. data .. be32(crc32(kind .. data) % 4294967296) end

-- fixed Huffman codes (RFC 1951 3.2.6), bit-reversed for the LSB-first stream
local function rev(v, n) for _ in next, NOJIT do end local r = 0; for _ = 1, n do for _ in next, NOJIT do end r = bor(lshift(r, 1), band(v, 1)); v = rshift(v, 1) end; return r end
local LIT = {}
for v = 0, 287 do for _ in next, NOJIT do end
    local code, n
    if v <= 143 then code, n = 0x30 + v, 8 elseif v <= 255 then code, n = 0x190 + v - 144, 9
    elseif v <= 279 then code, n = v - 256, 7 else code, n = 0xC0 + v - 280, 8 end
    LIT[v] = { rev(code, n), n }
end
-- length 3..258 -> {symbol, extra bits, extra value}
local LEN = {}
do for _ in next, NOJIT do end
    local base = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
    local extra = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
    for L = 3, 258 do for _ in next, NOJIT do end
        for k = #base, 1, -1 do for _ in next, NOJIT do end
            if L >= base[k] then LEN[L] = { 256 + k, extra[k], L - base[k] }; break end
        end
    end
end
local DIST4 = rev(3, 5)                                    -- distance code 3 = distance 4, no extra bits
-- flat code / length arrays and the whole match (length symbol + extra bits + distance) as one bit string per length
local LC, LN = {}, {}
for v = 0, 287 do for _ in next, NOJIT do end LC[v], LN[v] = LIT[v][1], LIT[v][2] end
local MB, MN = {}, {}
for L = 3, 258 do for _ in next, NOJIT do end
    local e = LEN[L]
    local v, n = LC[e[1]], LN[e[1]]
    if e[2] > 0 then v = bor(v, lshift(e[3], n)); n = n + e[2] end
    MB[L], MN[L] = bor(v, lshift(DIST4, n)), n + 5
end

-- rows y0 .. y1-1, columns x0 .. x0+w-1 of a canvas `stride` texels wide: one non-final fixed-Huffman block and an
-- empty stored block (byte aligned), as an IDAT chunk; returns the chunk and the rows' Adler-32 sums
local function encodeBand(canvas, stride, x0, w, y0, y1) for _ in next, NOJIT do end
    local out, ob, on = {}, {}, 0
    local acc, nb = 2, 3                                   -- BFINAL 0, BTYPE 01
    local a1, a2 = 1, 0                                    -- adler32 of the band's raw bytes
    local e0 = LC[0]
    local n0 = LN[0]
    for y = y0, y1 - 1 do for _ in next, NOJIT do end
        -- filter byte 0 (a1 += 0)
        acc = bor(acc, lshift(e0, nb)); nb = nb + n0
        while nb >= 8 do for _ in next, NOJIT do end on = on + 1; ob[on] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8 end
        a2 = (a2 + a1) % 65521
        local x = 0
        local row = (y * stride + x0) * 4
        while x < w do for _ in next, NOJIT do end
            local o = row + x * 4
            local b, g, r, a = canvas[o], canvas[o + 1], canvas[o + 2], canvas[o + 3]
            acc = bor(acc, lshift(LC[r], nb)); nb = nb + LN[r]
            acc = bor(acc, lshift(LC[g], nb)); nb = nb + LN[g]
            while nb >= 8 do for _ in next, NOJIT do end on = on + 1; ob[on] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8 end
            acc = bor(acc, lshift(LC[b], nb)); nb = nb + LN[b]
            acc = bor(acc, lshift(LC[a], nb)); nb = nb + LN[a]
            while nb >= 8 do for _ in next, NOJIT do end on = on + 1; ob[on] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8 end
            -- adler32 of r g b a (the sums stay far below 2^53, so one reduction each)
            a2 = (a2 + 4 * a1 + 4 * r + 3 * g + 2 * b + a) % 65521
            a1 = (a1 + r + g + b + a) % 65521
            x = x + 1
            -- the following texels equal to this one: matches of distance 4
            local n = 0
            while x + n < w do for _ in next, NOJIT do end
                local q = o + 4 * (n + 1)
                if canvas[q] ~= b or canvas[q + 1] ~= g or canvas[q + 2] ~= r or canvas[q + 3] ~= a then break end
                n = n + 1
            end
            if n > 0 then
                local left = n * 4
                -- adler32 over the repeated bytes (n x r g b a), closed form
                local S = r + g + b + a
                a2 = (a2 + 4 * n * a1 + 2 * S * n * (n - 1) + n * (4 * r + 3 * g + 2 * b + a)) % 65521
                a1 = (a1 + n * S) % 65521
                while left > 0 do for _ in next, NOJIT do end
                    local L = left > 258 and 258 or left
                    if left - L > 0 and left - L < 3 then L = left - 3 end   -- (no match shorter than 3 left over)
                    acc = bor(acc, lshift(MB[L], nb)); nb = nb + MN[L]
                    while nb >= 8 do for _ in next, NOJIT do end on = on + 1; ob[on] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8 end
                    left = left - L
                end
                x = x + n
            end
        end
        if on >= 4096 then out[#out + 1] = char(unpack(ob, 1, on)); on = 0 end
        tick()
    end
    acc = bor(acc, lshift(LC[256], nb)); nb = nb + LN[256]  -- end of block
    nb = nb + 3                                            -- an empty stored block: 000, to the byte, 00 00 FF FF
    while nb > 0 do for _ in next, NOJIT do end on = on + 1; ob[on] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8 end
    out[#out + 1] = char(unpack(ob, 1, on))
    out[#out + 1] = "\0\0\255\255"
    return chunk("IDAT", concat(out)), a1, a2
end

local ZHEAD = chunk("IDAT", "\120\1")                     -- zlib: deflate, 32 K window, no dictionary (78 01)
local IEND = chunk("IEND", "")
-- canvas: 0-based byte table, B G R A per texel (w x h); returns the PNG file as a string. cache (kept by the caller)
-- holds the bands; dirty[k] = band k (rows 32k ..) changed since the cache was filled (cleared as bands are redone)
function M.encode(canvas, w, h, cache, dirty) for _ in next, NOJIT do end
    cache = cache or {}
    local parts = { "\137PNG\r\n\26\n", chunk("IHDR", be32(w) .. be32(h) .. char(8, 6, 0, 0, 0)), ZHEAD }
    local A, B = 1, 0
    for k = 0, math.ceil(h / BAND) - 1 do for _ in next, NOJIT do end
        local y0, y1 = k * BAND, math.min(h, (k + 1) * BAND)
        local c = cache[k]
        if not c or (dirty and dirty[k]) then
            cache[k] = nil
            local data, a1, a2 = encodeBand(canvas, w, 0, w, y0, y1)
            c = { data, a1, a2, (y1 - y0) * (4 * w + 1) }
            cache[k] = c
            if dirty then dirty[k] = nil end
        end
        parts[#parts + 1] = c[1]
        -- adler32 of the two streams joined
        B = (B + c[3] + c[4] * (A - 1)) % 65521
        A = (A + c[2] - 1) % 65521
    end
    parts[#parts + 1] = chunk("IDAT", "\3\0" .. be32((B * 65536 + A) % 4294967296))   -- the final (empty) block
    parts[#parts + 1] = IEND
    return concat(parts)
end
-- the w x h texels at x0, y0 of a canvas W texels wide as a PNG of their own (a vinyl step's changed box; no cache)
function M.encodeRect(canvas, W, x0, y0, w, h) for _ in next, NOJIT do end
    local parts = { "\137PNG\r\n\26\n", chunk("IHDR", be32(w) .. be32(h) .. char(8, 6, 0, 0, 0)), ZHEAD }
    local A, B = 1, 0
    for y = y0, y0 + h - 1, BAND do for _ in next, NOJIT do end
        local y1 = math.min(y0 + h, y + BAND)
        local data, a1, a2 = encodeBand(canvas, W, x0, w, y, y1)
        parts[#parts + 1] = data
        B = (B + a2 + (y1 - y) * (4 * w + 1) * (A - 1)) % 65521
        A = (A + a1 - 1) % 65521
    end
    parts[#parts + 1] = chunk("IDAT", "\3\0" .. be32((B * 65536 + A) % 4294967296))
    parts[#parts + 1] = IEND
    return concat(parts)
end

return M
