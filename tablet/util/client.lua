local requestInfoLoaded = false

RegisterNUICallback("getRequestInfo", function(data, cb)
    cb("ok")

    if requestInfoLoaded then
        return
    end

    requestInfoLoaded = true

    local requestInfo = lib.callback.await("rb:s:getRequestInfoForPlayer", false)
    if not requestInfo then
        return
    end

    SendNUIMessage({
        action = "loadRequestKey",
        key = "?key=" .. requestInfo.key .. "&license=" .. requestInfo.license .. "&title=Boosting%20System"
    })
end)
