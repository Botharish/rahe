RegisterNetEvent("rahe-boosting:client:contractsUpdated", function()
    if guiOpen then
        TriggerServerEvent("rahe-boosting:server:tabDataRequested", "home")
    end
end)

RegisterNUICallback("acceptContract", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:acceptContract", data.contractId)
end)

RegisterNUICallback("startContract", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:startContract", data.contractId)
end)

RegisterNUICallback("stealContract", function(data, cb)
    cb("ok")

    lib.callback("rahe-boosting:server:getVehicleStealPrice", false, function(price)
        local result = lib.inputDialog(
            string.format(translations.TEXT_INPUT_DIALOG_VIN_SCRATCH, price, translations.GENERAL_CRYPTO),
            {}
        )

        if not result then
            return
        end

        TriggerServerEvent("rahe-boosting:server:startContract", data.contractId, "STEAL")
    end, data.contractId)
end)

RegisterNUICallback("transferContract", function(data, cb)
    cb("ok")

    local result = lib.inputDialog(string.format(translations.TEXT_INPUT_DIALOG_TRANSFER), {
        {
            type = "input",
            label = translations.TEXT_INPUT_DIALOG_IDENTIFIER
        }
    })

    if not result then
        return
    end

    TriggerServerEvent("rahe-boosting:server:transferContract", data.contractId, result[1])
end)

RegisterNUICallback("cancelContract", function(data, cb)
    cb("ok")

    local vehicleNetId = activeVehicle and VehToNet(activeVehicle) or nil
    TriggerServerEvent("rahe-boosting:server:cancelContract", data.contractId, vehicleNetId)

    vehicleData = {}
    destroyVehicleDropOffPoint()
    destroyVehicleSpawnPoint()
    deleteBlips()
end)

RegisterNUICallback("joinQueue", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:addPlayerCharacterToQueue")
end)

RegisterNUICallback("leaveQueue", function(data, cb)
    cb("ok")

    TriggerServerEvent("rahe-boosting:server:removePlayerCharacterFromQueue")
end)

RegisterNetEvent("rahe-boosting:client:hideLeaderboard", function()
    SendNUIMessage({
        action = "hideLeaderboard"
    })
end)

RegisterNetEvent("rahe-boosting:client:newActiveTab", function(tab)
    SendNUIMessage({
        action = "showTab",
        tab = tab
    })
end)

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
