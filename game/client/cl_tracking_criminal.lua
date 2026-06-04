isInEscapingCar = false

local function handleGpsHackResult(success)
    local vehicle = GetVehiclePedIsIn(PlayerPedId())
    local vehicleNetId = VehToNet(vehicle)

    if success then
        local gainedDelay = math.random(1, 4)
        TriggerServerEvent("rahe-boosting:server:successfulGpsHack", vehicleNetId, gainedDelay)
        return
    end

    notifyPlayer(translations.NOTIFICATION_GAME_HACKING_FAILED, G_NOTIFICATION_TYPE_ERROR)
    TriggerServerEvent("rahe-boosting:server:unsuccessfulGpsHack", vehicleNetId)
    TriggerEvent("rahe-boosting:client:failedGpsHack")
end

function useGpsHackingDevice()
    local vehicle = GetVehiclePedIsIn(PlayerPedId())

    lib.callback("rahe-boosting:server:getVehicleBoostingData", false, function(trackingData)
        if not trackingData then
            notifyPlayer(translations.NOTIFICATION_GAME_NO_GPS_DEVICE, G_NOTIFICATION_TYPE_ERROR)
            return
        end

        local secondsSinceLastHack = trackingData.currentTime - trackingData.lastHackCompletedAt
        if secondsSinceLastHack < clConfig.gpsHackingCooldown then
            notifyPlayer(
                translations.NOTIFICATION_GAME_HACK_COOLDOWN:format(clConfig.gpsHackingCooldown - secondsSinceLastHack),
                G_NOTIFICATION_TYPE_ERROR
            )
            return
        end

        isInEscapingCar = true

        local boostingData = Entity(vehicle).state.boostingData
        notifyPlayer(translations.NOTIFICATION_GAME_HACK_STARTED, G_NOTIFICATION_TYPE_INFORM)

        TriggerEvent(
            "rahe-hackingdevice:start-hacking",
            clConfig.gpsHackingHackType,
            clConfig.gpsHackingGameType,
            math.random(boostingData.gpsHackMinTime, boostingData.gpsHackMaxTime),
            handleGpsHackResult
        )
    end, VehToNet(vehicle))
end

lib.onCache("vehicle", function(vehicle)
    if not vehicle then
        TriggerEvent("gpshackprogress", false, 0)
        return
    end

    if NetworkGetEntityIsNetworked(vehicle) then
        TriggerServerEvent("rahe-boosting:server:vehicleEntered", VehToNet(vehicle))
    end
end)

RegisterNetEvent("rahe-boosting:client:boostingVehicleEntered", function(trackingData)
    TriggerEvent("gpshackprogress", true, trackingData.hacksCompleted)
end)
