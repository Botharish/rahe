RegisterNUICallback("startGenerator", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:startGenerator")
end)

RegisterNUICallback("generateContract", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:generateContract", data.playerIdentifier, data.class)
end)

RegisterNUICallback("loadPlayerData", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:loadPlayerData", data.playerIdentifier)
end)

RegisterNUICallback("savePlayerData", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:savePlayerData", data.playerIdentifier, data.crypto, data.experience)
end)
