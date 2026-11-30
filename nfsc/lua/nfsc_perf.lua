--@name NFSC performance ratings
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_perf.js: the FE side of the performance ratings (SPEC.md 25.18): installed levels
-- after 0x6CD770, 0x6CCFE0, 0x6D2300 and 0x850600 on data/perf_ratings.json (tools/perf_rating.py). Every x87 operation
-- rounds to f32 (24-bit precision control word). pairs[type] = {level, code} with the part types (0..6) as keys.

local U = require("nfsc_util.lua")
local r = U.f32
local M = {}

local function pairOf(pairs_, t) for _ in next, NOJIT do end local p = pairs_[t]; if p then return p[1], p[2] end return 0, 0 end

-- the installed level per part type after 0x6CD770(inst, pairs) (the JS's notes); 0-based keys
function M.installedLevels(upgrades, pairs_) for _ in next, NOJIT do end
    local lv = { [0] = 0, 0, 0, 0, 0, 0, 0 }
    local types = upgrades.types
    for _, T in ipairs(types) do for _ in next, NOJIT do end if T.max ~= 0 and #T.elements <= 1 then return lv end end   -- 0x6CD250
    local all0 = true
    for _, T in ipairs(types) do for _ in next, NOJIT do end local a, b = pairOf(pairs_, T.type); if a ~= 0 or b ~= 0 then all0 = false end end
    if all0 then return lv end
    for _, T in ipairs(types) do for _ in next, NOJIT do end
        local level, code = pairOf(pairs_, T.type)
        if not (level == 0 and code == 0) then             -- 0x6CD811
            if level > T.max then return lv end           -- 0x6CD836
            if T.max <= 0 then return lv end              -- 0x6CD462
            local t = r(level / T.max)
            if t > 1 then return lv end
            local R = T.elements
            if #R < 2 then return lv end
            local lo, hi = 1, 2
            if #R == 3 and t > 0 then lo = 2; hi = 3 end
            local A, B = R[lo], R[hi]
            if (t >= 1 and B.missing) or (t <= 0 and A.missing) then return lv end   -- 0x6CD5A9
            if t > 0 and t < 1 and (A.missing or B.missing) then error(T.name .. ": stage collection missing (game crashes in 0x6CCD60)") end
            local same
            if t >= 1 then same = B.key == A.key else same = not (t > 0) end   -- R' == R[lo]
            if not same then lv[T.type] = level end
        end
    end
    return lv
end
-- 0x6CCFE0(inst, type): 0 without levels, 1 at the max, else fild / fidiv
function M.levelFraction(max, cur) for _ in next, NOJIT do end
    if max == 0 then return 0 end
    if cur == max then return 1 end
    return r(cur / max)
end
-- 0x6D2300(inst, out): {top speed, handling, acceleration} (1-based) or nil without a table record
function M.rate(table_, key, upgrades, pairs_) for _ in next, NOJIT do end
    local rec = U.key(table_.cars, key)
    if not rec then return nil end
    local W, eps, blend = table_.weights, table_.consts.eps, table_.consts.blend
    local S, Mx = {}, {}
    for i = 1, 3 do for _ in next, NOJIT do end S[i] = r(rec.stock[i]); Mx[i] = r(rec.max[i]) end
    local lv = M.installedLevels(upgrades, pairs_)
    local maxOf = {}
    for _, T in ipairs(upgrades.types) do for _ in next, NOJIT do end maxOf[T.type] = T.max end
    local out = { 0, 0, 0 }
    local a, b, c, d, e, f = 0, 0, 0, 0, 0, 0
    for k = 0, 6 do for _ in next, NOJIT do end
        local fr = M.levelFraction(maxOf[k] or 0, lv[k])
        local w0, w1, w2 = r(W[k + 1][1]), r(W[k + 1][2]), r(W[k + 1][3])
        e = r(e + w1); f = r(f + w2); d = r(d + w0); b = r(b + w1)
        out[2] = r(r(fr * w1) + out[2])
        c = r(c + w2)
        out[3] = r(r(fr * w2) + out[3])
        a = r(a + w0)
        out[1] = r(r(fr * w0) + out[1])
    end
    if b > eps then out[2] = r(out[2] / b) end
    if c > eps then out[3] = r(out[3] / c) end
    if a > eps then out[1] = r(out[1] / a) end
    -- the 0x9E3944 blend: q = 0 / sum, so M and S keep their values and the output is clamped to 1
    local function clampStep(i, sum) for _ in next, NOJIT do end
        if not (sum > eps) then return end
        local q = r(0 / sum)
        Mx[i] = r(r(r(1 - Mx[i]) * q) + Mx[i])
        S[i] = r(r(r(r(Mx[i] - S[i]) * q) * r(blend)) + S[i])
        local v = r(r(r(r(q * r(blend)) + 1) * out[i]))
        out[i] = v < 1 and v or 1
    end
    clampStep(2, e); clampStep(3, f); clampStep(1, d)
    for _, i in ipairs({ 2, 3, 1 }) do for _ in next, NOJIT do end out[i] = r(r(r(Mx[i] - S[i]) * out[i]) + S[i]) end
    return out
end
-- 0x850600: the FE values (v x 0.8 + 0.2), or nil
function M.feRatings(table_, key, upgrades, pairs_) for _ in next, NOJIT do end
    local o = M.rate(table_, key, upgrades, pairs_)
    if not o then return nil end
    local k, b = r(table_.consts.scale), r(table_.consts.bias)
    return { r(r(o[1] * k) + b), r(r(o[2] * k) + b), r(r(o[3] * k) + b) }
end
-- game variable 7020 (0x4B36C0)
function M.var7020(table_, key) for _ in next, NOJIT do end
    local p = U.key(table_.pvehicle, key)
    if p and p.s24 ~= nil then for _, n in ipairs(table_.var7020) do for _ in next, NOJIT do end if n == p.s24 then return 1 end end end
    return 0
end
-- [[0xBBABB4]+0x2C]: the session pvehicle's layout +0x2C
function M.tier(table_, key) for _ in next, NOJIT do end local p = U.key(table_.pvehicle, key); return p and p.f2c or 0 end
return M
