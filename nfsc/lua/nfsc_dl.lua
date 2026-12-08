--@name NFSC downloads
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- The chip's download scheduler (user 2026-12-06: downloads were too slow). Starfall lets a player run 3 http.get at
-- once; the old code asked for one file at a time, when the code that needed it ran. This keeps every slot busy:
--   * hosted files are LZMA chunks <file>.<i>.lz of <= CHUNK raw bytes, described by <dir>/_m.json
--     {"name": [rawSize, nChunks, sha1[:8], mode]} (tools/pack_hosted.py; mode 1 = stored as is). A file without a
--     manifest entry (or a directory without a manifest) is fetched raw from BASE .. file as before;
--   * every wanted file queues all its chunks at once, in priority order: 0 = needed now (want), 1 = this car's set,
--     2 = background (the menu, other sounds); get() on a queued file raises its priority;
--   * a finished file is joined one chunk a frame (bit.decompress, gated by the CPU budget: o.mayBig / o.big);
--   * non-owners keep every chunk in Starfall's temp storage under nfsc_<sha1[:8]>_<i>.dat (the name carries the
--     file's hash: a changed file never matches an old entry), read back instead of downloading.
-- Not-found (404) fails at once; any other failure retries TRIES times, RETRY_AFTER s apart (growing).
-- o: {base, store (the arrived table), cache (fn -> bool: non-owner with file.writeTemp), say, mayBig, big, busy (fn: true while the sound writer needs the
--     temp quota), tries, retryAfter}

local M = {}
M.__index = M

local CHUNK = 2000000                -- raw bytes per chunk (tools/pack_hosted.py CHUNK)
local CHUNK_MAX = CHUNK + 64         -- what bit.decompress may return for one chunk
local CACHE_BYTES, CACHE_FILES = 40e6, 120    -- of Starfall's 64 MB / 256 files per player: the rest is the sounds'

function M.new(o) for _ in next, NOJIT do end
    o.tries = o.tries or 3
    o.retryAfter = o.retryAfter or 5
    return setmetatable({ o = o, store = o.store, ent = {}, mf = {}, queue = {}, writes = {}, failed = {}, peak = 0,
        cached = 0, cachedFiles = 0, sent = 0, hit = 0 }, M)
end

-- the file's bytes, nil while it downloads, false once it failed. prio: see the header; quiet: a failure isn't said
-- (an optional file)
function M:get(F, prio, quiet) for _ in next, NOJIT do end
    local s = self.store[F]
    if s then return s end
    if self.failed[F] then return false end
    local e = self.ent[F]
    if not e then self:open(F, prio or 0, quiet)
    elseif (prio or 0) < e.prio then
        e.prio = prio or 0
        for _, j in ipairs(self.queue) do for _ in next, NOJIT do end if j.F == F then j.prio = e.prio end end
    end
    return nil
end

function M:open(F, prio, quiet) for _ in next, NOJIT do end
    local dir, name = string.match(F, "^(.*/)([^/]+)$")
    if not dir then dir, name = "", F end
    local e = { F = F, dir = dir, name = name, prio = prio, fresh = {}, bad = 0, quiet = quiet }
    self.ent[F] = e
    local m = self.mf[dir]
    if m == nil then
        self.mf[dir] = "wait"
        self.queue[#self.queue + 1] = { kind = "m", dir = dir, url = self.o.base .. dir .. "_m.json", prio = 0, tries = 0, at = 0 }
    elseif m ~= "wait" then
        self:start(e)
    end
end

local function chunkName(e, i) for _ in next, NOJIT do end return "nfsc_" .. e.hash .. "_" .. i .. ".dat" end

-- the manifest is known (a table, or false = none): queue the file's chunks, cached ones read at once
function M:start(e) for _ in next, NOJIT do end
    local m = self.mf[e.dir]
    local d = m and m[e.name]
    if not d then
        e.mode = nil
        self.queue[#self.queue + 1] = { kind = "raw", F = e.F, url = self.o.base .. e.F, prio = e.prio, tries = 0, at = 0 }
        return
    end
    e.size, e.n, e.hash, e.mode = d[1], d[2], d[3], d[4]
    if e.mode == 2 then                                 -- a small file inside a bundle (<dir>/_b<k>, itself an ordinary entry)
        e.bundle, e.off = e.dir .. d[5], d[6]
        self:get(e.bundle, e.prio)
        return
    end
    e.chunks, e.parts, e.got, e.ji = {}, {}, 0, 0
    local useCache = self.o.cache() and string.sub(e.F, 1, 4) ~= "snd/"
    for i = 0, e.n - 1 do for _ in next, NOJIT do end
        local c = useCache and not e.nocache and file.readTemp(chunkName(e, i)) or nil
        if c then
            e.chunks[i] = c; e.got = e.got + 1; self.hit = self.hit + 1
        else
            self.queue[#self.queue + 1] = { kind = "c", F = e.F, i = i, url = self.o.base .. e.F .. "." .. i .. ".lz", prio = e.prio, tries = 0, at = 0 }
        end
    end
end

function M:dropJobs(F) for _ in next, NOJIT do end
    local q, n = self.queue, 0
    for k = 1, #q do for _ in next, NOJIT do end
        local j = q[k]
        if j.F ~= F then n = n + 1; q[n] = j end
    end
    for k = #q, n + 1, -1 do for _ in next, NOJIT do end q[k] = nil end
end

-- files no longer wanted (the old car's after a car change): every file named F, or starting with F when prefix is
-- true, loses its queued requests, its entry and its bytes (a request still in flight finds no entry and is dropped)
function M:forget(F, prefix) for _ in next, NOJIT do end
    local n = #F
    local function hit(f) for _ in next, NOJIT do end return f ~= nil and (f == F or (prefix and string.sub(f, 1, n) == F)) end
    for f in pairs(self.ent) do for _ in next, NOJIT do end if hit(f) then self.ent[f] = nil end end
    for f in pairs(self.store) do for _ in next, NOJIT do end if hit(f) then self.store[f] = nil end end
    local q, k = self.queue, 0
    for i = 1, #q do for _ in next, NOJIT do end local j = q[i]; if not hit(j.F) then k = k + 1; q[k] = j end end
    for i = #q, k + 1, -1 do for _ in next, NOJIT do end q[i] = nil end
end
-- the chip is going: nothing more is fetched or kept
function M:clear() for _ in next, NOJIT do end
    self.ent, self.queue, self.writes, self.mf = {}, {}, {}, {}
    for f in pairs(self.store) do for _ in next, NOJIT do end self.store[f] = nil end
end

function M:fail(F, why) for _ in next, NOJIT do end
    local e = self.ent[F]
    self.failed[F] = true
    self.ent[F] = nil
    self:dropJobs(F)
    if not (e and e.quiet) then self.o.say(F .. " didn't download: " .. tostring(why)) end
end

function M:finish(e, body) for _ in next, NOJIT do end
    self.store[e.F] = body
    self.ent[e.F] = nil
end

-- a request that came back
function M:arrive(j, body) for _ in next, NOJIT do end
    if j.kind == "m" then
        local ok, t = pcall(json.decode, body, true)
        local m = ok and type(t) == "table" and t or false
        self.mf[j.dir] = m
        if m then                                       -- the directory's bundles download whole, at the best priority wanted here
            local best
            for _, e in pairs(self.ent) do for _ in next, NOJIT do end if e.dir == j.dir and (best == nil or e.prio < best) then best = e.prio end end
            for name in pairs(m) do for _ in next, NOJIT do end if string.sub(name, 1, 2) == "_b" then self:get(j.dir .. name, best or 1) end end
        end
        for _, e in pairs(self.ent) do for _ in next, NOJIT do end if e.dir == j.dir and e.chunks == nil and e.mode == nil then self:start(e) end end
    elseif j.kind == "raw" then
        local e = self.ent[j.F]
        if e then self:finish(e, body) end
    else
        local e = self.ent[j.F]
        if not e or e.chunks[j.i] then return end
        e.chunks[j.i] = body; e.got = e.got + 1; e.fresh[j.i] = true
        if self.o.cache() and string.sub(e.F, 1, 4) ~= "snd/" and self.cached < CACHE_BYTES and self.cachedFiles < CACHE_FILES then
            self.writes[#self.writes + 1] = { name = chunkName(e, j.i), data = body }
            self.cached = self.cached + #body; self.cachedFiles = self.cachedFiles + 1
        end
    end
end

function M:retry(j, why) for _ in next, NOJIT do end
    if j.kind ~= "m" and not self.ent[j.F] then return end      -- (the file failed or was redone meanwhile)
    j.tries = j.tries + 1
    if j.tries >= self.o.tries or why == 404 then
        if j.kind == "m" then
            self.mf[j.dir] = false                         -- no manifest: the files here are raw
            for _, e in pairs(self.ent) do for _ in next, NOJIT do end if e.dir == j.dir and e.chunks == nil and e.mode == nil then self:start(e) end end
        else
            self:fail(j.F, why)
        end
        return
    end
    j.at = timer.realtime() + self.o.retryAfter * j.tries
    self.queue[#self.queue + 1] = j
end

function M:send(j) for _ in next, NOJIT do end
    if not hasPermission("http.get", j.url) then return false end
    self.sent = self.sent + 1
    local ok = pcall(http.get, j.url, function(body, _, _, code) for _ in next, NOJIT do end
        if code == 200 then self:arrive(j, body) else self:retry(j, code) end
    end, function(reason) for _ in next, NOJIT do end self:retry(j, reason) end)
    if not ok then j.tries = self.o.tries; self:retry(j, "http.get refused") end
    local active = (http.getActiveRequests and http.getActiveRequests()) or 0
    if active > self.peak then self.peak = active end
    return true
end

-- the next job: lowest prio number, then the oldest
function M:pick(now) for _ in next, NOJIT do end
    local q, best, bk = self.queue, nil, nil
    for k = 1, #q do for _ in next, NOJIT do end
        local j = q[k]
        if j.at <= now and (best == nil or j.prio < best.prio) then best, bk = j, k end
    end
    if bk then table.remove(q, bk) end
    return best
end

-- the files whose chunks are all here: one chunk joined a frame
function M:join() for _ in next, NOJIT do end
    for F, e in pairs(self.ent) do for _ in next, NOJIT do end
        if e.bundle then
            local b = self.store[e.bundle]
            if b then self:finish(e, string.sub(b, e.off + 1, e.off + e.size))
            elseif self.failed[e.bundle] then self:fail(F, "its bundle " .. e.bundle) end
        elseif e.chunks and e.got == e.n then
            local i = e.ji
            local c = e.chunks[i]
            local raw
            if e.mode == 1 then
                raw = c
            else
                local want = math.min(CHUNK, e.size - i * CHUNK)
                if not self.o.mayBig("lzma", want) then return end
                raw = self.o.big("lzma", want, bit.decompress, c, CHUNK_MAX)
            end
            if raw then
                e.parts[i + 1] = raw; e.chunks[i] = nil; e.ji = i + 1
                if e.ji == e.n then
                    local body = e.n == 1 and raw or table.concat(e.parts)
                    if #body == e.size then self:finish(e, body)
                    else self:redo(e, "size " .. #body .. " ~= " .. e.size) end
                end
            else
                self:redo(e, "chunk " .. i .. " didn't decompress")
            end
            return
        end
    end
end

-- a file that didn't join (a bad cache entry, a bad download): fetch all its chunks again, not from the cache
function M:redo(e, why) for _ in next, NOJIT do end
    e.bad = e.bad + 1
    if e.bad >= self.o.tries then self:fail(e.F, why); return end
    self.o.say(e.F .. ": " .. why .. ", downloading again")
    self.ent[e.F] = nil
    self:dropJobs(e.F)
    local n = { F = e.F, dir = e.dir, name = e.name, prio = e.prio, fresh = {}, bad = e.bad, nocache = true }
    self.ent[e.F] = n
    self:start(n)
end

function M:flush() for _ in next, NOJIT do end
    local w = self.writes[1]
    if not w then return end
    if self.o.busy and self.o.busy() then return end
    if file.getWriteTempBurstBytes() < #w.data then return end
    table.remove(self.writes, 1)
    pcall(file.writeTemp, w.name, w.data)
end

-- every think: fill the free http slots, join one chunk, write one cache entry
function M:pump() for _ in next, NOJIT do end
    if #self.queue == 0 and next(self.ent) == nil and #self.writes == 0 then return end
    local now = timer.realtime()
    while #self.queue > 0 and http.canRequest() do for _ in next, NOJIT do end
        local j = self:pick(now)
        if not j then break end
        if not self:send(j) then j.at = now + 2; self.queue[#self.queue + 1] = j; break end
    end
    self:join()
    self:flush()
end

return M
