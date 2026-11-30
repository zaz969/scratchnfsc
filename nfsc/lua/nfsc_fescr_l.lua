--@name NFSC FE screens (l: ExtendedCustomization, host)
--@shared
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Lua port of chassis_port/web/nfsc_fescreens.js, part l (JS lines 4611-5176): the installed ExtendedCustomization.asi
-- rules (SPEC.md 25.32; config web/data/ec.json), the FEObject copy 0x5FF8D0 and the Host (screen registry [0xA97B40],
-- root state manager, client hooks, the per-frame 0x5BB510). The JS's comments cite every rule.

return function(S) for _ in next, NOJIT do end
local U, FE = S.U, S.FE
local f32, trunc, u32 = U.f32, U.trunc, U.u32
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift
local notPorted, fhash, bhash, findObj, idx, has, truthy = S.notPorted, S.fhash, S.bhash, S.findObj, S.idx, S.has, S.truthy
local setLabel = S.setLabel
local TICK = S.TICK

-- ================================================================== ExtendedCustomization.asi (installed plugin)
local WHEELS_CAT = 0x0B47AB2E
local EC_SPECIAL = { 0x56, 0x18, 0x19, 0x44, 0x45, 0x46, 0x47, 0x64, 0x65, 0x2D, 0x2E, 0x5E }
local EC_MODE8 = { 0x52, 0x18, 0x19, 0x44, 0x45, 0x46, 0x47, 0x64, 0x65, 0x2D, 0x2E, 0x5E }
local EC_RESIDENT = { 0x4E, 0x17, 0x54, 0x49, 0x4B, 0x48, 0x4A, 0x4F, 0x4D, 0x30, 0x20, 0x1E, 0x22 }
local function hashOn(str, h) for _ in next, NOJIT do end for i = 1, #str do for _ in next, NOJIT do end h = u32(U.imul(h, 33) + string.byte(str, i)) end return u32(h) end   -- 0x471080
local EC = S.class()
S.ExtCustom = EC
function EC.new(data, db) for _ in next, NOJIT do end
    local self = setmetatable({ data = data, db = db, mode = 0, steer = 0, steerSet = 0, brandList = nil }, EC)
    self.general = data.global.general; self.mods = data.global.mods
    return self
end
function EC:carCfg(ct) for _ in next, NOJIT do end local n = self.db:carName(ct); return rawget(self.data.cars, n) end   -- 0x10005890
function EC.entry(cfg, slot) for _ in next, NOJIT do end if not cfg then return nil end; for _, e in ipairs(cfg.parts) do for _ in next, NOJIT do end if e.slot == slot then return e end end; return nil end   -- 0x10006BF0
function EC:enabled(ct, slot) for _ in next, NOJIT do end                              -- 0x10006CF0
    local c = EC.entry(self:carCfg(ct), slot)
    if c and c.enabled ~= -1 then return c.enabled end
    local g = EC.entry(self.data.global, slot)
    return g and g.enabled or 0
end
function EC:header(ct, slot, as) for _ in next, NOJIT do end                           -- 0x10006C50
    local k = truthy(as) and "headerAS" or "header"
    local c = EC.entry(self:carCfg(ct), slot)
    if c and c[k] ~= -1 then return u32(c[k]) end
    local g = EC.entry(self.data.global, slot)
    return g and u32(g[k]) or 0xFFFFFFFF
end
function EC:camera(ct, slot) for _ in next, NOJIT do end                               -- 0x10006D60
    local c = EC.entry(self:carCfg(ct), slot)
    if c and c.camera and c.camera ~= "" then return c.camera end
    local g = EC.entry(self.data.global, slot)
    return g and g.camera or nil
end
function EC:cfg(ct) for _ in next, NOJIT do end return self:carCfg(ct) or self.data.global end
function EC:cfg27(ct) for _ in next, NOJIT do end local c = self:carCfg(ct); return (c and truthy(c.f27)) and 1 or 0 end
function EC:cfg28(ct) for _ in next, NOJIT do end return truthy(self:cfg(ct).general.PopUpHeadLights) and 1 or 0 end
-- the temporary ride of 0x85EBE0: every slot 0..0x69 = the record's installed part
function EC.rideOf(rec) for _ in next, NOJIT do end
    local parts = {}
    for s = 0, 0x69 do for _ in next, NOJIT do end parts[s] = rec:installed(s) end
    local ride = { ct = rec.cartype, parts = parts }
    function ride:get(s) for _ in next, NOJIT do end return self.parts[s] end                                 -- 0x7B06F0
    function ride:set(s, p) for _ in next, NOJIT do end if (s >= 0x32 and s <= 0x37) or s == 0x55 then return end; self.parts[s] = p end   -- 0x7D67A0
    function ride:view(r) for _ in next, NOJIT do end                                                          -- the record as the car view sees it
        local R = self
        return setmetatable({ installed = function(_, s) for _ in next, NOJIT do end if (s >= 0x32 and s <= 0x37) or s == 0x55 then return r:installed(s) end return R.parts[s] end }, { __index = r })
    end
    return ride
end
-- format with '%s' / '%02d' in order (the plugin's sprintf)
local function fmt(f, a) for _ in next, NOJIT do end
    local i = 0
    return (string.gsub(f, "%%(0?2?[sd])", function(k) for _ in next, NOJIT do end
        i = i + 1
        local v = a[i]
        if k == "s" then return tostring(v) end
        if v < 0 then return "-" .. tostring(-v) end
        return string.format("%02d", v)
    end))
end
-- 0x10017C30(view, ride, record, flag)
function EC:installRules(ride, rec, flag) for _ in next, NOJIT do end
    if not ride then return end
    local db, ct = self.db, ride.ct
    local N = db:carName(ct)
    local function R(s) for _ in next, NOJIT do end return ride:get(s) end
    local function KIT(p) for _ in next, NOJIT do end return U.toi32(db:attr(p, "A_796C0CB0", 0)) end
    local function STOCK(p) for _ in next, NOJIT do end return db:attr(p, "A_03B83203", 0) == 1 end
    local function set(s, f, ...) for _ in next, NOJIT do end
        local p = db:find(ct, s, bhash(fmt(f, { ... })), nil, 0xFFFFFFFF)
        ride:set(s, p)
        if rec then rec:set(s, p, ct, 1) end
    end
    local function clear(s) for _ in next, NOJIT do end if rec then rec:clear0(ct, s) end; ride:set(s, nil) end   -- 0x10016720
    local function put(s, p) for _ in next, NOJIT do end if rec then rec:set(s, p, ct, 0) end; ride:set(s, p) end  -- 0x10016770
    local function byModel(s, h) for _ in next, NOJIT do end                                                     -- 0x10016CB0
        local p = db:find(ct, s, 0, nil)
        while p ~= nil do for _ in next, NOJIT do end if db:modelA(p) == u32(h) then return p end; p = db:find(ct, s, 0, p) end
        return nil
    end
    local function lightsOn() for _ in next, NOJIT do end                                                        -- 0x10016AE0
        set(0x20, "%s_LEFT_HEADLIGHT", N); set(0x2A, "%s_RIGHT_HEADLIGHT", N); set(0x2B, "%s_RIGHT_HEADLIGHT_GLASS", N); set(0x21, "%s_LEFT_HEADLIGHT_GLASS", N)
    end
    -- 0x100175D0 body / kit
    do for _ in next, NOJIT do end
        local b = R(0x17)
        if b == nil then
            set(0x17, db:usage(ct) == 2 and "%s_BODY" or "%s_BODY_KIT00", N)
            set(0x57, "%s_KIT00_DOORLINE", N)
        elseif STOCK(b) then
            if R(0x48) == nil then set(0x48, "%s_KIT00_FRONT_BUMPER", N) end
            if R(0x4A) == nil then set(0x4A, "%s_KIT00_REAR_BUMPER", N) end
            if R(0x4F) == nil then set(0x4F, "%s_KIT00_SKIRT", N) end
            set(0x57, "%s_KIT00_DOORLINE", N)
        else clear(0x57) end
    end
    -- 0x100167C0 roof
    if self:cfg27(ct) ~= 0 then
        local f = "%s_ROOF_SUN"
        local sc = R(0x4D)
        if sc ~= nil and db:nameHash(sc) ~= bhash("ROOF_STYLE00") then f = "%s_ROOF" end
        set(0x4C, f, N)
    end
    -- 0x10016D30 headlights
    if self:cfg28(ct) ~= 0 and not truthy(flag) then
        set(0x20, "%s_LEFT_HEADLIGHT_OFF", N); set(0x2A, "%s_RIGHT_HEADLIGHT_OFF", N)
        set(0x2B, "%s_RIGHT_HEADLIGHT_GLASS_OFF", N); set(0x21, "%s_LEFT_HEADLIGHT_GLASS_OFF", N)
    elseif self:enabled(ct, 0x20) == 1 then
        local hl = R(0x20)
        if hl ~= nil then
            local k = KIT(hl)
            if k ~= 0 then set(0x2A, "%s_KIT%02d_RIGHT_HEADLIGHT", N, k); set(0x2B, "%s_KIT%02d_RIGHT_HEADLIGHT_GLASS", N, k); set(0x21, "%s_KIT%02d_LEFT_HEADLIGHT_GLASS", N, k)
            else lightsOn() end
        end
    else
        local fb = R(0x48)
        local k = fb ~= nil and KIT(fb) or 0
        local hL = bhash(fmt("%s_KIT%02d_LEFT_HEADLIGHT_OFF_A", { N, k }))
        if fb ~= nil and k ~= 0 and db:solid(hL) then
            put(0x20, byModel(0x20, hL))
            put(0x2A, byModel(0x2A, bhash(fmt("%s_KIT%02d_RIGHT_HEADLIGHT_OFF_A", { N, k }))))
        else lightsOn() end
    end
    -- 0x100171F0 right mirror
    do for _ in next, NOJIT do end local m = R(0x22); if m ~= nil then local k = KIT(m); if k ~= 0 then set(0x2C, "%s_KIT%02d_RIGHT_SIDE_MIRROR", N, k) else set(0x2C, "%s_RIGHT_SIDE_MIRROR", N) end end end
    -- 0x100172C0 brakelights
    do for _ in next, NOJIT do end
        local bl = R(0x1E)
        if bl ~= nil then
            local k = KIT(bl)
            if k ~= 0 then set(0x28, "%s_KIT%02d_RIGHT_BRAKELIGHT", N, k); set(0x1F, "%s_KIT%02d_LEFT_BRAKELIGHT_GLASS", N, k); set(0x29, "%s_KIT%02d_RIGHT_BRAKELIGHT_GLASS", N, k)
            else set(0x28, "%s_RIGHT_BRAKELIGHT", N); set(0x1F, "%s_LEFT_BRAKELIGHT_GLASS", N); set(0x29, "%s_RIGHT_BRAKELIGHT_GLASS", N) end
        end
    end
    -- 0x10016880 bumper badging
    for _, e in ipairs({ { "FRONT", 0x49 }, { "REAR", 0x4B } }) do for _ in next, NOJIT do end
        local side, s = e[1], e[2]
        local b = R(0x17)
        if b ~= nil and not STOCK(b) then clear(0x49); clear(0x4B)
        elseif self:enabled(ct, s) == 1 then
            if R(s) == nil then local b2 = R(0x17); if b2 == nil or STOCK(b2) then set(s, "%s_KIT00_%s_BUMPER_BADGING_SET", N, side) end end
        else
            local bp = R(s - 1)
            if bp ~= nil then set(s, "%s_KIT%02d_%s_BUMPER_BADGING_SET", N, KIT(bp), side) end
        end
    end
    -- 0x10017080 brakes
    do for _ in next, NOJIT do end
        local b, r = R(0x18), R(0x19)
        if b ~= nil and r == nil then if KIT(b) ~= 0 then set(0x19, "BRAKES_KIT01_FRONT_ROTOR") else set(0x19, "%s_FRONT_ROTOR", N) end end
        if b == nil and r ~= nil then if KIT(r) ~= 0 then set(0x18, "BRAKES_KIT01_FRONT_BRAKE") else set(0x18, "%s_FRONT_BRAKE", N) end end
        local b2 = R(0x18)
        if b2 ~= nil then local k = KIT(b2); if k ~= 0 then set(0x23, "BRAKES_KIT%02d_REAR_BRAKE", k) else set(0x23, "%s_REAR_BRAKE", N) end end
        local r2 = R(0x19)
        if r2 ~= nil then local k = KIT(r2); if k ~= 0 then set(0x24, "BRAKES_KIT%02d_REAR_ROTOR", k) else set(0x24, "%s_REAR_ROTOR", N) end end
    end
    -- 0x10017430 exhaust
    do for _ in next, NOJIT do end
        local rb = R(0x4A)
        if rb ~= nil and STOCK(rb) then
            if db:attr(rb, "USE_EXHAUST_MARKER", 0) == 0 then set(0x2F, "%s_KIT00_EXHAUST", N) end
        else
            local ex = R(0x2F)
            if ex ~= nil and STOCK(ex) and db:attr(ex, "EXHAUST_MARKER", 0) == 0 then set(0x2F, "EXHAUST_STYLE17_LEVEL1") end
        end
        if rb == nil then clear(0x2F) end
    end
    -- 0x100177A0 capped skirt
    if db:solid(bhash(N .. "_KIT00_SKIRT_CAPPED_A")) then
        local rb, sk = R(0x4A), R(0x4F)
        if rb ~= nil and sk ~= nil then
            if STOCK(sk) and not STOCK(rb) then set(0x4F, "%s_KIT00_SKIRT_CAPPED", N)
            elseif STOCK(sk) and STOCK(rb) then set(0x4F, "%s_KIT00_SKIRT", N); set(0x2F, "%s_KIT00_EXHAUST", N) end
            if not STOCK(sk) and STOCK(rb) then clear(0x2F) end
            if not STOCK(rb) and R(0x2F) == nil then set(0x2F, "EXHAUST_STYLE17_LEVEL1") end
        end
    end
    -- 0x100179F0 doors
    if self:enabled(ct, 0x52) == 1 then
        local d = R(0x52)
        if d ~= nil then local k = KIT(d); if k ~= 0 then set(0x52, "%s_KIT%02d_DOOR_RIGHT", N, k) else set(0x53, "%s_DOOR_RIGHT", N) end end
    else
        local b = R(0x17)
        if b ~= nil then
            local k = KIT(b)
            if k ~= 0 then set(0x52, "%s_KITW%02d_DOOR_LEFT", N, k); set(0x53, "%s_KITW%02d_DOOR_RIGHT", N, k)
            else set(0x52, "%s_DOOR_LEFT", N); set(0x53, "%s_DOOR_RIGHT", N) end
        end
    end
    -- 0x10017BE0 generic vinyl
    do for _ in next, NOJIT do end local g = R(0x5E); if g ~= nil and STOCK(g) then clear(0x5E) end end
end
-- 0x10017DD0 (jmp hook at 0x8420F0)
function EC:vf0C(sp, rec, flag) for _ in next, NOJIT do end
    rec = rec or sp.host.session.working
    local db, s, p, ct = self.db, sp.slot, sp.p, rec.cartype
    if p == nil then error("0x10017DD0: no part (0x7C27C0 / 0x7CA040 read through a null part)") end
    local function KIT(q) for _ in next, NOJIT do end return U.toi32(db:attr(q, "A_796C0CB0", 0)) end
    if s == 0x17 and db:attr(p, "A_03B83203", 0) ~= 1 then rec:clear0(ct, 0x48); rec:clear0(ct, 0x4A); rec:clear0(ct, 0x4F) end
    local z = KIT(p) == 0
    if s == 0x18 then local r = rec:installed(0x19); if r ~= nil and (KIT(r) == 0) ~= z then rec:clear0(ct, 0x19) end end
    if s == 0x19 then local r = rec:installed(0x18); if r ~= nil and (KIT(r) == 0) ~= z then rec:clear0(ct, 0x18) end end
    rec:set(s, p, ct, flag)
end
function EC:headlightType(ct) for _ in next, NOJIT do end return self:cfg28(ct) ~= 0 and 5 or 0 end
function EC:setSteer(v) for _ in next, NOJIT do end self.steer = f32(v); self.steerSet = 1 end   -- 0x10016630
-- 0x10018130 (hook 0x83FBF1)
function EC:mainMenu(scr, ct) for _ in next, NOJIT do end
    self:setSteer(self.general.FrontSteerAngle)
    local function add(name, id) for _ in next, NOJIT do end scr:addOption(S.IconOption.new(bhash(name), id, 1, 0)) end
    for i = 0, 11 do for _ in next, NOJIT do end if self:enabled(ct, 0x38 + i) == 1 then add("CUST_MAINMENU_ATTACHMENTS", 5); break end end
    for _, s in ipairs(EC_SPECIAL) do for _ in next, NOJIT do end if self:enabled(ct, s) == 1 then add("CUST_MAINMENU_SPECIALTIES", 6); break end end
    add("CUST_PARTS_WHEELS", 7)
end
-- 0x10018380: {brand, label} pairs, built once
function EC:brands(ct) for _ in next, NOJIT do end
    if self.brandList then return self.brandList end
    local L, db = { { bhash("STOCK"), bhash("COMMON_STOCK") } }, self.db
    local p = db:find(ct, 0x54, 0, nil)
    while p ~= nil do for _ in next, NOJIT do end
        if db:attr(p, "MORPHTARGET_NUM") == 0 then
            local b = u32(db:attr(p, "A_EBB03E66"))
            local label = hashOn("_RIM_BRAND", b)
            local dup = false
            for _, e in ipairs(L) do for _ in next, NOJIT do end if e[1] == b then dup = true; break end end
            if b ~= 0 and not dup then L[#L + 1] = { b, label } end
        end
        p = db:find(ct, 0x54, 0, p)
    end
    self.brandList = L
    return L
end
-- 0x10018520 (hook 0x866074)
function EC:categories(scr) for _ in next, NOJIT do end
    local a, ct = scr.autosculpt, scr.host.session:carType()
    local function add(slot, label) for _ in next, NOJIT do end self:category(scr, ct, slot, a, label) end
    if truthy(a) then
        setLabel(scr.group, 0x663D2A11)
        for _, s in ipairs({ 0x54, 0x4E, 0x48, 0x4A, 0x4F, 0x4D, 0x30, 0x2F, 0x4C }) do for _ in next, NOJIT do end add(s, 0) end
        return
    end
    setLabel(scr.group, 0xAC258B54)
    if self.mode == 0 then for _, s in ipairs({ 0x17, 0x4E, 0x4D, 0x30, 0x4C, 0x1D, 0x49, 0x4B, 0x20, 0x1E, 0x22 }) do for _ in next, NOJIT do end add(s, 0) end end
    if self.mode == 5 then for i = 0, 11 do for _ in next, NOJIT do end add(0x38 + i, 0) end end
    if self.mode == 6 then for _, s in ipairs(EC_SPECIAL) do for _ in next, NOJIT do end add(s, 0) end end
    if self.mode == 7 then for _, e in ipairs(self:brands(ct)) do for _ in next, NOJIT do end add(0x54, e[2]) end end
    if self.mode == 8 then for _, s in ipairs(EC_MODE8) do for _ in next, NOJIT do end add(s, 0) end end
end
-- 0x100182A0(screen, slot, as, label)
function EC:category(scr, ct, slot, as, label) for _ in next, NOJIT do end
    local flags = 0
    if slot == 0x54 then flags = truthy(as) and 0x11 or bit.arshift(lshift(scr.rim, 24), 24) end
    local en = self:enabled(ct, slot)
    if slot == 0x4C and truthy(as) and scr.host.session:a247() == 2 then en = 1 end
    if en ~= 1 then return end
    scr:category(truthy(label) and label or self:header(ct, slot, as), slot, truthy(as) and 1 or 0, flags)
end
function EC:catHash(h) for _ in next, NOJIT do end if self.mode == 7 then return WHEELS_CAT end return u32(h) end
function EC:kitStock(Ss) for _ in next, NOJIT do end local n = u32(Ss:slotName(0x17, 1)); return n == bhash("PART_BODY_00") or n == bhash("PART_BODYKIT_00") end   -- 0x10018AB0
function EC:tips(Ss) for _ in next, NOJIT do end return Ss.page.exhaustTips ~= nil and truthy(Ss.page.exhaustTips()) end   -- 0x10018A60
-- 0x10018B20(slot, pkg)
function EC:subNotice(scr, slot, pkg) for _ in next, NOJIT do end
    local Ss = scr.host.session
    local on = false
    if has({ 0x49, 0x4B, 0x48, 0x4A, 0x4F }, slot) then on = not self:kitStock(Ss) end
    if slot == 0x2F then on = not self:tips(Ss) end
    if on then return scr:notice(1, pkg, nil) end
    return 0
end
-- 0x10018BF0(category hash)
function EC:catNotice(scr, h) for _ in next, NOJIT do end
    local Ss = scr.host.session
    local ct = Ss:carType()
    h = u32(h)
    if h == self:header(ct, 0x2F, 0) and not self:tips(Ss) then return 1 end
    if h == self:header(ct, 0x49, 0) or 1 == self:header(ct, 0x4B, 0) then if not self:kitStock(Ss) then return 1 end end
    if h == self:header(ct, 0x48, 0) or h == self:header(ct, 0x4A, 0) or h == self:header(ct, 0x4F, 0) then if not self:kitStock(Ss) then return 1 end end
    return 0
end
-- 0x10018930(dst, n) (hook 0x84EB1F)
function EC:cameraName(scr) for _ in next, NOJIT do end
    if not truthy(scr.built) or not (scr.f2C4 < 0xA99C60) or not scr.sc.cur then return "" end
    self:setSteer(self.general.FrontSteerAngle)
    local slot, Mo = scr.sc.cur.id, self.mods
    if truthy(Mo.Tires) and slot == 0x46 then self:setSteer(-20.0) end
    if truthy(Mo.Camber) and slot == 0x44 then self:setSteer(0) end
    if truthy(Mo.TrackWidth) and slot == 0x45 then self:setSteer(0) end
    return self:camera(scr.host.session:carType(), slot) or ""
end
-- 0x10018D00(slot, list, carbon, brand, size) (hook 0x85FA37)
function EC:partList(H, slot, carbon, brand, sz) for _ in next, NOJIT do end
    local Ss = H.session
    local db, ct, out = Ss.db, Ss:carType(), {}
    if slot == 0x54 then for _, e in ipairs(self:brands(ct)) do for _ in next, NOJIT do end if e[2] == u32(brand) then brand = e[1]; break end end
    else brand = 0 end
    brand = u32(brand)
    local p = db:find(ct, slot, 0, nil)
    while p ~= nil do for _ in next, NOJIT do end
        local ok = true
        if db:attr(p, "A_03B83203") == 1 then
            if brand ~= 0 and brand ~= bhash("STOCK") then ok = false end
        else
            if has(EC_RESIDENT, slot) and not db:residentA(p) then ok = false
            elseif (slot == 0x18 or slot == 0x19) and not db:has(p, "MAX_LOD") then ok = false
            elseif slot == 0x2F and db:attr(p, "CENTER") == 1 then ok = false
            elseif slot == 0x54 and (db:attr(p, "A_EB0101E2") ~= sz or u32(db:attr(p, "A_EBB03E66")) ~= brand) then ok = false
            elseif db:has(p, "MORPHTARGET_NUM") then ok = false
            else
                local cf = db:attr(p, "CARBONFIBRE") == 1
                if truthy(carbon) then if not cf then ok = false end elseif cf then ok = false end
            end
        end
        if ok then
            if #out + 1 > 0x46 then break end
            out[#out + 1] = S.SelectablePart.new(H, p, slot)
        end
        p = db:find(ct, slot, 0, p)
    end
    return out
end
-- FEObject copy (0x5FF8D0): data, flags, scripts (with their state) and children
local SKIP = { raw = true, children = true, pkg = true, scripts = true, cur = true, ro = true }
local function cloneObj(pkg, src) for _ in next, NOJIT do end
    local o = setmetatable({}, getmetatable(src))
    for k, v in pairs(src) do for _ in next, NOJIT do end if not SKIP[k] then o[k] = U.deepCopy(v) end end
    local raw = {}
    for i, w in ipairs(src.raw) do for _ in next, NOJIT do end raw[i] = w end
    o.raw = raw
    o.scripts = U.deepCopy(src.scripts)
    o.cur = nil
    if src.cur then local i = idx(src.scripts, src.cur); if i >= 0 then o.cur = o.scripts[i + 1] end end
    o.ro = nil; o.pkg = pkg
    o.children = {}
    for i, c in ipairs(src.children) do for _ in next, NOJIT do end o.children[i] = cloneObj(pkg, c) end
    return o
end
S.cloneObj = cloneObj
-- 0x100193F0 (hook 0x600564): FeCustomizeParts.fng gets OPTION_13..OPTION_50 (copies of OPTION_12)
function EC:packageLoaded(pkg) for _ in next, NOJIT do end
    if pkg.name ~= "FeCustomizeParts.fng" then return end
    local src = findObj(pkg, bhash("OPTION_12"))
    if not src then return end
    local par
    for _, o in ipairs(pkg.objects) do for _ in next, NOJIT do end if o.children and idx(o.children, src) >= 0 then par = o; break end end
    local sib = par and par.children or pkg.roots
    local function flat(o, out) for _ in next, NOJIT do end out = out or {}; out[#out + 1] = o; for _, c in ipairs(o.children) do for _ in next, NOJIT do end flat(c, out) end; return out end
    for k = 13, 0x32 do for _ in next, NOJIT do end
        local c = cloneObj(pkg, src)
        c.hash = bhash("OPTION_" .. k)
        table.insert(sib, idx(sib, src) + 2, c)
        local at = idx(pkg.objects, src) + #flat(src)
        for j, x in ipairs(flat(c)) do for _ in next, NOJIT do end table.insert(pkg.objects, at + j, x) end
    end
end

-- ================================================================== host
-- packages with a factory in the game's table 0xA5E230 (rows with factory 0 get no screen)
local GAME_FACTORY = {}
for _, n in ipairs({ "FeMainMenu.fng", "FeMainMenu_Sub.fng", "FeIconScroller.fng", "FeArrayScroller.fng", "FeMenuScreen.fng", "FeWidgetMenu.fng", "FeTextScroller.fng",
    "FeWidgetScroller.fng", "FePauseMain.fng", "FePauseOptionsMain.fng", "Credits.fng", "WorldMapMain.fng", "FeWorldMapQuickList.fng", "Fe_WorldMap_World_View.fng",
    "Fe_WorldMap_DefenceRace.fng", "Fe_WorldMap_RandomEncounter.fng", "Fe_WorldMap_Acquisitions.fng", "FeSmsMailbox.fng", "FeSmsMessage.fng", "ControllerUnplugged.fng",
    "FeCrewLogo.fng", "FeCarClassSelect.fng", "FeCrewManagement.fng", "FeBonusCards.fng", "FeGameOver.fng", "FeGameWon.fng", "FeCrewCar.fng", "FeCustomizeMain.fng",
    "FeCustomizeVisuals.fng", "FeCustomizeParts.fng", "FeCustomizePerformance.fng", "FePerformanceSlider.fng", "FEAutosculptFrontBumper.fng", "FEAutosculptRearBumper.fng",
    "FEAutosculptSkirt.fng", "FEAutosculptExhaust.fng", "FEAutosculptHood.fng", "FEAutosculptRoof.fng", "FEAutosculptSpoiler.fng", "FEAutosculptWheel.fng",
    "FEAutosculptTop.fng", "FeVisualWindowTint.fng", "FeVisualRideHeight.fng", "UI_DebugCarCustomize.fng", "FeMyCarsManager.fng", "FeShowcase.fng",
    "FeLayerManagement.fng", "FeVinylSelection.fng", "FeColourChooser.fng", "FeCrewLogoColourChooser.fng", "FeVinylTransform.fng", "FeCustomizeAutozone.fng",
    "FeOptionsScreen.fng", "FEJukebox.fng", "Options_PC_Controller.fng", "FeQuickRaceOptions.fng", "FePressStart.fng", "FeStatisticsStatsListing.fng",
    "FeRaceStatistics.fng", "FeChallengeSeries.fng", "FeGarageMain.fng", "FeDialog.fng", "EA_Trax.fng", "Chyron_IG.fng", "Keyboard.fng", "Keyboard_PS3.fng",
    "FeComingSoonM2.fng", "FePhotoMode.fng", "FeComingSoonM3.fng", "FEAnyMovie.fng", "FESubtitler.fng", "FeRewardCard.fng", "FeCarSelect.fng",
    "FeQuickRaceWingman.fng", "FeChyron.fng", "FeBlackScreen.fng", "FeBackdrop.fng", "LS_Splash.fng", "WS_LS_Splash.fng", "DEMO_SPLASH.fng", "DEMO_PSA.fng",
    "Loading_Tips.fng", "LS_LangSelect.fng", "Loading.fng", "FePostRaceResults.fng", "FePostStages.fng", "FEPostPursuitRewards.fng", "FeBusted.fng",
    "BUSTED_OVERLAY.fng", "FeSaveGhostDialog.fng", "MC_List.fng", "FEPCOnlineLogin.fng", "FEPCOnlineCreateAccount.fng", "FEPCOnlineCDKey.fng",
    "FEPCOnlineAccountTaken.fng", "FEPCOnlineForgotAccount.fng", "FeOnlineChatDialog.fng", "FeOnlineMessenger.fng", "FeOnlineMessengerUserPopup.fng",
    "FeOnlineMessengerChatPopup.fng", "FeOnlineMessengerInvitePopup.fng", "FeOnlineFeedback.fng", "FeOnlineDisconnect.fng", "FEOnlineTOS.fng",
    "FeOnlineGameType.fng", "FeOnlineGameRoom.fng", "FeGameRoomPlayerDetails.fng", "FeGameRoomEditSettings.fng", "FeOnlineLeaderboard.fng",
    "FeOnlinePlayerStats.fng" }) do for _ in next, NOJIT do end GAME_FACTORY[n] = true end
-- factory table 0xA5E230 (rows ported so far)
local FACTORY = {
    ["FeCustomizeMain.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeCustomizeMain.new(h, a) end,
    ["FeCustomizeVisuals.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeCustomizeVisuals.new(h, a) end,
    ["FeVisualWindowTint.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeVisualWindowTint.new(h, a) end,
    ["FeCustomizeParts.fng"] = function(h, a) for _ in next, NOJIT do end
        if h.carSelect then return S.CarSelectScreen.new(h, a) end
        if h.radioSelect then return S.RadioScreen.new(h, a) end
        return S.FeCustomizeParts.new(h, a)
    end,
    ["FeVisualRideHeight.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeVisualRideHeight.new(h, a) end,
    ["FeCustomizePerformance.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeCustomizePerformance.new(h, a) end,
    ["FePerformanceSlider.fng"] = function(h, a) for _ in next, NOJIT do end return S.FePerformanceSlider.new(h, a) end,
    ["FeDialog.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeDialog.new(h, a) end,
    ["FeColourChooser.fng"] = function(h, a) for _ in next, NOJIT do end return S.colourChooserFactory(h, a) end,
    ["FeLayerManagement.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeLayerManagement.new(h, a) end,
    ["FeVinylSelection.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeVinylSelection.new(h, a) end,
    ["FeVinylTransform.fng"] = function(h, a) for _ in next, NOJIT do end return S.FeVinylTransform.new(h, a) end,
}
for _, n in ipairs({ "FeAutosculptExhaust.fng", "FeAutosculptSpoiler.fng", "FeAutosculptFrontBumper.fng", "FeAutosculptRearBumper.fng", "FeAutosculptTop.fng",
    "FeAutosculptRoof.fng", "FeAutosculptHood.fng", "FeAutosculptSkirt.fng", "FeAutosculptWheel.fng" }) do for _ in next, NOJIT do end
    FACTORY[n] = function(h, a) for _ in next, NOJIT do end return S.FeAutosculpt.new(h, a) end
end
S.FACTORY, S.GAME_FACTORY = FACTORY, GAME_FACTORY

local GLYPH = { [0] = "L1", "LEFT_ANALOG", "R1", "TRIANGLE", "CIRCLE", "CROSS", "SQUARE", "DPAD_UP", "DPAD_LEFT", "DPAD_RIGHT", "DPAD_DOWN", "L2", "R2",
    "SELECT", "RIGHT_ANALOG_UP", "RIGHT_ANALOG_DOWN", "START", "RIGHT_ANALOG", "R3", "L1_LOADING", "R1_LOADING", "L3", "PC_KEY_ESC", "PC_KEY_SPC", "R3", "PC_KEY_M" }

local H = S.class()
S.Host = H
function H.new(E, ctx) for _ in next, NOJIT do end
    local self = setmetatable({ E = E, ctx = ctx }, H)
    self.vars = ctx.vars; self.session = ctx.session
    E.client.geom = { rect = S.objRect, topLeft = S.topLeft }
    self.ec = ctx.ec
    if self.session then self.session.ec = self.ec end
    if self.ec then E.onPackageLoaded = function(pkg) for _ in next, NOJIT do end self.ec:packageLoaded(pkg) end end
    -- no shopping cart (PORT_EXCEPTIONS 17): SHOPPING CART (0xA68FFC6D) and its help (0xEE40DA4F) become the port's exit
    local SD = E.data.strings
    local PS = { Frontend = { a68ffc6d = "EXIT" }, Global = { ee40da4f = "Exit Menu" } }
    local own = {}
    for sl, t in pairs(SD) do for _ in next, NOJIT do end
        if PS[sl] then
            local c = {}
            for k, v in pairs(t) do for _ in next, NOJIT do end c[k] = v end
            for k, v in pairs(PS[sl]) do for _ in next, NOJIT do end c[k] = v end
            own[sl] = c
        else own[sl] = t end
    end
    local D = {}
    for k, v in pairs(E.data) do for _ in next, NOJIT do end D[k] = v end
    D.strings = own
    E.data = D
    self.slots = E.data.languageSlots or { "Global", "Frontend" }
    self._str = S.makeStrings(E.data.strings, self.slots)
    E.screensHost = self
    self.index = S.IndexTable.new()
    self.records = {}; self.recOrder = {}
    self.padIndex = 0; self.ticks = 0; self.seed = 0x12345678
    self.g_a99560 = 0; self.g_bbaaa5 = 0
    self.parts = nil; self.colour = nil; self.autosculpt = nil; self.asManager = nil; self.dialogScreen = nil; self.dialogReq = nil
    self.varStore = {}
    self.profile = ctx.profile or { b29488 = 0, b29489 = 0 }
    self.stats = {}
    ctx.session.asManager = function() for _ in next, NOJIT do end return self.asManager end
    ctx.session.view.host = self
    self.perf = nil; self.perfSlider = nil; self.layers = nil; self.vinylSel = nil; self.vinylColour = nil; self.transform = nil
    self.highlight = { b74db0 = 0, b74db1 = 0, a7a020 = 0, b74db4 = 0 }
    self.root = S.Manager.new(self, nil, 0)
    self.root.vf34 = function(_, n) for _ in next, NOJIT do end if ctx.onExit then ctx.onExit(n) end end
    self.root.optionSelected = function(_, id, fl) for _ in next, NOJIT do end                     -- 0x589140
        local m = self.root:active()
        m.optStack[#m.optStack + 1] = { state = m.state, id = id }
        m:vf74(id, fl)
    end
    local C = E.client
    C.createScreen = function(pkg) for _ in next, NOJIT do end self:createScreen(pkg) end
    C.packageClosing = function(pkg) for _ in next, NOJIT do end self:closeScreen(pkg) end
    C.onMessage = function(k, msg, o, ctl, pkg) for _ in next, NOJIT do end
        if k == "client" then self:clientMessage(msg, o, ctl, pkg) elseif k == "client2" then self:soundMessage(msg, pkg) end
    end
    return self
end
function H:str(h) for _ in next, NOJIT do end return self._str(h) end
-- 0x588F20: a label's language string (UTF-16 codes; nil when absent)
function H:label(h) for _ in next, NOJIT do end
    local Sd = self.E.data.strings
    local k = string.format("%08x", u32(h))
    for _, sl in ipairs(self.slots) do for _ in next, NOJIT do end
        local t = Sd[sl]
        if t then local v = U.key(t, k); if v ~= nil then return FE.codes(v) end end
    end
    return nil
end
function H:recordOf(name) for _ in next, NOJIT do end
    local r = self.records[name]
    if not r then r = { param = 0 }; self.records[name] = r; self.recOrder[#self.recOrder + 1] = name end
    return r
end
-- client vf1C 0x5982B0 -> 0x591D10 -> 0x586420 (the FE sound index)
function H:soundMessage(msg, pkg) for _ in next, NOJIT do end
    local r = pkg and self.records[pkg.name] or nil
    if not r or r.pkg ~= pkg or not r.screen then return end
    msg = u32(msg)
    local T = self.ctx.feSounds
    local i = -1
    if T then for _, e in ipairs(T) do for _ in next, NOJIT do end if u32(e[1]) == msg then i = e[2]; break end end end
    i = self.root:active():vf68(msg, i)
    local sc = r.screen
    if sc.vf8sound then i = sc:vf8sound(msg, i) end
    -- PORT_EXCEPTIONS 23: the intro "thunk" only on the menu's first screen
    if msg == 0x49DD97A5 and i ~= -1 then if truthy(self.introPlayed) or self.ctx.introPlayed then i = -1 else self.introPlayed = 1 end end
    if i ~= -1 and self.ctx.onSound then self.ctx.onSound(i, msg) end
end
function H:onlineState() for _ in next, NOJIT do end return 0 end
function H:exitMenu() for _ in next, NOJIT do end self.session:refresh(); if self.ctx.onExit then self.ctx.onExit(-2) end end
function H:setVar(k, v) for _ in next, NOJIT do end self.varStore[k] = v; if self.vars.set then self.vars:set(k, v) end end   -- 0x4A0530
function H:clock() for _ in next, NOJIT do end if self.ctx.clock then return self.ctx.clock() end return self.ticks * TICK end
function H:clockSeconds(start) for _ in next, NOJIT do end return f32(self:clock() - start) end
function H:careerStat(i, n) for _ in next, NOJIT do end if i < 0 or i > 0x49 then return end; self.stats[i] = (self.stats[i] or 0) + n end
-- 0x5CDEA0(text, b1, b2, b3) -> 0x5C9C80 / 0x5C58B0
function H:dialog(text, b1, b2, b3) for _ in next, NOJIT do end
    local btn = {}
    for _, x in ipairs({ b1 or false, b2 or false, b3 or false }) do for _ in next, NOJIT do end if x then btn[#btn + 1] = x end end
    self.dialogReq = { custom = 0, text = text, buttons = btn }
    if self.dialogScreen then self.dialogScreen:setup(); return end
    self:registryParam("FeDialog.fng", 0)
    self.E:showPackage("FeDialog.fng", self:padMask())
end
-- 0x5984B0(msg, package name, target, ctl)
function H:sendNamed(msg, name, target, ctl) for _ in next, NOJIT do end
    if name == nil then for _, p in ipairs(self.E.packages) do for _ in next, NOJIT do end self.E:send(msg, nil, p, target, 0) end; return end
    for _, p in ipairs(self.E.packages) do for _ in next, NOJIT do end if p.name == name then self.E:send(msg, nil, p, target, ctl); return end end
end
-- 0x46DB30 bRandom(n)
function H:rand(n) for _ in next, NOJIT do end
    if n == 0 then return 0 end
    local r = u32(self.seed) % u32(n)
    local a = u32(bxor(self.seed, 0x1D872B41))
    local b = u32(bxor(rshift(a, 5), a))
    self.seed = u32(bxor(lshift(b, 0x1B), b, a))
    return r
end
function H:pauseHook() for _ in next, NOJIT do end return 0 end
-- 0x5792A0(n)
function H:g5792A0(n) for _ in next, NOJIT do end
    local m = self.root
    if m:vf50(n) then return 1 end
    m = m.child
    while m and m.kind ~= -1 do for _ in next, NOJIT do end if m:vf50(n) then return 1 end; m = m.child end
    return 0
end
function H:glyph(n) for _ in next, NOJIT do end return bhash(GLYPH[n]) end            -- 0x5864E0
function H:padMask() for _ in next, NOJIT do end                                       -- 0x584160
    local c = self.padIndex
    if c == 0 then return 1 elseif c == 1 then return 2 elseif c == 2 then return 4 elseif c == 3 then return 8 end
    return 0xFF
end
function H:registryParam(name, v) for _ in next, NOJIT do end self:recordOf(name).param = v end
-- 0x585780 from client vf0xC
function H:createScreen(pkg) for _ in next, NOJIT do end
    local r = self:recordOf(pkg.name)
    r.pkg = pkg
    local f = FACTORY[pkg.name]
    if not f then
        if GAME_FACTORY[pkg.name] then notPorted("screen class of " .. pkg.name .. " (factory table 0xA5E230)") end
        r.screen = nil; return
    end
    r.screen = f(self, { name = pkg.name, pkg = pkg, param = r.param })
    if r.screen and not truthy(pkg.p18) and pkg.priority < 100 then self:register(r.screen) end
end
-- 0x579880 (on the root)
function H:register(screen) for _ in next, NOJIT do end
    local m = self.root
    m.screens = m.screens + 1
    while m.child and m.child.kind ~= -1 do for _ in next, NOJIT do end m = m.child; m.screens = m.screens + 1 end
    m:vfFC(); m:vf20(screen)
end
-- 0x5798E0 (from the screen dtor)
function H:unregister(screen) for _ in next, NOJIT do end
    local m = self.root
    repeat for _ in next, NOJIT do end
        if screen.fpkg.savedMask ~= 0 and m.screens > 0 then m.screens = m.screens - 1 end
        m = m.child
    until not (m and m.kind ~= -1)
end
-- client vf10 0x5BB3D0 -> 0x5B0AB0
function H:closeScreen(pkg) for _ in next, NOJIT do end
    local r = self.records[pkg.name]
    if not r or r.pkg ~= pkg then return end
    if r.screen then
        local reg = not truthy(pkg.p18) and pkg.priority < 100
        r.screen:destroy()
        r.screen = nil
        if reg then local a = self.root:active(); a:vf100(); a:transitionDone() end
    end
    r.pkg = nil
end
-- 0x59B0D0(msg)
function H:exitScreens(msg) for _ in next, NOJIT do end
    local top = self.E:topWithMask()
    if top then self.E:send(msg, nil, top, FE.T_PKG, 0xFF); self.E:send(msg, nil, top, FE.T_CLIENT, 0xFF); return end
    local a = self.root:active()
    a:vf48(); self:popScreens(1)
end
-- 0x5840F0(n)
function H:popScreens(n) for _ in next, NOJIT do end
    local st = self:stacked()
    local k = (n < 1 or st < n) and st or n
    while k > 0 do for _ in next, NOJIT do end k = k - 1; self.E:popPackage() end
end
-- 0x5EC010(100)
function H:stacked() for _ in next, NOJIT do end
    local c = 0
    for _, p in ipairs(self.E.packages) do for _ in next, NOJIT do end if p.priority < 100 then c = c + 1 end end
    for _, op in ipairs(self.E.pkgOps) do for _ in next, NOJIT do end
        if c == 0 and band(op.flags, 3) ~= 0 then c = 1
        elseif band(op.flags, 2) ~= 0 then c = c + 1
        elseif band(op.flags, 1) ~= 0 then c = c - 1 end
    end
    return c
end
-- client vf18 0x5BB350
function H:clientMessage(msg, o, ctl, pkg) for _ in next, NOJIT do end
    if msg == 0x05922615 or msg == 0x7E4D1288 then return end
    local r = pkg and self.records[pkg.name] or nil
    if r and r.pkg == pkg and r.screen then r.screen:message(msg, o, ctl, pkg) end
end
local function eachScreen(self, msg) for _ in next, NOJIT do end
    local list = {}
    for _, n in ipairs(self.recOrder) do for _ in next, NOJIT do end list[#list + 1] = self.records[n] end
    for _, r in ipairs(list) do for _ in next, NOJIT do end if r.screen and r.pkg then r.screen:message(msg, nil, 0, r.pkg) end end
end
-- 0x5BB510: engine tick, then 0xC98356BA to every screen
function H:frame(dt) for _ in next, NOJIT do end
    self.dt = f32(dt)
    self.ticks = self.ticks + trunc(self.dt * 4000.0 + 0.5)
    self.E:tick(trunc(self.dt * 1200.0))
    local ms = self.E.mouseSource and self.E.mouseSource() or nil
    if ms then
        local L = self.lastMouse or { x = ms.x, y = ms.y, left = false, right = false }
        local active = ms.x ~= L.x or ms.y ~= L.y or U.toi32(ms.wheel or 0) ~= 0 or (not not ms.left) ~= L.left or (not not ms.right) ~= L.right
        self.lastMouse = { x = ms.x, y = ms.y, left = not not ms.left, right = not not ms.right }
        if active then eachScreen(self, 0x9803F6E2) end
    end
    eachScreen(self, 0xC98356BA)
    self.session:tick(self.dt)
end
-- entering the customize flow as FEMyCarsStateManager vf74 does (0x863F80, state 0xE)
function H:enterCustomize(state) for _ in next, NOJIT do end
    local m = S.CustomizeManager.new(self, self.root, 0)
    self.root.prev = self.root.state; self.root.state = state; self.root:vf114()
    self.root.child = m; self.root:vf30(); m:vf1C()
    return m
end
end
