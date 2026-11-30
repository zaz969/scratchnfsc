--@name NFSC FE screens (k: customize session)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part k (JS lines 4400-4610): the customize session [0xBBABA8]
-- (SPEC.md 25.13, 25.15). The page supplies db, savedRecord(car), carType(car), showCar(record, i, opts), carKey(),
-- perfTable, upgrades(), sculptState(), carLoaded(), sculptChanged(record). No cart (PORT_EXCEPTIONS 17): an accepted
-- part is installed into the saved record at once. The JS's comments cite every rule.
-- The selection slots sel[0..5] keep the game's 0-based indices (nil = none).

return function(S) for _ in next, NOJIT do end
local U = S.U
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local notPorted, truthy = S.notPorted, S.truthy

local CS = S.class()
S.CustomizeSession = CS
function CS.new(page) for _ in next, NOJIT do end
    local self = setmetatable({}, CS)
    self.page = page; self.db = page.db; self.started = 0
    self.car = nil
    self.saved = nil; self.working = nil
    self.sel = {}
    self.selObj = nil
    self.timer = 0; self.timerIdx = -1
    self.dt = 0
    self.viewReady = 1
    self.sculptLive = 0
    self.view = S.CarView.new(page)
    self.asManager = function() for _ in next, NOJIT do end return 0 end
    self.ec = nil
    return self
end
local function clearSel(self, from, to) for _ in next, NOJIT do end for i = from or 0, to or 5 do for _ in next, NOJIT do end self.sel[i] = nil end end
function CS:firstSel() for _ in next, NOJIT do end for i = 0, 5 do for _ in next, NOJIT do end if self.sel[i] ~= nil then return self.sel[i] end end return nil end   -- 0x83D9B0
function CS:sculptState() for _ in next, NOJIT do end
    local s = self.page.sculptState and self.page.sculptState() or nil
    if not s then notPorted("the FE car sculpt state (page.sculptState)") end
    return s
end
-- 0x49C8F0(region) on the working record
function CS:resetRegion(r) for _ in next, NOJIT do end local T = self:sculptState(); for z = 0, 10 do for _ in next, NOJIT do end self.working:sculptSet(r, z, T:defaultValue(r, z)) end end
-- 0x863670(region)
function CS:zeroRideRegion(r) for _ in next, NOJIT do end
    local R = self:sculptState().ride[r]
    for z = 0, 4 do for _ in next, NOJIT do end if not (R.v[z] == 0) then R.v[z] = 0; R.dirty = 1 end end
end
function CS:a247() for _ in next, NOJIT do end local t = self.page.perfTable; local pv = t and U.key(t.pvehicle, self:perfKey()); return pv and pv.a247 or 0 end
function CS:customizationAttrib() for _ in next, NOJIT do end return self.db.customization end
-- 0x865930(part, b)
function CS:previewSlot2(sp, b) for _ in next, NOJIT do end
    if sp ~= self.sel[2] then self.selObj = nil; clearSel(self); self.sel[2] = sp end
    sp:vf0C(self.working, 0)
    self.timer = 0x960
    self:deferred(b == 0 and 1 or 0)
end
-- 0x865B10(part, b)
function CS:previewSlot5(sp, b) for _ in next, NOJIT do end
    if sp ~= self.sel[5] then self.selObj = nil; clearSel(self, 0, 4); self.sel[5] = sp end
    sp:vf0C(self.working, 1)
    self.timer = 0x960
    self:deferred(b == 0 and 1 or 0)
end
-- 0x85EBE0(record, i) -> 0x85EA20 (the JS's notes)
function CS:show(rec, i) for _ in next, NOJIT do end
    if truthy(self.sculptLive) and truthy(self.viewReady) then
        local T, v = self:sculptState(), rec:sculpt()
        for r = 0, 20 do for _ in next, NOJIT do end
            for z = 0, 10 do for _ in next, NOJIT do end
                local a, R = v[r][z], T.ride[r]
                if not (a == R.v[z]) then R.v[z] = a; R.dirty = 1 end
            end
        end
        if self.page.sculptChanged then self.page.sculptChanged(rec) end
        self.viewReady = 1
        return
    end
    local shown = rec
    if self.ec then local ride = S.ExtCustom.rideOf(rec); self.ec:installRules(ride, rec, 0); shown = ride:view(rec) end
    self.page.showCar(shown, i, { as = truthy(self.asManager()) and 1 or 0 })
    self.viewReady = 0
end
function CS:viewTick() for _ in next, NOJIT do end
    if self.viewReady == 0 and (not self.page.carLoaded or self.page.carLoaded()) then self.viewReady = 1 end
    self.view:frame(self.dt)
end
function CS:carType() for _ in next, NOJIT do end if self.car == nil then return -1 end return self.page.carType(self.car) end
-- 0x85ECC0(1, car record)
function CS:begin(car) for _ in next, NOJIT do end
    if self.started ~= 0 then return end
    self.started = 1
    self.car = car
    self.saved = self.page.savedRecord(car)
    self.working = self.saved:clone()
    self:show(self.working, -1)
    self.selObj = nil; clearSel(self); self.timer = 0; self.timerIdx = -1
end
function CS:refresh() for _ in next, NOJIT do end self.working:copyFrom(self.saved); self:show(self.working, -1) end   -- 0x85EDF0
-- 0x8658B0(part, b)
function CS:preview(sp, b) for _ in next, NOJIT do end
    if sp ~= self.sel[0] then self.selObj = nil; clearSel(self, 1); self.sel[0] = sp end
    sp:vf0C(self.working, 1)
    self.timer = 0x960
    self:deferred(b == 0 and 1 or 0)
end
-- 0x6A2D70([0xA99A5C]) on +0x4B0
function CS:timerTick() for _ in next, NOJIT do end
    if self.timer == 0 then return 0 end
    if self.timer ~= 0x7FFFFFFF then
        self.timer = U.toi32(self.timer - trunc(f32(self.dt) * 4000.0))
        if self.timer < 0 then self.timer = 0; return 0 end
    end
    return (self.timer ~= 0 and self.timer ~= 0x7FFFFFFF) and 1 or 0
end
local function running(self) for _ in next, NOJIT do end return self.started ~= 0 and self.timer ~= 0 and self.timer ~= 0x7FFFFFFF end
-- 0x85F1A0(force)
function CS:deferred(force) for _ in next, NOJIT do end
    if not running(self) then return end
    if self:timerTick() ~= 0 and not truthy(force) then return end
    self:show(self.working, self.timerIdx); self.timer = 0
end
function CS:tick(dt) for _ in next, NOJIT do end
    self.dt = f32(dt)
    if running(self) and self:timerTick() == 0 then self:show(self.working, self.timerIdx); self.timer = 0 end
    self:viewTick()
end
-- 0x8654D0
function CS:addToCart() for _ in next, NOJIT do end
    local sp = self:firstSel()
    local part = sp and sp:vf08() or nil
    if not part then return end
    part:vf0C(self.saved, 0)
    if running(self) and self:timerTick() == 0 then self:show(self.working, self.timerIdx); self.timer = 0 end
end
function CS:itemOfSlot(slot) for _ in next, NOJIT do end return nil end
function CS:cartItems() for _ in next, NOJIT do end return 0 end
function CS:cartCount() for _ in next, NOJIT do end return 0 end
function CS:inCart(sp) for _ in next, NOJIT do end return false end
function CS:clearSelection() for _ in next, NOJIT do end self.selObj = nil; clearSel(self) end   -- 0x83DBD0
function CS:installedSaved(sp) for _ in next, NOJIT do end if sp then return sp:vf48(self.saved) end return false end   -- 0x83F5E0
function CS:ownsSaved(sp) for _ in next, NOJIT do end if sp then return sp:vf44(self.saved) end return false end       -- 0x83F3D0
function CS:installedName(rec, slot) for _ in next, NOJIT do end local p = rec:installed(slot); if p == nil then return 0 end return self.db:feName(p) end   -- 0x8504D0
function CS:wheelPaintBlocked() for _ in next, NOJIT do end local p = self.working:installed(0x54); return p ~= nil and self.db:attr(p, "A_03B83203") == 1 end   -- 0x83F720
function CS:vinylCount() for _ in next, NOJIT do end return self.working:vinylCount() end
-- 0x865A70(part, b, c)
function CS:previewSlot4(sp, b, c) for _ in next, NOJIT do end
    if sp ~= self.sel[4] then self.selObj = nil; clearSel(self); self.sel[4] = sp end
    sp:vf0C(self.working, 0)
    self.timerIdx = truthy(b) and sp.idx or -1
    self.timer = 0x960
    self:deferred(c == 0 and 1 or 0)
end
-- 0x83F960(name hash)
function CS:vinylFits(h) for _ in next, NOJIT do end
    local W = self.working
    local n = W:vinylCount()
    local sum, last = 0, nil
    for i = 1, n - 1 do for _ in next, NOJIT do end
        local p = W:vinylPart(i)
        if p ~= nil then
            local z = self.db:vinylSize(self.db:nameHash(p))
            if z ~= nil then last = z; sum = U.toi32(sum + z) end
        end
    end
    local z = self.db:vinylSize(u32(h))
    if z ~= nil then last = z end
    if last == nil then notPorted("0x83F960 with a vinyl missing from the index (uninitialised size)") end
    return u32(U.toi32(sum + last)) < 1000000
end
function CS:carbon(slot) for _ in next, NOJIT do end local p = self.saved:installed(slot); return (p ~= nil and self.db:attr(p, "CARBONFIBRE") ~= 0) and 1 or 0 end   -- 0x83F650
function CS:rimSize() for _ in next, NOJIT do end                                      -- 0x83F6C0
    local p = self.saved:installed(0x54)
    if p == nil then return 0 end
    local b = bit.band(self.db:attr(p, "A_EB0101E2"), 0xFF)
    if b > 0x10 and b < 0x16 then return b end
    return 0
end
-- 0x8659B0(part)
function CS:previewSlot3(sp) for _ in next, NOJIT do end
    if sp ~= self.sel[3] then self.selObj = nil; clearSel(self); self.sel[3] = sp end
    sp:vf0C(self.working, 0)
    self.timer = 0x960
    if running(self) then self:timerTick(); self:show(self.working, self.timerIdx); self.timer = 0 end
end
-- FeVisualRideHeight's range: returns lo, hi
function CS:rideRange() for _ in next, NOJIT do end
    local r = self.db.rideHeight and U.key(self.db.rideHeight, self:perfKey())
    if r then return f32(r[1]), f32(r[2]) end
    return 0, 0
end
-- ---- performance (SPEC 25.18)
function CS:perfKey() for _ in next, NOJIT do end return string.format("%08x", u32(self.page.carKey())) end
function CS:perfMax(ty) for _ in next, NOJIT do end for _, T in ipairs(self.page.upgrades().types) do for _ in next, NOJIT do end if T.type == ty then return T.max end end return 0 end   -- 0x83DC60 + 0x6C8320
function CS:tier() for _ in next, NOJIT do end return S.PERF.tier(self.page.perfTable, self:perfKey()) end
function CS:var7020() for _ in next, NOJIT do end return S.PERF.var7020(self.page.perfTable, self:perfKey()) end
-- 0x850600: {top speed, handling, acceleration} or nil
function CS:ratings() for _ in next, NOJIT do end
    local pairs_ = {}
    for k = 0, 6 do for _ in next, NOJIT do end pairs_[k] = self.working:perfPair(k) end
    return S.PERF.feRatings(self.page.perfTable, self:perfKey(), self.page.upgrades(), pairs_)
end
-- 0x83F410(part, b)
function CS:previewPerf(sp) for _ in next, NOJIT do end if sp ~= self.sel[1] then self.selObj = nil; clearSel(self); self.sel[1] = sp end; sp:vf0C(self.working, 0) end
-- 0x859120 on +0x494
function CS:pin() for _ in next, NOJIT do end
    if self.selObj then return end
    for i = 0, 5 do for _ in next, NOJIT do end
        local s = self.sel[i]
        if s ~= nil then
            local c = s.pinCopy and s:pinCopy() or s:vf08()
            self.sel[i] = c; self.selObj = c
            return
        end
    end
end
-- 0x85F220
function CS:pinAndFlush() for _ in next, NOJIT do end
    self:pin()
    if not running(self) then return end
    self:timerTick(); self:show(self.working, self.timerIdx); self.timer = 0
end
function CS:repreview() for _ in next, NOJIT do end local s = self:firstSel(); if s then s:vf10(0) end end   -- 0x83F480
function CS:slotName(slot, saved) for _ in next, NOJIT do end                          -- 0x85EE80
    local it = self:itemOfSlot(slot)
    if it then return it:vf18() end
    return self:installedName(truthy(saved) and self.saved or self.working, slot)
end
end
