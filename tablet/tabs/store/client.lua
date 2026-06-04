RegisterNUICallback("buyItem", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:buyItem", data.item)
end)
