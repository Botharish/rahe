local TAB_ID = "profile"

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadProfileTabData(source)
    end
end)

function loadProfileTabData(playerId)
    local profile = getProfileData(playerId)

    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
        name = profile.alias,
        picture = profile.profile_picture,
        date = profile.created_at
    })
end

function getProfileData(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)
    local result = MySQL.query.await(
        "SELECT alias, profile_picture, DATE_FORMAT(created_at, '%d.%m.%Y') AS created_at FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )

    return result[1]
end

RegisterNetEvent("rahe-boosting:server:nameChanged", function(name)
    local playerId = source

    if #name < 3 or #name > 20 then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_ERROR_NAME_LENGTH,
            5000
        )
        return
    end

    MySQL.query(
        "UPDATE ra_boosting_user_settings SET alias = ? WHERE player_identifier = ?",
        { name, getPlayerIdentifier(playerId) },
        function()
            TriggerClientEvent(
                "rahe-boosting:client:infoNotification",
                playerId,
                translations.NOTIFICATION_TABLET_INFO_NAME_CHANGED,
                5000
            )
        end
    )
end)

RegisterNetEvent("rahe-boosting:server:pictureChanged", function(pictureUrl)
    local playerId = source

    if not isPictureUrlValid(pictureUrl) then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_ERROR_PICTURE_FORMAT,
            5000
        )
        return
    end

    MySQL.query(
        "UPDATE ra_boosting_user_settings SET profile_picture = ? WHERE player_identifier = ?",
        { pictureUrl, getPlayerIdentifier(playerId) },
        function()
            TriggerClientEvent(
                "rahe-boosting:client:infoNotification",
                playerId,
                translations.NOTIFICATION_TABLET_INFO_PICTURE_CHANGED,
                5000
            )
        end
    )
end)
