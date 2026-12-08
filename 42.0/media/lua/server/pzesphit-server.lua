local lastHit = {}

Events.OnClientCommand.Add(function(module, command, player)
    if module ~= "pzesphit" or command ~= "hit" or not player then return end
    local now = getTimestampMs()
    if lastHit[player] and now - lastHit[player] < 100 then return end
    lastHit[player] = now
    sendServerCommand("pzesphit", "hit", {playerId = player:getOnlineID()})
end)
