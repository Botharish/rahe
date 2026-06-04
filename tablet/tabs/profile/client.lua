RegisterNUICallback("changeName", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:nameChanged", data.name)
end)

RegisterNUICallback("changePicture", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:pictureChanged", data.picture)
end)
