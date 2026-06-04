local TAB_ID = "admin"

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadAdminTabData(source)
    end
end)

function loadAdminTabData(playerId)
    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {})
end

RegisterNetEvent("rahe-boosting:server:startGenerator", function()
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if not isPlayerSuperUser(playerIdentifier, playerId) then
        return
    end

    generateContracts(true)

    local playerCount = #playersInQueue
    local noun = playerCount == 1 and translations.GENERAL_PERSON_SINGULAR or translations.GENERAL_PERSON_PLURAL

    TriggerClientEvent(
        "rahe-boosting:client:infoNotification",
        playerId,
        translations.NOTIFICATION_TABLET_INFO_ADMIN_GENERATED:format(playerCount, noun),
        5000
    )
end)

RegisterNetEvent("rahe-boosting:server:generateContract", function(targetIdentifier, classId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if not isPlayerSuperUser(playerIdentifier, playerId) then
        return
    end

    if not targetIdentifier or targetIdentifier == "" then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations["NOTIFICATION_TABLET_ERROR_ADMIN_CONTRACT_IDENTIFIER_MISSING"],
            5000
        )
        return
    end

    MySQL.scalar("SELECT 1 FROM ra_boosting_user_settings WHERE player_identifier = ?", { targetIdentifier }, function(exists)
        if not exists then
            TriggerClientEvent(
                "rahe-boosting:client:errorNotification",
                playerId,
                translations["NOTIFICATION_TABLET_ERROR_ADMIN_IDENTIFIER_INVALID"],
                5000
            )
            return
        end

        local contract = getClassContractForPlayer(targetIdentifier, getVehicleClassFromId(classId), false)
        insertContracts({ contract }, false)

        TriggerClientEvent(
            "rahe-boosting:client:infoNotification",
            playerId,
            translations["NOTIFICATION_TABLET_INFO_ADMIN_CONTRACT_GIVEN"]:format(targetIdentifier, classId),
            5000
        )
    end)
end)

function getVehicleClassFromId(classId)
    for _, classConfig in ipairs(svConfig.vehicleClasses) do
        if classConfig.class == classId then
            return classConfig
        end
    end
end

RegisterNetEvent("rahe-boosting:server:loadPlayerData", function(targetIdentifier)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if not isPlayerSuperUser(playerIdentifier, playerId) then
        return
    end

    if not targetIdentifier or targetIdentifier == "" then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations["NOTIFICATION_TABLET_ERROR_ADMIN_DATA_IDENTIFIER_MISSING"],
            5000
        )
        return
    end

    MySQL.single(
        "SELECT alias, experience, crypto FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { targetIdentifier },
        function(playerData)
            if not playerData then
                TriggerClientEvent(
                    "rahe-boosting:client:errorNotification",
                    playerId,
                    translations["NOTIFICATION_TABLET_ERROR_ADMIN_IDENTIFIER_INVALID"],
                    5000
                )
                return
            end

            TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
                loadedPlayerData = playerData
            })

            TriggerClientEvent(
                "rahe-boosting:client:infoNotification",
                playerId,
                translations["NOTIFICATION_TABLET_INFO_ADMIN_DATA_LOADED"]:format(targetIdentifier),
                5000
            )
        end
    )
end)

RegisterNetEvent("rahe-boosting:server:savePlayerData", function(targetIdentifier, crypto, experience)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if not isPlayerSuperUser(playerIdentifier, playerId) then
        return
    end

    if not targetIdentifier or targetIdentifier == "" then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations["NOTIFICATION_TABLET_ERROR_ADMIN_DATA_IDENTIFIER_MISSING"],
            5000
        )
        return
    end

    MySQL.update(
        "UPDATE ra_boosting_user_settings SET experience = ?, crypto = ? WHERE player_identifier = ?",
        { experience, crypto, targetIdentifier },
        function()
            TriggerClientEvent(
                "rahe-boosting:client:infoNotification",
                playerId,
                translations["NOTIFICATION_TABLET_INFO_ADMIN_DATA_SAVED"]:format(targetIdentifier),
                5000
            )
        end
    )
end)
