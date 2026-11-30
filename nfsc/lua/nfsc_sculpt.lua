--@name NFSC sculpt
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_sculpt.js: the car's slot map rebuilt from a record (0x4AE930: 0x7D67A0 per slot
-- 0..0x69). Autosculpt (the Sculpt class: load pass 0x7DC7F0, morph pass 0x7D8990) is not on the chip yet: the part
-- files leave out the morph targets (tools/export_chip_parts.py), so every part is drawn at its base shape.
local U = require("nfsc_util.lua")

local M = {}

local function has(p) for _ in next, NOJIT do end return p ~= nil end

-- 0x7D67A0(slot, part, refresh) on a slot map S, with the FindPart results exported per option (o.dmg, keyed by the
-- slot in hex) and the signed MORPHTARGET_NUM (o.sc, 0x499550). info(part) -> the option record of that part.
function M.install(S, slot, part, info) for _ in next, NOJIT do end
    if (slot >= 0x32 and slot <= 0x37) or slot == 0x55 then return end      -- never set directly
    local function sc(p) for _ in next, NOJIT do end local o = has(p) and info(p) or nil; return o and (o.sc or 0) or 0 end
    local function put(s, v) for _ in next, NOJIT do end S[s] = v end                                   -- nil deletes
    local function dm(p, s) for _ in next, NOJIT do end
        local o = info(p)
        local d = o and o.dmg and U.key(o.dmg, string.format("%x", s))
        return d
    end
    if slot == 0x17 then
        local fb, rb, sk = S[0x48], S[0x4A], S[0x4F]
        if not has(part) then
            if not has(fb) or sc(fb) < 1 then S[0x32] = nil end
            if not has(rb) or sc(rb) < 1 then S[0x35] = nil end
            if not has(sk) or sc(sk) < 1 then for _, s in ipairs({ 0x33, 0x34, 0x36, 0x37 }) do for _ in next, NOJIT do end S[s] = nil end end
        else
            if not has(fb) or sc(fb) < 1 then put(0x32, dm(part, 0x32)) end
            if not has(rb) or sc(rb) < 1 then put(0x35, dm(part, 0x35)) end
            if not has(sk) or sc(sk) < 1 then for _, s in ipairs({ 0x33, 0x34, 0x36, 0x37 }) do for _ in next, NOJIT do end put(s, dm(part, s)) end end
        end
    elseif (slot == 0x48 or slot == 0x4A or slot == 0x4F) and has(part) and sc(part) > 0 then
        local tgt = slot == 0x48 and { 0x32 } or slot == 0x4A and { 0x35 } or { 0x33, 0x34, 0x36, 0x37 }
        for _, s in ipairs(tgt) do for _ in next, NOJIT do end put(s, dm(part, s)) end
    end
    put(slot, part)
end

-- 0x4BA580 -> 0x7DA590 (fresh ride) -> 0x4AE930: every record slot 0..0x69 installed in order
function M.rebuild(record, info) for _ in next, NOJIT do end
    local S = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end M.install(S, s, record[s], info) end
    return S
end

return M
