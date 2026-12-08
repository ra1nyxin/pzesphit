local STATE_FILE = "pzesphit-state.txt"
local HIT_FILE = "pzesphit-hit.txt"
local UPDATE_INTERVAL_MS = 100
local DAMAGE_WINDOW_MS = 300
local previous = {}
local lastHit = 0
local lastHitCheck = 0

local function showHit(player)
    player:setHaloNote("HIT", 255, 0, 0, 1.5)
end

local function checkSentHit(player, now)
    if now - lastHitCheck < 100 then return end
    lastHitCheck = now
    if not cacheFileExists("Lua/" .. HIT_FILE) then return end
    local ok, reader = pcall(getFileReader, HIT_FILE, false)
    if not ok or not reader then return end
    local line = reader:readLine()
    reader:close()
    local sent = tonumber(line)
    if not sent or sent <= lastHit then return end
    lastHit = sent
    if sent > now or now - sent > 1500 then return end
    if isClient() then
        sendClientCommand(player, "pzesphit", "hit", {})
    else
        showHit(player)
    end
end

local function writeState(now, damage, panic)
    local writer = getFileWriter(STATE_FILE, true, false)
    if not writer then
        return false
    end
    writer:writeln(string.format("%.0f,%d,%d", now, damage and 1 or 0, panic and 1 or 0))
    writer:close()
    return true
end

local function onPlayerUpdate(player)
    if not player or not player:isLocalPlayer() then return end
    local health = player:getBodyDamage():getOverallBodyHealth()
    local panic = player:getMoodles():getMoodleLevel(MoodleType.PANIC) > 0
    local last = previous[player]
    local now = getTimestampMs()
    checkSentHit(player, now)
    local damageUntil = last and last.damageUntil or 0
    if last and health < last.health then
        damageUntil = now + DAMAGE_WINDOW_MS
    end
    local damage = now < damageUntil
    local active = damage or panic
    local lastWrite = last and last.lastWrite or 0
    if (active and (not last or not last.active or now - lastWrite >= UPDATE_INTERVAL_MS)) or (last and last.active and not active) then
        if writeState(now, damage, panic) then lastWrite = now end
    end
    previous[player] = {health = health, damageUntil = damageUntil, active = active, lastWrite = lastWrite}
end

local function onPlayerDeath(player)
    if player and player:isLocalPlayer() then writeState(getTimestampMs(), false, false) end
    previous[player] = nil
end

Events.OnPlayerUpdate.Add(onPlayerUpdate)
Events.OnPlayerDeath.Add(onPlayerDeath)
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "pzesphit" or command ~= "hit" or not args then return end
    local player = getPlayerByOnlineID(args.playerId)
    if player then showHit(player) end
end)
