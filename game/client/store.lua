local storePoint = lib.points.new(clConfig.orderLocation, 5, {})

function storePoint:onEnter()
    lib.showTextUI(translations.INTERACTION_OPEN_STORE, {
        position = clConfig.storeUiPosition,
        icon = clConfig.storeUiIcon
    })
end

function storePoint:onExit()
    lib.hideTextUI()
end

function storePoint:nearby()
    if clConfig.createStoreMarker then
        DrawMarker(
            2,
            self.coords.x, self.coords.y, self.coords.z,
            0.0, 0.0, 0.0,
            0.0, 180.0, 0.0,
            1.0, 1.0, 1.0,
            200, 20, 20, 50,
            false, true, 2,
            nil, nil, false
        )
    end

    if IsControlJustReleased(0, 38) then
        if self.currentDistance < 5 then
            TriggerServerEvent("rahe-boosting:server:requestOrders")
        else
            notifyPlayer(translations.NOTIFICATION_GAME_STORE_TOO_FAR, G_NOTIFICATION_TYPE_ERROR)
        end
    end
end

RegisterNetEvent("rahe-boosting:client:showOrders", function(orders)
    local options = {}

    for _, order in pairs(orders) do
        options[order.name] = {
            event = "rahe-boosting:client:acceptOrder",
            args = {
                itemId = order.itemId
            }
        }
    end

    lib.registerContext({
        id = "orders",
        title = translations.TEXT_STORE_MENU_TITLE,
        options = options
    })

    lib.showContext("orders")
end)

AddEventHandler("rahe-boosting:client:acceptOrder", function(data)
    TriggerServerEvent("rahe-boosting:server:acceptOrder", data.itemId)
end)
