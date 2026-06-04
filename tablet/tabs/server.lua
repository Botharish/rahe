lib.versionCheck("edwardexo/rahe-boosting-version")

RegisterNetEvent("rahe-boosting:server:loadInitialData", function()
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    createProfileIfNeeded(playerId, playerIdentifier)
    generateInitialContractsIfNeeded(playerId, playerIdentifier)
    checkForAbortedContract(playerId, playerIdentifier)
    updateSharedData(playerId, playerIdentifier)
    updateInitialData(playerId, playerIdentifier)
    loadHomeTabData(playerId)
    loadLeaderboardTabData(playerId)
    loadProfileTabData(playerId)
    loadStoreTabData(playerId)
end)

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function()
    updateSharedData(source, getPlayerIdentifier(source))
end)

function updateSharedData(playerId, playerIdentifier)
    local data = MySQL.single.await(
        "SELECT player_identifier AS identifier, experience, crypto FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )

    TriggerClientEvent("rahe-boosting:client:sharedDataReceived", playerId, data)
end

function updateInitialData(playerId, playerIdentifier)
    TriggerClientEvent("rahe-boosting:client:initialDataReceived", playerId, {
        currencyLocale = svConfig.currencyLocale,
        currency = svConfig.currency,
        isAdminPanelAllowed = isPlayerSuperUser(playerIdentifier, playerId),
        vehicleClasses = svConfig.vehicleClasses,
        recommendedUploadWebsite = svConfig.recommendedUploadWebsite
    })
end

function setPlayerActiveTab(playerId, tab)
    TriggerClientEvent("rahe-boosting:client:newActiveTab", playerId, tab)
end

function createProfileIfNeeded(playerId, playerIdentifier)
    if getPlayerRacingAlias(playerId) ~= "-" then
        return
    end

    MySQL.query.await(
        "INSERT INTO ra_boosting_user_settings (player_identifier, alias) VALUES (?, ?)",
        {
            playerIdentifier,
            translations.TEXT_PROFILE_DEFAULT_NAME:format(math.random(10000, 99999))
        }
    )
end

function getPlayerRacingAlias(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)
    local result = MySQL.query.await(
        "SELECT alias FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )

    if not next(result) then
        return "-"
    end

    return result[1].alias
end

function getPlayerSharedData(playerIdentifier)
    return MySQL.single.await(
        "SELECT player_identifier AS identifier, alias, experience, crypto, profile_picture FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )
end

function checkForAbortedContract(playerId, playerIdentifier)
    local activeContract = getPlayerActiveContract(playerIdentifier)

    if not activeContract then
        return
    end

    local startedContract = lastStartedContractsByPlayer[playerIdentifier]
    if not startedContract then
        return
    end

    TriggerClientEvent("rahe-boosting:client:startContract", playerId, startedContract, false)
end

function DumpTable(value, indent)
    indent = indent or 0

    if type(value) ~= "table" then
        return tostring(value)
    end

    local result = "{\n"

    for key, childValue in pairs(value) do
        if type(key) ~= "number" then
            key = "\"" .. key .. "\""
        end

        result = result .. string.rep("    ", indent)
            .. "[" .. key .. "] = "
            .. DumpTable(childValue, indent + 1)
            .. ",\n"
    end

    result = result .. string.rep("    ", indent) .. "}"
    return result
end
