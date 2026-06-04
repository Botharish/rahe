local groups = {}
local maxGroupMembers = 4
local requestTimeoutSeconds = 15

lib.callback.register("rahe-boosting:server:requestJoinGroup", function(source, contractId)
    local playerIdentifier = getPlayerIdentifier(source)

    if not isGroupJoinRequestValid(source, playerIdentifier, contractId) then
        return false
    end

    addPlayerToGroup(contractId, source, playerIdentifier, "MEMBER", "REQUEST")
    return true
end)

function isGroupJoinRequestValid(playerId, playerIdentifier, contractId)
    local group = groups[contractId]

    if not group then
        notifyPlayerTablet(playerId, translations.NOTIFICATION_TABLET_GROUP_NO_GROUP_FOUND)
        return false
    end

    if #group.participants >= maxGroupMembers then
        notifyPlayerTablet(playerId, translations.NOTIFICATION_TABLET_GROUP_FULL)
        return false
    end

    if group.status ~= "WAITING" then
        notifyPlayerTablet(playerId, translations.NOTIFICATION_TABLET_GROUP_CANT_JOIN)
        return false
    end

    if getPlayerGroup(playerIdentifier) then
        notifyPlayerTablet(playerId, translations.NOTIFICATION_TABLET_GROUP_OTHER_ACTIVE)
        return false
    end

    return true
end

function getPlayerGroup(playerIdentifier)
    for contractId, group in pairs(groups) do
        if isPlayerGroupParticipant(playerIdentifier, group.participants) then
            return contractId
        end
    end

    return nil
end

function isPlayerGroupParticipant(playerIdentifier, participants)
    for _, participant in ipairs(participants) do
        if participant.identifier == playerIdentifier then
            return true
        end
    end

    return false
end

function syncGroupData(contractId)
    local group = groups[contractId]
    if not group then
        return
    end

    for _, participant in ipairs(group.participants) do
        if GetPlayerPing(participant.id) ~= 0 then
            loadHomeTabData(participant.id)
        end
    end
end

function syncPlayerData(playerId)
    loadHomeTabData(playerId)
end

RegisterNetEvent("changeContractGroupType", function(contractId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if not canPlayerChangeGroup(contractId, playerIdentifier) then
        return
    end

    if not groups[contractId] then
        startGroupContract(playerId, playerIdentifier, contractId)
    else
        endGroupContract(playerId, playerIdentifier, contractId)
    end
end)

function startGroupContract(playerId, playerIdentifier, contractId)
    createGroup(contractId, playerId, playerIdentifier)

    TriggerClientEvent(
        "rahe-boosting:client:infoNotification",
        playerId,
        translations.NOTIFICATION_TABLET_GROUP_MADE_PUBLIC:format(contractId),
        8000
    )
end

function endGroupContract(playerId, playerIdentifier, contractId)
    destroyGroup(contractId)

    TriggerClientEvent(
        "rahe-boosting:client:infoNotification",
        playerId,
        translations.NOTIFICATION_TABLET_GROUP_MADE_PRIVATE,
        5000
    )
end

function createGroup(contractId, ownerPlayerId, ownerIdentifier)
    groups[contractId] = {
        ownerIdentifier = ownerIdentifier,
        contract = getOwnedContract(ownerIdentifier),
        status = "WAITING",
        participants = {}
    }

    addPlayerToGroup(contractId, ownerPlayerId, ownerIdentifier, "OWNER", "JOINED")
    syncGroupData(contractId)
end

function destroyGroup(contractId)
    local group = groups[contractId]
    if not group then
        return
    end

    local playerIds = {}
    for _, participant in ipairs(group.participants) do
        table.insert(playerIds, participant.id)
    end

    groups[contractId] = nil

    for _, playerId in ipairs(playerIds) do
        loadHomeTabData(playerId)
    end
end

RegisterNetEvent("rahe-boosting:server:requestResponse", function(contractId, participantIdentifier, requestAccepted)
    local playerIdentifier = getPlayerIdentifier(source)

    if not canPlayerChangeGroup(contractId, playerIdentifier) then
        return
    end

    if requestAccepted then
        changePlayerGroupStatus(contractId, participantIdentifier, "JOINED")
    else
        removePlayerFromGroup(contractId, participantIdentifier)
    end
end)

RegisterNetEvent("rahe-boosting:server:kickParticipant", function(contractId, participantIdentifier)
    local playerIdentifier = getPlayerIdentifier(source)

    if not canPlayerChangeGroup(contractId, playerIdentifier) then
        return
    end

    removePlayerFromGroup(contractId, participantIdentifier)
end)

function canPlayerChangeGroup(contractId, playerIdentifier)
    local contract = getContractDbData(contractId)

    return contract.owner_identifier == playerIdentifier and contract.status == "BOUGHT"
end

function addPlayerToGroup(contractId, playerId, playerIdentifier, role, status)
    if getPlayerGroup(playerIdentifier) then
        return
    end

    local sharedData = getPlayerSharedData(playerIdentifier)
    local participant = {
        id = playerId,
        identifier = playerIdentifier,
        status = status,
        role = role,
        joinTime = os.time(),
        name = sharedData.alias,
        pictureUrl = sharedData.profile_picture
    }

    table.insert(groups[contractId].participants, participant)
    notifyPlayerTablet(playerId, translations.NOTIFICATION_TABLET_GROUP_ADDED:format(contractId))
    syncGroupData(contractId)

    if status == "REQUEST" then
        checkForRequestExpiration(contractId, playerIdentifier)
    end
end

function removePlayerFromGroup(contractId, playerIdentifier)
    local group = groups[contractId]
    if not group then
        return
    end

    for index, participant in ipairs(group.participants) do
        if participant.identifier == playerIdentifier then
            table.remove(group.participants, index)
            syncPlayerData(participant.id)
            notifyPlayerTablet(participant.id, translations.NOTIFICATION_TABLET_GROUP_REMOVED:format(contractId))
            syncGroupData(contractId)
            return
        end
    end
end

function changePlayerGroupStatus(contractId, playerIdentifier, status)
    local group = groups[contractId]
    if not group then
        return
    end

    for _, participant in ipairs(group.participants) do
        if participant.identifier == playerIdentifier then
            participant.status = status
            notifyPlayerTablet(participant.id, translations.NOTIFICATION_TABLET_GROUP_ACCEPTED:format(contractId))
            syncGroupData(contractId)
            return
        end
    end
end

function checkForRequestExpiration(contractId, playerIdentifier)
    while true do
        local group = groups[contractId]
        if not group then
            return
        end

        local currentTime = os.time()

        for _, participant in ipairs(group.participants) do
            if participant.identifier == playerIdentifier then
                if participant.status == "JOINED" then
                    return
                end

                if currentTime - participant.joinTime > requestTimeoutSeconds then
                    removePlayerFromGroup(contractId, playerIdentifier)
                    return
                end
            end
        end

        Wait(1000)
    end
end

function isGroupVehicleSpawned(contractId)
    return groups[contractId].contract.vehicleSpawned
end

function setGroupVehicleAsSpawned(contractId)
    groups[contractId].contract.vehicleSpawned = true
end

function getGroupPlayerIds(contractId)
    local playerIds = {}

    for _, participant in ipairs(groups[contractId].participants) do
        table.insert(playerIds, participant.id)
    end

    return playerIds
end

function getGroupPlayerIdentifiers(contractId)
    local identifiers = {}

    for _, participant in ipairs(groups[contractId].participants) do
        identifiers[participant.identifier] = true
    end

    return identifiers
end

function setGroupContractAsStarted(contractId)
    local group = groups[contractId]

    group.contract.status = "IN_PROGRESS"
    group.status = "STARTED"
end

function removeGroupContract(contractId)
    syncGroupData(contractId)
    groups[contractId] = nil
end

function sendGroupContract(contractId, contract)
    for _, participant in ipairs(groups[contractId].participants) do
        TriggerClientEvent("rahe-boosting:client:startContract", participant.id, contract, true)
    end
end

function getGroupDataForPlayer(playerIdentifier)
    local groupId = getPlayerGroupId(playerIdentifier)

    if not groupId then
        return nil
    end

    return groups[groupId]
end

function contractHasGroup(contractId)
    return groups[contractId] ~= nil
end

function getPlayerGroupId(playerIdentifier)
    for contractId, group in pairs(groups) do
        for _, participant in ipairs(group.participants) do
            if participant.identifier == playerIdentifier then
                return contractId
            end
        end
    end

    return nil
end
