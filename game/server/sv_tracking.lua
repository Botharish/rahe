if svConfig.adminPrincipal then
    lib.addAce(svConfig.adminPrincipal, "boosting.admin")
end

local trackedVehicles = {}
local lastTrackedVehicleNetIds = {}
local contractAreaActivity = {}

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(1000)

        local currentTime = os.time()

        for vehicle, trackingData in pairs(trackedVehicles) do
            if not DoesEntityExist(vehicle) then
                trackedVehicles[vehicle] = nil
                TriggerClientEvent("rahe-boosting:client:stopVehicleTracking", -1, lastTrackedVehicleNetIds[vehicle])
            elseif currentTime - trackingData.locationLastSentAt >= trackingData.locationInterval then
                lastTrackedVehicleNetIds[vehicle] = NetworkGetNetworkIdFromEntity(vehicle)
                alertPoliceLocation(vehicle)
                trackingData.locationLastSentAt = os.time()
            end
        end
    end
end)

lib.callback.register("rahe-boosting:server:isVehicleBeingTracked", function(source, vehicleNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    return trackedVehicles[vehicle] ~= nil
end)

lib.callback.register("rahe-boosting:server:getVehicleBoostingData", function(source, vehicleNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local trackingData = trackedVehicles[vehicle]

    if trackingData then
        trackingData.currentTime = os.time()
        return trackingData
    end

    return false
end)

RegisterNetEvent("rahe-boosting:server:vehicleHacked", function(vehicleNetId, hackType)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local boostingData = Entity(vehicle).state.boostingData

    if hackType == "DOOR" then
        boostingData.advancedSystemDoorsHacked = true
    elseif hackType == "ENGINE" then
        boostingData.advancedSystemEngineHacked = true
    end

    Entity(vehicle).state.boostingData = boostingData
end)

RegisterNetEvent("rahe-boosting:server:requestVehicleDelivery", function(vehicleProperties)
    local playerId = source
    local vehicle = GetVehiclePedIsIn(GetPlayerPed(playerId))
    local boostingData = Entity(vehicle).state.boostingData

    if boostingData.advancedSystem and not boostingData.advancedSystemDoorsHacked then
        notifyPlayer(
            playerId,
            translations["NOTIFICATION_GAME_VEHICLE_DELIVERY_DOORS_NOT_HACKED"],
            G_NOTIFICATION_TYPE_ERROR
        )
        return
    end

    if boostingData.advancedSystem and not boostingData.advancedSystemEngineHacked then
        notifyPlayer(
            playerId,
            translations["NOTIFICATION_GAME_VEHICLE_DELIVERY_ENGINE_NOT_HACKED"],
            G_NOTIFICATION_TYPE_ERROR
        )
        return
    end

    if trackedVehicles[vehicle] ~= nil then
        notifyPlayer(playerId, translations.NOTIFICATION_GAME_NOT_HACKED, G_NOTIFICATION_TYPE_ERROR)
        return
    end

    completeContract(GetVehicleEngineHealth(vehicle), vehicleProperties)
    TriggerClientEvent("rahe-boosting:client:successfulDelivery", playerId)

    CreateThread(function()
        Wait(15000)
        deleteDropOffVehicle(vehicle)
    end)
end)

RegisterNetEvent("rahe-boosting:server:enteredArea", function(contractId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    contractAreaActivity[contractId] = contractAreaActivity[contractId] or {}
    contractAreaActivity[contractId][playerIdentifier] = true
end)

function completeContract(engineHealth, vehicleProperties)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local groupData = getGroupDataForPlayer(playerIdentifier)
    local contract

    if groupData then
        MySQL.query.await(
            "DELETE FROM ra_boosting_contracts WHERE id = ? AND CURRENT_TIMESTAMP() > expiration_date AND status != 'COMPLETED'",
            { groupData.contract.id }
        )

        contract = MySQL.single.await(
            "SELECT * FROM ra_boosting_contracts bc WHERE id = ? AND status IN('IN_PROGRESS', 'IN_PROGRESS_VIN')",
            { groupData.contract.id }
        )

        resetGroupClientData(groupData.contract.id)
    else
        MySQL.query.await(
            "DELETE FROM ra_boosting_contracts WHERE owner_identifier = ? AND CURRENT_TIMESTAMP() > expiration_date AND status != 'COMPLETED'",
            { playerIdentifier }
        )

        contract = MySQL.single.await(
            "SELECT * FROM ra_boosting_contracts bc WHERE owner_identifier = ? AND status IN('IN_PROGRESS', 'IN_PROGRESS_VIN')",
            { playerIdentifier }
        )

        TriggerClientEvent("rahe-boosting:client:resetData", playerId)
    end

    if not contract then
        notifyPlayer(playerId, translations.NOTIFICATION_GAME_LATE_DELIVERY, G_NOTIFICATION_TYPE_ERROR)

        if groupData then
            removeGroupContract(groupData.contract.id)
        end

        return
    end

    local updatedRows = MySQL.update.await(
        "UPDATE ra_boosting_contracts SET status = 'COMPLETED' WHERE id = ? AND status IN('IN_PROGRESS', 'IN_PROGRESS_VIN')",
        { contract.id }
    )

    if updatedRows == 0 then
        return
    end

    local hasGroup = contractHasGroup(contract.id)

    if contract.status == "IN_PROGRESS_VIN" then
        notifyPlayer(
            playerId,
            translations["NOTIFICATION_GAME_SUCCESSFUL_VIN_DELIVERY"],
            G_NOTIFICATION_TYPE_SUCCESS
        )

        TriggerEvent(
            "rahe-boosting:server:vinScratchSuccessful",
            playerId,
            contract.vehicle_model,
            contract.vehicle_model_name,
            contract.vehicle_license_plate,
            vehicleProperties,
            contract.owner_identifier
        )

        if hasGroup then
            removeGroupContract(contract.id)
        end
    elseif hasGroup then
        giveGroupPayout(
            contract.id,
            contract.vehicle_class,
            contract.owner_identifier,
            contract.price,
            contract.payout_cash,
            contract.payout_crypto,
            contract.experience_gain
        )

        removeGroupContract(contract.id)
    else
        giveSoloPayout(
            playerId,
            playerIdentifier,
            contract.payout_cash,
            contract.payout_crypto,
            contract.experience_gain,
            engineHealth
        )
    end

    TriggerEvent("rahe-boosting:server:contractFinished", playerId, contract)
    lastStartedContractsByPlayer[contract.owner_identifier] = nil
end

function resetGroupClientData(contractId)
    for _, playerId in ipairs(getGroupPlayerIds(contractId)) do
        TriggerClientEvent("rahe-boosting:client:resetData", playerId)
    end
end

local function roundToTwoDecimals(value)
    return math.floor(value * 100) / 100
end

function giveGroupPayout(contractId, vehicleClass, ownerIdentifier, price, payoutCash, payoutCrypto, experienceGain)
    local playerIds = getGroupPlayerIds(contractId)
    local sharedCrypto = payoutCrypto - price
    local ownerCrypto = 0

    if sharedCrypto < 0 then
        ownerCrypto = payoutCrypto
        sharedCrypto = 0
    else
        ownerCrypto = price
    end

    local cryptoPerPlayer = math.ceil(sharedCrypto / #playerIds)
    local cashPerPlayer = math.ceil(payoutCash / #playerIds)
    local classConfig = getVehicleClassFromId(vehicleClass)

    local experiencePerPlayer = nil
    if svConfig.splitExperienceInGroups then
        local bonusMultiplier = 1

        if #playerIds > 1
            and classConfig.bonusExperienceMultiplier > 1
            and #playerIds >= classConfig.bonusExperienceMinimumMembers
        then
            bonusMultiplier = classConfig.bonusExperienceMultiplier
        end

        experiencePerPlayer = roundToTwoDecimals((experienceGain * bonusMultiplier) / #playerIds)
    end

    for _, playerId in ipairs(playerIds) do
        if GetPlayerPing(playerId) ~= 0 then
            CreateThread(function()
                TriggerClientEvent("rahe-boosting:client:resetData", playerId)

                local playerIdentifier = getPlayerIdentifier(playerId)

                if svConfig.groupActivityCheck then
                    local activity = contractAreaActivity[contractId]
                    if not activity or not activity[playerIdentifier] then
                        notifyPlayer(playerId, translations.NOTIFICATION_GAME_NO_ACTIVITY)
                        return
                    end
                end

                local crypto = cryptoPerPlayer
                if playerIdentifier == ownerIdentifier then
                    crypto = crypto + ownerCrypto
                end

                givePlayerMoney(playerId, cashPerPlayer)

                MySQL.update.await(
                    "UPDATE ra_boosting_user_settings SET crypto = crypto + ? WHERE player_identifier = ?",
                    { crypto, playerIdentifier }
                )

                notifyPlayer(
                    playerId,
                    translations.NOTIFICATION_GAME_SUCCESSFUL_DELIVERY:format(
                        cashPerPlayer,
                        crypto,
                        translations.GENERAL_CRYPTO
                    ),
                    G_NOTIFICATION_TYPE_SUCCESS
                )

                if not svConfig.splitExperienceInGroups then
                    if playerIdentifier == ownerIdentifier then
                        MySQL.update(
                            "UPDATE ra_boosting_user_settings SET experience = experience + ? WHERE player_identifier = ?",
                            { experienceGain, ownerIdentifier }
                        )
                    end
                else
                    MySQL.update(
                        "UPDATE ra_boosting_user_settings SET experience = experience + ? WHERE player_identifier = ?",
                        { experiencePerPlayer, playerIdentifier }
                    )
                end
            end)
        end
    end
end

local function getEngineDamagePenalty(engineHealth)
    local damagePercent = 1 - (engineHealth / 1000)

    if damagePercent > 0.2 then
        return math.ceil(damagePercent * svConfig.maximumEngineDamagePenalty)
    end

    return 0
end

function giveSoloPayout(playerId, playerIdentifier, cash, crypto, experience, engineHealth)
    if engineHealth < 0 then
        engineHealth = 0
    end

    if svConfig.penalizeForDamagedEngine then
        local penalty = getEngineDamagePenalty(engineHealth)

        if penalty > 0 then
            cash = cash - penalty
            notifyPlayer(
                playerId,
                translations.NOTIFICATION_GAME_PENALIZED_DELIVERY:format(penalty),
                G_NOTIFICATION_TYPE_ERROR
            )
        end
    end

    givePlayerMoney(playerId, cash)

    MySQL.update(
        "UPDATE ra_boosting_user_settings SET crypto = crypto + ? WHERE player_identifier = ?",
        { crypto, playerIdentifier },
        function()
            notifyPlayer(
                playerId,
                translations.NOTIFICATION_GAME_SUCCESSFUL_DELIVERY:format(
                    cash,
                    crypto,
                    translations.GENERAL_CRYPTO
                ),
                G_NOTIFICATION_TYPE_SUCCESS
            )
        end
    )

    MySQL.update(
        "UPDATE ra_boosting_user_settings SET experience = experience + ? WHERE player_identifier = ?",
        { experience, playerIdentifier }
    )
end

RegisterNetEvent("rahe-boosting:server:vehicleEntered", function(vehicleNetId)
    local playerId = source
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)

    if vehicle and trackedVehicles[vehicle] ~= nil then
        local trackingData = trackedVehicles[vehicle]
        trackingData.currentTime = os.time()

        TriggerClientEvent("rahe-boosting:client:boostingVehicleEntered", playerId, trackingData)
    end
end)

RegisterServerEvent("rahe-boosting:server:startVehicleTracking")
AddEventHandler("rahe-boosting:server:startVehicleTracking", function(vehicleNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local boostingData = Entity(vehicle).state.boostingData
    local classConfig = getVehicleClassFromId(boostingData.class)

    trackedVehicles[vehicle] = {
        hacksCompleted = 0,
        hacksRequired = classConfig.gpsHacksRequired,
        lastHackCompletedAt = 0,
        locationLastSentAt = 0,
        locationInterval = 5
    }
end)

RegisterServerEvent("rahe-boosting:server:successfulGpsHack")
AddEventHandler("rahe-boosting:server:successfulGpsHack", function(vehicleNetId, gainedDelay)
    local playerId = source
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local trackingData = trackedVehicles[vehicle]

    trackingData.locationInterval = trackingData.locationInterval + gainedDelay
    trackingData.hacksCompleted = trackingData.hacksCompleted + 1
    trackingData.lastHackCompletedAt = os.time()

    if trackingData.hacksCompleted >= trackingData.hacksRequired then
        trackedVehicles[vehicle] = nil
        notifyPlayer(playerId, translations.NOTIFICATION_GAME_GPS_STOPPED, G_NOTIFICATION_TYPE_SUCCESS)

        TriggerClientEvent(
            "rahe-boosting:client:stopVehicleTracking",
            -1,
            NetworkGetNetworkIdFromEntity(vehicle)
        )
    else
        TriggerClientEvent(
            "rahe-boosting:client:successfulGpsHack",
            playerId,
            trackingData.hacksCompleted,
            trackingData.hacksRequired,
            gainedDelay
        )
    end
end)

RegisterServerEvent("rahe-boosting:server:unsuccessfulGpsHack")
AddEventHandler("rahe-boosting:server:unsuccessfulGpsHack", function(vehicleNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local trackingData = trackedVehicles[vehicle]

    if trackingData then
        trackingData.lastHackCompletedAt = os.time()
    end
end)

function alertPoliceLocation(vehicle)
    TriggerClientEvent(
        "rahe-boosting:client:receiveTrackingPosition",
        -1,
        GetEntityCoords(vehicle),
        NetworkGetNetworkIdFromEntity(vehicle)
    )
end
