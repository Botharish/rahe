local TAB_ID = "history"

local completedContractsQuery = [[
    SELECT
        rbc.payout_cash,
        rbc.payout_crypto,
        rbc.employer,
        rbc.vehicle_model_name,
        rbc.vehicle_license_plate,
        rbc.vehicle_class,
        rbc.is_vehicle_tuned,
        TIMESTAMPDIFF(DAY, rbc.expiration_date, CURRENT_TIMESTAMP()) AS days_ago
    FROM ra_boosting_contracts rbc
        WHERE rbc.status = 'COMPLETED' AND owner_identifier = ?
    ORDER BY rbc.expiration_date DESC
    LIMIT 100
]]

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadHistoryTabData(source)
    end
end)

function loadHistoryTabData(playerId)
    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
        completedContracts = getPlayerCompletedContracts(playerId)
    })
end

function getPlayerCompletedContracts(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)
    local contracts = MySQL.query.await(completedContractsQuery, { playerIdentifier })

    for _, contract in ipairs(contracts) do
        if contract.days_ago < 0 then
            contract.days_ago = 0
        end
    end

    return contracts
end
