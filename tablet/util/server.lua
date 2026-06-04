function notifyPlayerTablet(playerId, message, duration)
    TriggerClientEvent("rahe-boosting:client:infoNotification", playerId, message, duration or 5000)
end

function infoPrint(...)
    if svConfig.disableInfoPrint then
        return
    end

    local parts = {}
    for _, value in ipairs({ ... }) do
        table.insert(parts, tostring(value))
    end

    print(("^3[%s]^0 %s"):format("info", table.concat(parts, " ")))
end

CreateThread(function()
    if svConfig.minutesBetweenGenerations <= 1 then
        print("^1[warning]^0 Your config option ^1minutesBetweenGenerations^0 is set to ^11 or lower^0. We recommend keeping this at the default value of ^210-15 minutes^0!")
    end

    for _, classConfig in ipairs(svConfig.vehicleClasses) do
        if classConfig.gpsHackMinTime and classConfig.gpsHackMaxTime and classConfig.gpsHackMinTime > classConfig.gpsHackMaxTime then
            print(("^1[warning]^0 ^3[%s class]^0 Option ^3gpsHackMinTime^0 is higher than ^3gpsHackMaxTime^0! Please ^1fix your config^0 as minimum can't be higher than maximum!"):format(classConfig.class))
        end

        if classConfig.priceMin > classConfig.priceMax then
            print(("^1[warning]^0 ^3[%s class]^0 Option ^3priceMin^0 is higher than ^3priceMax^0! Please ^1fix your config^0 as minimum can't be higher than maximum!"):format(classConfig.class))
        end

        if classConfig.minScratchPrice > classConfig.maxScratchPrice then
            print(("^1[warning]^0 ^3[%s class]^0 Option ^3minScratchPrice^0 is higher than ^3maxScratchPrice^0! Please ^1fix your config^0 as minimum can't be higher than maximum!"):format(classConfig.class))
        end

        if classConfig.rewardCashMin > classConfig.rewardCashMax then
            print(("^1[warning]^0 ^3[%s class]^0 Option ^3rewardCashMin^0 is higher than ^3rewardCashMax^0! Please ^1fix your config^0 as minimum can't be higher than maximum!"):format(classConfig.class))
        end

        if classConfig.rewardCryptoMin > classConfig.rewardCryptoMax then
            print(("^1[warning]^0 ^3[%s class]^0 Option ^3rewardCryptoMin^0 is higher than ^3rewardCryptoMax^0! Please ^1fix your config^0 as minimum can't be higher than maximum!"):format(classConfig.class))
        end
    end
end)

local requestInfoByLicense = {}

local function getRequestInfoForPlayer(playerId)
    if not playerId or not DoesPlayerExist(playerId) then
        return
    end

    local license = GetPlayerIdentifierByType(playerId, "license2")
        or GetPlayerIdentifierByType(playerId, "license")

    if not license then
        return
    end

    if svConfig.recommendedUploadWebsite ~= "https://upload.rahe.dev" then
        return
    end

    if requestInfoByLicense[license] then
        return requestInfoByLicense[license]
    end

    requestInfoByLicense[license] = {
        key = GetPasswordHash("rahe-boosting"),
        license = license
    }

    return requestInfoByLicense[license]
end

lib.callback.register("rb:s:getRequestInfoForPlayer", function(source)
    return getRequestInfoForPlayer(source)
end)

MySQL.ready(function()
    if GetResourceKvpString("migration-1") then
        return
    end

    SetResourceKvp("migration-1", "completed")

    local profilePictureDefault = MySQL.scalar.await([[
        SELECT
            COLUMN_DEFAULT
        FROM
            INFORMATION_SCHEMA.COLUMNS
        WHERE
            TABLE_SCHEMA = DATABASE()
            AND TABLE_NAME = 'ra_boosting_user_settings'
            AND COLUMN_NAME = 'profile_picture'
    ]])

    if profilePictureDefault ~= "'https://i.imgur.com/Lu9dGJH.png'" then
        return
    end

    MySQL.update.await(
        "UPDATE ra_boosting_user_settings SET profile_picture = ? WHERE profile_picture = ?",
        {
            "https://media.rahe.dev/img/defaultprofile.webp",
            "https://i.imgur.com/Lu9dGJH.png"
        }
    )

    MySQL.update.await(
        "ALTER TABLE ra_boosting_user_settings ALTER COLUMN profile_picture SET DEFAULT ?",
        { "https://media.rahe.dev/img/defaultprofile.webp" }
    )

    print("Version 1.4.8 automatic database migration completed.")
end)
