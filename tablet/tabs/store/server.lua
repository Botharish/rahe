local TAB_ID = "store"

local pendingOrders = {}
local purchasesThisRestart = {}

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadStoreTabData(source)
    end
end)

function loadStoreTabData(playerId)
    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
        storeItems = svConfig.storeItems
    })
end

RegisterNetEvent("rahe-boosting:server:buyItem", function(itemId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local item = svConfig.storeItems[itemId]

    if not item then
        return
    end

    if item.cashRequired > getPlayerMoney(playerId) then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_NO_MONEY_FOR_ORDER,
            5000
        )
        return
    end

    if playerAlreadyHasItemOrder(playerIdentifier, itemId) then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_ITEM_ALREADY_ORDERED,
            5000
        )
        return
    end

    local currentCrypto = MySQL.query.await(
        "SELECT crypto FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )[1].crypto

    if currentCrypto < item.cryptoRequired then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_NO_CRYPTO_FOR_ORDER,
            5000
        )
        return
    end

    purchasesThisRestart[itemId] = (purchasesThisRestart[itemId] or 0) + 1

    if purchasesThisRestart[itemId] >= svConfig.storeItems[itemId].availablePerRestart then
        svConfig.storeItems[itemId].isSoldOut = true
    end

    removePlayerMoney(playerId, item.cashRequired)
    removePlayerCrypto(playerId, playerIdentifier, item.cryptoRequired)

    TriggerClientEvent(
        "rahe-boosting:client:infoNotification",
        playerId,
        translations.NOTIFICATION_TABLET_ORDER_SUCCESSFUL,
        7000
    )

    updateSharedData(playerId, playerIdentifier)
    loadStoreTabData(playerId)

    table.insert(pendingOrders, {
        owner = playerIdentifier,
        itemId = itemId,
        name = item.title
    })
end)

function playerAlreadyHasItemOrder(playerIdentifier, itemId)
    for _, order in ipairs(pendingOrders) do
        if order.owner == playerIdentifier and order.itemId == itemId then
            return true
        end
    end

    return false
end

RegisterNetEvent("rahe-boosting:server:requestOrders", function()
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local orders = getPlayerOrders(playerIdentifier)

    if #orders == 0 then
        notifyPlayer(playerId, translations.NOTIFICATION_GAME_NO_ORDERS, G_NOTIFICATION_TYPE_INFORM)
        return
    end

    TriggerClientEvent("rahe-boosting:client:showOrders", playerId, orders)
end)

RegisterNetEvent("rahe-boosting:server:acceptOrder", function(itemId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    for index, order in ipairs(pendingOrders) do
        if order.owner == playerIdentifier and order.itemId == itemId then
            giveOrder(playerId, itemId)
            notifyPlayer(playerId, translations.NOTIFICATION_GAME_ORDER_ACCEPTED, G_NOTIFICATION_TYPE_SUCCESS)
            table.remove(pendingOrders, index)
            return
        end
    end
end)

function giveOrder(playerId, itemId)
    for _, receiveItemId in ipairs(svConfig.storeItems[itemId].receiveItemIds) do
        giveItem(playerId, receiveItemId, 1)
    end
end

function getPlayerOrders(playerIdentifier)
    local orders = {}

    for _, order in ipairs(pendingOrders) do
        if order.owner == playerIdentifier then
            table.insert(orders, order)
        end
    end

    return orders
end
