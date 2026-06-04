local initialDataLoaded = false

guiOpen = false

function openTablet()
    openGui()

    if not initialDataLoaded then
        TriggerServerEvent("rahe-boosting:server:loadInitialData")
        initialDataLoaded = true
    else
        TriggerServerEvent("rahe-boosting:server:tabDataRequested", "home")
    end
end

function openGui()
    SetNuiFocus(true, true)
    guiOpen = true

    SendNUIMessage({
        action = "showMenu"
    })
end

RegisterNUICallback("closeTablet", function(data, cb)
    cb("ok")

    closeGui()
    TriggerEvent("rahe-boosting:client:tabletClosed")
end)

function closeGui()
    SetNuiFocus(false, false)
    guiOpen = false

    SendNUIMessage({
        action = "hideMenu"
    })
end

RegisterNUICallback("tabOpened", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:tabDataRequested", data.tab)
end)

RegisterNetEvent("rahe-boosting:client:tabDataReceived", function(tab, data)
    SendNUIMessage({
        action = "loadTabData",
        tab = tab,
        data = data
    })
end)

RegisterNetEvent("rahe-boosting:client:sharedDataReceived", function(data)
    SendNUIMessage({
        action = "loadSharedData",
        data = data
    })
end)

RegisterNetEvent("rahe-boosting:client:initialDataReceived", function(data)
    SendNUIMessage({
        action = "loadInitialData",
        data = data
    })
end)

RegisterNetEvent("rahe-boosting:client:infoNotification", function(message, duration)
    sendNuiNotification("showInfo", message, duration)
end)

RegisterNetEvent("rahe-boosting:client:errorNotification", function(message, duration)
    sendNuiNotification("showError", message, duration)
end)

function sendNuiNotification(action, message, duration)
    SendNUIMessage({
        action = action,
        message = message,
        duration = duration
    })
end
