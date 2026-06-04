local trackingBlips = {}

local function removeTrackingBlip(vehicleNetId)
    local blip = trackingBlips[vehicleNetId]

    if blip and DoesBlipExist(blip) then
        RemoveBlip(blip)
    end

    trackingBlips[vehicleNetId] = nil
end

RegisterNetEvent("rahe-boosting:client:receiveTrackingPosition", function(coords, vehicleNetId)
    if isPlayerPolice() then
        removeTrackingBlip(vehicleNetId)

        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        trackingBlips[vehicleNetId] = blip

        SetBlipScale(blip, 1.0)
        SetBlipAsShortRange(blip, false)
        SetBlipSprite(blip, 645)
        SetBlipColour(blip, 1)
        SetBlipAlpha(blip, 180)
        SetBlipHighDetail(blip, 1)

        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString(translations.LABEL_MAP_VEHICLE_LOCATION)
        EndTextCommandSetBlipName(blip)

        PlaySound(-1, clConfig.gpsNotificationSoundName, clConfig.gpsNotificationSoundRef, 0, 0, 1)
        return
    end

    if not isInEscapingCar then
        return
    end

    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == nil or vehicle == 0 then
        return
    end

    lib.callback("rahe-boosting:server:isVehicleBeingTracked", false, function(isBeingTracked)
        if isBeingTracked then
            PlaySound(-1, clConfig.gpsNotificationSoundName, clConfig.gpsNotificationSoundRef, 0, 0, 1)
        end
    end, VehToNet(vehicle))
end)

RegisterNetEvent("rahe-boosting:client:stopVehicleTracking", function(vehicleNetId)
    if not isPlayerPolice() then
        return
    end

    local blip = trackingBlips[vehicleNetId]
    if blip and DoesBlipExist(blip) then
        RemoveBlip(blip)
        notifyPlayer(translations.NOTIFICATION_GAME_POLICE_GPS_STOPPED, G_NOTIFICATION_TYPE_ERROR)
    end

    trackingBlips[vehicleNetId] = nil
end)
