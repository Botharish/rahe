local TAB_ID = "leaderboard"

local leaderboardEntries = nil
local sentPlayers = {}

local leaderboardQuery = [[
   SELECT
        rbus.player_identifier,
        rbus.alias,
        rbus.profile_picture,
        rbus.experience
    FROM ra_boosting_user_settings rbus ORDER BY rbus.experience DESC LIMIT 500
]]

local completedContractsQuery = [[
    SELECT
        owner_identifier,
        COUNT(*) AS contracts_completed,
        TIMESTAMPDIFF(DAY, MAX(expiration_date), CURRENT_TIMESTAMP()) AS last_contract_days_ago
    FROM ra_boosting_contracts
        WHERE STATUS = 'COMPLETED'
        GROUP BY owner_identifier
]]

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadLeaderboardTabData(source)
    end
end)

function loadLeaderboardTabData(playerId)
    if sentPlayers[playerId] then
        return
    end

    sentPlayers[playerId] = true

    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
        leaderboardEntries = leaderboardEntries
    })
end

CreateThread(function()
    while true do
        setLeaderboard()
        sentPlayers = {}
        Wait(3600000)
    end
end)

function setLeaderboard()
    local entries = MySQL.query.await(leaderboardQuery, {})
    local completedContracts = MySQL.query.await(completedContractsQuery, {})

    local function findCompletionStats(playerIdentifier)
        for _, stats in ipairs(completedContracts) do
            if stats.owner_identifier == playerIdentifier then
                return stats
            end
        end

        return nil
    end

    for _, entry in ipairs(entries) do
        local stats = findCompletionStats(entry.player_identifier)

        if not stats then
            entry.last_contract_days_ago = "-"
            entry.contract_count = 0
        else
            entry.last_contract_days_ago = stats.last_contract_days_ago < 0 and 0 or stats.last_contract_days_ago
            entry.contract_count = stats.contracts_completed
        end
    end

    leaderboardEntries = entries
end
