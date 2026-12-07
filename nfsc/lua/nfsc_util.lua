--@name NFSC util
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Shared helpers for the NFSC chip modules: binary32 rounding (JS Math.fround), integer ops as JS does them
-- (Math.trunc, Math.imul, >>, >>>), float bit patterns, byte readers over Lua strings (the exported .bin files) and
-- the JSON key rule of Starfall (json.decode turns an all-digit key into a number: playbook 5.7).

local floor, frexp, ldexp, huge = math.floor, math.frexp, math.ldexp, math.huge
local band, tobit = bit.band, bit.tobit
local byte, sub, find = string.byte, string.sub, string.find

local U = {}

-- binary32 rounding: nearest, ties to even; subnormals at 2^-149; past FLT_MAX's rounding range -> inf
local F32_LIMIT = 3.4028235677973366e38
local F32_MIN_NORMAL, F32_MAX = 1.1754943508222875e-38, 3.4028234663852886e38
local SPLIT = 536870913                                    -- 2^29 + 1: Veltkamp's split of a double at 24 bits
local function f32slow(x) for _ in next, NOJIT do end
    if x == 0 or x ~= x or x == huge or x == -huge then return x end
    local m, e = frexp(x)
    local q
    if e >= -125 then q = ldexp(m, 24) else q = ldexp(x, 149) end
    local r = floor(q)
    local d = q - r
    if d > 0.5 or (d == 0.5 and r % 2 == 1) then r = r + 1 end
    local v
    if e >= -125 then v = ldexp(r, e - 24) else v = ldexp(r, -149) end
    if v >= F32_LIMIT then return huge elseif v <= -F32_LIMIT then return -huge end
    return v
end
-- the normal range by the split (one multiply, two subtracts: round to nearest, ties to even, as the slow path; checked
-- bit for bit against it by tools/test_f32.py); zero, subnormals, overflow, inf and NaN by the slow path
function U.f32(x) for _ in next, NOJIT do end
    local a = x < 0 and -x or x
    if a >= F32_MIN_NORMAL and a < F32_MAX then local c = x * SPLIT; return c - (c - x) end
    return f32slow(x)
end
U.f32slow = f32slow
function U.trunc(x) for _ in next, NOJIT do end if x >= 0 then return floor(x) end return -floor(-x) end
-- JS Math.imul: the low 32 bits of the product, signed
function U.imul(a, b) for _ in next, NOJIT do end
    local au, bu = tobit(a) % 4294967296, tobit(b) % 4294967296
    local lo = (au % 65536) * bu
    local hi = floor(au / 65536) * (bu % 65536)
    return tobit((lo + hi * 65536) % 4294967296)
end
-- JS x >>> 0
function U.u32(x) for _ in next, NOJIT do end return tobit(x) % 4294967296 end

local P2 = {}                                              -- P2[e] = 2^(e - 150) (P2[0] = 2^-149), exact doubles
P2[0] = ldexp(1, -149)
for e = 1, 254 do for _ in next, NOJIT do end P2[e] = ldexp(1, e - 150) end
-- a binary32 from its bit pattern (unsigned 32-bit number)
local bitsOf, bitsN = {}, 0                                 -- bits -> value, kept (cleared when it grows past 60k)
local bitsSlow
function U.bitsF32(u) for _ in next, NOJIT do end
    local v = bitsOf[u]
    if v ~= nil and v == v then return v end
    v = bitsSlow(u)
    if v == v then
        if bitsN >= 60000 then bitsOf, bitsN = {}, 0 end
        bitsOf[u] = v; bitsN = bitsN + 1
    end
    return v
end
function bitsSlow(u) for _ in next, NOJIT do end
    u = u % 4294967296
    local s = u >= 2147483648 and -1 or 1
    local e = floor(u / 8388608) % 256
    local m = u % 8388608
    if e == 255 then if m == 0 then return s * huge end return 0 / 0 end
    if e == 0 then return s * (m * P2[0]) end
    return s * ((m + 8388608) * P2[e])                     -- exact: a 24-bit integer times a power of two
end
-- the bit pattern (unsigned) of a value rounded to binary32
function U.f32Bits(x) for _ in next, NOJIT do end
    x = U.f32(x)
    if x ~= x then return 0x7FC00000 end
    local s = 0
    if x < 0 or (x == 0 and 1 / x < 0) then s = 2147483648; x = -x end
    if x == huge then return s + 0x7F800000 end
    if x == 0 then return s end
    local m, e = frexp(x)                                  -- x = m 2^e, m in [0.5, 1)
    if e <= -126 then return s + floor(ldexp(x, 149) + 0.5) end
    return s + (e + 126) * 8388608 + floor(ldexp(m, 24) - 8388608 + 0.5)
end

-- ------------------------------------------------------------- bytes
-- a hex string ("0a1b...") as a binary string
function U.hexBytes(h) for _ in next, NOJIT do end
    local t = {}
    for i = 1, #h, 2 do for _ in next, NOJIT do end t[#t + 1] = string.char(tonumber(sub(h, i, i + 1), 16)) end
    return table.concat(t)
end
-- little-endian readers over a binary string; o is a 0-based byte offset (the game's / the exporter's)
function U.u8(s, o) for _ in next, NOJIT do end return byte(s, o + 1) end
function U.u16(s, o) for _ in next, NOJIT do end local a, b = byte(s, o + 1, o + 2); return a + b * 256 end
function U.i16(s, o) for _ in next, NOJIT do end local v = U.u16(s, o); if v >= 32768 then return v - 65536 end return v end
function U.u32le(s, o) for _ in next, NOJIT do end local a, b, c, d = byte(s, o + 1, o + 4); return a + b * 256 + c * 65536 + d * 16777216 end
function U.i32(s, o) for _ in next, NOJIT do end local v = U.u32le(s, o); if v >= 2147483648 then return v - 4294967296 end return v end
function U.rf32(s, o) for _ in next, NOJIT do end return U.bitsF32(U.u32le(s, o)) end

-- ------------------------------------------------------------- data
-- t[key] for an exported key that may be all digits: Starfall's json.decode makes those numbers (lupa / the mock
-- keep strings), so both are looked up
-- the JS's `v | 0`: truncate, then wrap to int32 (LuaJIT's bit.tobit alone rounds to nearest); NaN / infinities give 0
function U.toi32(v) for _ in next, NOJIT do end
    if v ~= v or v == math.huge or v == -math.huge then return 0 end
    return bit.tobit(U.trunc(v))
end
function U.key(t, k) for _ in next, NOJIT do end
    local v = t[k]
    if v == nil and type(k) == "string" and find(k, "^%d+$") then v = t[tonumber(k)] end
    return v
end
-- a chip .dat's head ('%08d' length + head + payload) -> head table, payload base (byte base + 1 = offset 0). The head
-- is JSON in older files, or Lua table source (tools/lua_head.py: no json.decode, so no Sanitize walk over every
-- value) compiled here in an empty environment; both give the same table (keys as strings, as json.decode(s, true))
function U.head(dat) for _ in next, NOJIT do end
    local n = tonumber(sub(dat, 1, 8))
    if not n then return nil end
    local s = sub(dat, 9, 8 + n)
    if byte(s, 1) == 123 then return json.decode(s, true), 8 + n end          -- "{": JSON
    local f, e = loadstring(s, "head", "t", {})
    if not f then error("bad data head: " .. tostring(e)) end
    return f(), 8 + n
end
-- a table tools/export_chip_fe.py split for GMod's json.decode breadth limit ({__chunks = {part, ...}}) joined back:
-- list parts appended in order, object parts merged; anything else returned as it is
function U.unchunk(v) for _ in next, NOJIT do end
    if type(v) ~= "table" or v.__chunks == nil then return v end
    local C, out = v.__chunks, {}
    if C[1] ~= nil and C[1][1] ~= nil then
        local n = 0
        for _, c in ipairs(C) do for _ in next, NOJIT do end for _, x in ipairs(c) do for _ in next, NOJIT do end n = n + 1; out[n] = x end end
    else
        for _, c in ipairs(C) do for _ in next, NOJIT do end for k, x in pairs(c) do for _ in next, NOJIT do end out[k] = x end end
    end
    return out
end
-- U.unchunk on every field of t (in place); returns t
function U.unchunkFields(t) for _ in next, NOJIT do end
    for k, v in pairs(t) do for _ in next, NOJIT do end if type(v) == "table" and v.__chunks ~= nil then t[k] = U.unchunk(v) end end
    return t
end
local function deepCopy(v) for _ in next, NOJIT do end                                 -- (a call per table only: most values are leaves)
    local o = {}
    for k, x in pairs(v) do for _ in next, NOJIT do end
        if type(x) == "table" then o[k] = deepCopy(x) else o[k] = x end
    end
    return o
end
function U.deepCopy(v) for _ in next, NOJIT do end
    if type(v) ~= "table" then return v end
    return deepCopy(v)
end
function U.clamp(x, lo, hi) for _ in next, NOJIT do end if x < lo then return lo elseif x > hi then return hi end return x end

-- ------------------------------------------------------------------ one CPU budget (STARFALL_PERF_PLAN phase 1)
-- Starfall's quota is a moving average over N frames (sf_timebuffersize), checked inside the running hook: one frame may
-- spend avg + N * (quota - avg) before it throws. Steady work (jobs paced by U.left) stays under T * quota; a call that
-- can't yield (createFromImage, json.decode, BuildFromTriangles) asks U.mayBig first, with a cost learned per kind.
local BT, BN = 0.8, 100
local costEma, bigDenied = {}, {}
function U.left() for _ in next, NOJIT do end
    local q = cpuMax()
    return BT * q - cpuTotalAverage() -- seconds the steady work may still add to the average
end
-- seconds a job may spend now: its own slice, or what is left of the budget, whichever is less (0 = skip this frame)
-- (never starve: a job that keeps getting 0 is given STARVE_SLICE every STARVE_EVERY s while the average is under
-- STARVE_CAP of the quota: a menu keeps the average near the budget, and a part preview must still get built)
local STARVE_SLICE, STARVE_EVERY, STARVE_CAP = 0.0015, 0.05, 0.93
local lastGrant = 0
function U.slice(max) for _ in next, NOJIT do end
    local l = U.left()
    if l <= 0 then
        local now = timer.realtime()
        if now - lastGrant >= STARVE_EVERY and cpuTotalAverage() < STARVE_CAP * cpuMax() then
            lastGrant = now
            return max < STARVE_SLICE and max or STARVE_SLICE
        end
        return 0
    end
    return max < l * 4 and max or l * 4
end
-- the cheap hand-over of a wanted look (the heavy work after it is paced by U.slice): only held back near the quota
function U.room() for _ in next, NOJIT do end return U.left() > 0 or cpuTotalAverage() < STARVE_CAP * cpuMax() end
function U.mayBig(kind, units) for _ in next, NOJIT do end
    local q = cpuMax()
    local avg = cpuTotalAverage()
    local allow = avg + BN * (BT * q - avg)
    local cost = (costEma[kind] or 0) * (units or 1)
    if allow >= cost * 1.5 and allow > 0 then bigDenied[kind] = 0; return true end
    local n = (bigDenied[kind] or 0) + 1
    bigDenied[kind] = n
    return n > 120                                         -- (never starve: after 120 refusals go ahead)
end
-- ------------------------------------------------------------------ the guard and the CPU report
-- hot: the average is close to the quota, so everything that can wait does. With CONFIG.TRACE the report (the chip
-- owner's console) names where the time went whenever the average passes REPORT_AT, and any single call longer than SLOW.
local HOT, REPORT_AT, SLOW, WINDOW = 0.88, 0.8, 0.04, 1
function U.hot() for _ in next, NOJIT do end return cpuTotalAverage() > HOT * cpuMax() end
local spent, since, said = {}, 0, 0
-- the tracer (CONFIG.TRACE, U.trace): the chip's module and class functions wrapped, each call's own time (its callees'
-- taken off) added up per function name; a slow span and the report name the top ones. Costs a few microseconds a
-- call, so it is off unless asked for. A coroutine's yield inside a traced call leaves its frames open: the next call
-- out closes them (their time goes to it).
local trOn, trN, trStack, trSpan, trWin, trCalls, trOrig = false, 0, {}, {}, {}, {}, {}
local systime = timer.systime
local function trLeave(name, t0, n, ...) for _ in next, NOJIT do end
    if trN >= n then
        local d = systime() - t0
        trN = n - 1
        local own = d - trStack[n]
        trSpan[name] = (trSpan[name] or 0) + own
        trWin[name] = (trWin[name] or 0) + own
        if n > 1 then trStack[n - 1] = trStack[n - 1] + d end
    end
    return ...
end
local wrapped = {}
local function wrapTable(prefix, t, deep) for _ in next, NOJIT do end
    if type(t) ~= "table" or wrapped[t] or t == U then return end
    wrapped[t] = true
    local subs = {}
    for k, f in pairs(t) do for _ in next, NOJIT do end
        if type(k) == "string" and string.sub(k, 1, 2) ~= "__" then
            if type(f) == "function" then
                local name = prefix .. "." .. k
                trOrig[name] = { t, k, f }
                t[k] = function(...) for _ in next, NOJIT do end
                    trCalls[name] = (trCalls[name] or 0) + 1
                    local n = trN + 1
                    trN = n; trStack[n] = 0
                    return trLeave(name, systime(), n, f(...))
                end
            elseif type(f) == "table" and deep then subs[k] = f end
        end
    end
    for k, sub in pairs(subs) do for _ in next, NOJIT do end
        local has = false
        for _, v in pairs(sub) do for _ in next, NOJIT do end if type(v) == "function" then has = true; break end end
        if has then wrapTable(prefix .. "." .. k, sub, false) end
    end
end
-- mods: {name = module table}; each module's functions and those of the tables in it (its classes)
function U.trace(mods) for _ in next, NOJIT do end
    trOn = true
    for name, m in pairs(mods) do for _ in next, NOJIT do end wrapTable(name, m, true) end
end
function U.tracing() for _ in next, NOJIT do end return trOn end
local function topOf(acc, n) for _ in next, NOJIT do end
    local list = {}
    for k, v in pairs(acc) do for _ in next, NOJIT do end if v >= 0.0005 then list[#list + 1] = { k, v } end end
    table.sort(list, function(a, b) for _ in next, NOJIT do end return a[2] > b[2] end)
    local t = {}
    for i = 1, math.min(#list, n) do for _ in next, NOJIT do end t[i] = string.format("%s %.0f", list[i][1], list[i][2] * 1000) end
    return table.concat(t, ", ")
end
-- (the console lines only with CONFIG.TRACE: printing them costs CPU of its own)
function U.span(tag, t0) for _ in next, NOJIT do end
    local d = timer.systime() - t0
    spent[tag] = (spent[tag] or 0) + d
    if not trOn then return end
    if d > SLOW and player() == owner() then
        print(string.format("nfsc cpu: %s took %.0f ms in one go [%s]", tag, d * 1000, topOf(trSpan, 6)))
    end
    if trN == 0 then trSpan = {} end                       -- (a span inside a traced call, U.big's: the outer one keeps adding)
end
function U.report() for _ in next, NOJIT do end
    local now = timer.systime()
    if not trOn then
        if now - since >= WINDOW then spent, since = {}, now end
        return
    end
    local load = cpuTotalAverage() / cpuMax()
    if load > REPORT_AT and now - said >= 0.5 and player() == owner() then
        said = now
        local list = {}
        for k, v in pairs(spent) do for _ in next, NOJIT do end list[#list + 1] = { k, v } end
        table.sort(list, function(a, b) for _ in next, NOJIT do end return a[2] > b[2] end)
        local t = {}
        for i = 1, math.min(#list, 6) do for _ in next, NOJIT do end t[i] = string.format("%s %.0f", list[i][1], list[i][2] * 1000) end
        print(string.format("nfsc cpu %.0f%%, ms in the last %.1f s: %s", load * 100, now - since, table.concat(t, ", ")))
        if trOn then print("nfsc cpu functions (own ms): " .. topOf(trWin, 8)) end
    end
    if now - since >= WINDOW then
        -- (functions called very often with tiny bodies: unwrapped, the tracer's own cost would be most of their time)
        if trOn then
            local gone = {}
            for name, n in pairs(trCalls) do for _ in next, NOJIT do end
                local o = trOrig[name]
                if o and n > 2000 * (now - since) and (trWin[name] or 0) / n < 0.00001 then
                    o[1][o[2]] = o[3]; trOrig[name] = nil; gone[#gone + 1] = name
                end
            end
            if #gone > 0 and player() == owner() then print("nfsc trace: stopped timing (too frequent) " .. table.concat(gone, ", ")) end
        end
        spent, since = {}, now; trWin, trCalls = {}, {}
    end
end
-- time a big call and learn its cost per unit (bytes, vertices)
function U.big(kind, units, fn, ...) for _ in next, NOJIT do end
    local t0 = timer.systime()
    local a, b, c = fn(...)
    U.span(kind, t0)
    local per = (timer.systime() - t0) / math.max(units or 1, 1)
    local old = costEma[kind]
    costEma[kind] = old and (old * 0.7 + per * 0.3) or per
    return a, b, c
end

return U
