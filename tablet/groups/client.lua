RegisterNUICallback("requestJoinGroup", function(data, cb)
    cb("ok")

    local contractId = data.contractId
    local numericContractId = tonumber(contractId)

    if not contractId or contractId == "" or not numericContractId then
        TriggerEvent(
            "rahe-boosting:client:errorNotification",
            translations["NOTIFICATION_TABLET_GROUP_NO_NUMBER_INSERTED"],
            5000
        )
        return
    end

    lib.callback.await("rahe-boosting:server:requestJoinGroup", false, numericContractId)
end)

RegisterNUICallback("requestResponse", function(data, cb)
    cb("ok")

    TriggerServerEvent(
        "rahe-boosting:server:requestResponse",
        data.contractId,
        data.participantIdentifier,
        data.requestResponse
    )
end)

RegisterNUICallback("kick", function(data, cb)
    cb("ok")

    TriggerServerEvent(
        "rahe-boosting:server:kickParticipant",
        data.contractId,
        data.participantIdentifier
    )
end)

RegisterNUICallback("changeContractGroupType", function(data, cb)
    cb("ok")

    TriggerServerEvent("changeContractGroupType", data.contractId)
end)
