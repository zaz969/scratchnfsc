--@name NFSC png
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- A PNG writer for pixels the chip makes itself (the vinyl compositor's canvas, nfsc_vinyl.lua): Starfall can only make
-- a texture from an image file (material.createFromImage on a temp file). 8-bit RGBA, filter 0, one zlib stream of
-- fixed-Huffman deflate blocks whose only matches repeat the previous pixel (distance 4): the canvases are mostly empty
-- or flat colour, so the runs carry most of it. Yields as it goes (call inside a coroutine).
local band, bor, bxor, rshift, lshift = bit.band, bit.bor, bit.bxor, bit.rshift, bit.lshift
local char, concat = string.char, table.concat
local yield = coroutine.yield

local M = {}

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
        yield()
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

-- canvas: 0-based byte table, B G R A per texel (w x h); returns the PNG file as a string
function M.encode(canvas, w, h) for _ in next, NOJIT do end
    local out, ob = {}, {}
    local acc, nb = 0, 0
    local function bits(v, n) for _ in next, NOJIT do end
        acc = bor(acc, lshift(v, nb)); nb = nb + n
        while nb >= 8 do for _ in next, NOJIT do end
            ob[#ob + 1] = band(acc, 255); acc = rshift(acc, 8); nb = nb - 8
            if #ob >= 4096 then out[#out + 1] = char(unpack(ob)); ob = {} end
        end
    end
    local function lit(v) for _ in next, NOJIT do end local e = LIT[v]; bits(e[1], e[2]) end
    local a1, a2 = 1, 0                                    -- adler32 of the raw stream
    bits(1, 1); bits(1, 2)                                 -- one final block, fixed Huffman
    for y = 0, h - 1 do for _ in next, NOJIT do end
        lit(0); a2 = (a2 + a1) % 65521                     -- filter byte 0 (a1 += 0)
        local x = 0
        local row = y * w * 4
        while x < w do for _ in next, NOJIT do end
            local o = row + x * 4
            local b, g, r, a = canvas[o], canvas[o + 1], canvas[o + 2], canvas[o + 3]
            lit(r); lit(g); lit(b); lit(a)
            a1 = (a1 + r) % 65521; a2 = (a2 + a1) % 65521
            a1 = (a1 + g) % 65521; a2 = (a2 + a1) % 65521
            a1 = (a1 + b) % 65521; a2 = (a2 + a1) % 65521
            a1 = (a1 + a) % 65521; a2 = (a2 + a1) % 65521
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
                -- adler32 over the repeated bytes (n x r g b a)
                for _ = 1, n do for _ in next, NOJIT do end
                    a1 = (a1 + r) % 65521; a2 = (a2 + a1) % 65521
                    a1 = (a1 + g) % 65521; a2 = (a2 + a1) % 65521
                    a1 = (a1 + b) % 65521; a2 = (a2 + a1) % 65521
                    a1 = (a1 + a) % 65521; a2 = (a2 + a1) % 65521
                end
                while left > 0 do for _ in next, NOJIT do end
                    local L = left > 258 and 258 or left
                    if left - L > 0 and left - L < 3 then L = left - 3 end   -- (no match shorter than 3 left over)
                    local e = LEN[L]
                    lit(e[1])
                    if e[2] > 0 then bits(e[3], e[2]) end
                    bits(DIST4, 5)
                    left = left - L
                end
                x = x + n
            end
        end
        if y % 8 == 0 then yield() end
    end
    lit(256)                                               -- end of block
    if nb > 0 then ob[#ob + 1] = band(acc, 255) end
    out[#out + 1] = char(unpack(ob))
    local adler = (a2 * 65536 + a1) % 4294967296
    local z = "\120\1" .. concat(out) .. be32(adler)       -- zlib: deflate, 32 K window, no dictionary (78 01)
    yield()
    local ihdr = be32(w) .. be32(h) .. char(8, 6, 0, 0, 0)
    local idat = chunk("IDAT", z)
    yield()
    return "\137PNG\r\n\26\n" .. chunk("IHDR", ihdr) .. idat .. chunk("IEND", "")
end

return M
