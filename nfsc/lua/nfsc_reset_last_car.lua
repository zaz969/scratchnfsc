--@name NFSC last car reset
--@client
NOJIT = NOJIT or {}   -- (sf_build.py: the empty table the JIT markers loop over)
-- Run as the local chip owner after stopping the active NFSC chip.
-- Updates only nfsc_save.dat's last-car field; saved setup records stay unchanged.

local SAVE_FILE, SAVE_MAGIC, TARGET_CAR = "nfsc_save.dat", "NFSCSV1", "240sx"

if player() ~= owner() then return end

local function readU16(data, pos) for _ in next, NOJIT do end
    local low, high = string.byte(data, pos, pos + 1)
    if low == nil or high == nil then return nil end
    return low + high * 256, pos + 2
end

local function fits(data, pos, length) for _ in next, NOJIT do end
    return pos + length <= #data + 1
end

local function inspectSave(data) for _ in next, NOJIT do end
    if string.sub(data, 1, #SAVE_MAGIC) ~= SAVE_MAGIC then
        return false, "unrecognized save format"
    end

    local lengthPos = #SAVE_MAGIC + 1
    local carLength = string.byte(data, lengthPos)
    if carLength == nil then return false, "truncated last-car length" end

    local countPos = lengthPos + 1 + carLength
    local count = string.byte(data, countPos)
    if count == nil then return false, "truncated save header" end

    local pos = countPos + 1
    for _ = 1, count do for _ in next, NOJIT do end
        local nameLength = string.byte(data, pos)
        if nameLength == nil then return false, "truncated record name length" end
        pos = pos + 1
        if not fits(data, pos, nameLength) then return false, "truncated record name" end
        pos = pos + nameLength

        local lookLength, nextPos = readU16(data, pos)
        if lookLength == nil then return false, "truncated look length" end
        pos = nextPos
        if not fits(data, pos, lookLength) then return false, "truncated look data" end
        pos = pos + lookLength

        local recordLength
        recordLength, nextPos = readU16(data, pos)
        if recordLength == nil then return false, "truncated record length" end
        pos = nextPos
        if not fits(data, pos, recordLength) then return false, "truncated record data" end
        pos = pos + recordLength
    end

    if pos ~= #data + 1 then return false, "unexpected trailing data" end
    return true, string.sub(data, lengthPos + 1, countPos - 1), countPos
end

if not hasPermission("file.read", SAVE_FILE) then
    print("NFSC reset: grant file.read for " .. SAVE_FILE .. " and run this chip again.")
    return
end

local readOK, oldData = pcall(file.read, SAVE_FILE)
if not readOK then
    print("NFSC reset: couldn't read " .. SAVE_FILE .. ": " .. tostring(oldData))
    return
end

local newData
if oldData == nil then
    newData = SAVE_MAGIC .. string.char(#TARGET_CAR) .. TARGET_CAR .. string.char(0)
elseif type(oldData) ~= "string" then
    print("NFSC reset: " .. SAVE_FILE .. " did not contain a readable save; no changes made.")
    return
else
    local valid, currentCar, countPos = inspectSave(oldData)
    if not valid then
        print("NFSC reset: " .. currentCar .. "; no changes made.")
        return
    end
    if currentCar == TARGET_CAR then
        print("NFSC reset: last chosen car is already 240sx.")
        return
    end
    newData = SAVE_MAGIC .. string.char(#TARGET_CAR) .. TARGET_CAR .. string.sub(oldData, countPos)
end

if not hasPermission("file.write", SAVE_FILE) then
    print("NFSC reset: grant file.write for " .. SAVE_FILE .. " and run this chip again.")
    return
end

local writeOK, writeResult = pcall(file.write, SAVE_FILE, newData)
if not writeOK then
    print("NFSC reset: couldn't write " .. SAVE_FILE .. ": " .. tostring(writeResult))
    return
end
if writeResult == false then
    print("NFSC reset: write was rejected; no changes confirmed.")
    return
end

local verifyOK, savedData = pcall(file.read, SAVE_FILE)
if not verifyOK then
    print("NFSC reset: wrote the file but couldn't verify it: " .. tostring(savedData))
    return
end
if savedData ~= newData then
    print("NFSC reset: saved-file verification failed; check file permissions and contents.")
    return
end

print("NFSC reset: last chosen car is now 240sx; saved setups were preserved.")
