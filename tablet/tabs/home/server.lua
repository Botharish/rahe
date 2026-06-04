local TAB_ID = "home"

playersInQueue = {}
lastStartedContractsByPlayer = {}

local lastGenerationByClass = {}
local generatedPerSessionByPlayer = {}
local generatedThisCycle = {}
local vehicleStealPrices = {}

local insertContractQuery = "INSERT INTO ra_boosting_contracts (owner_identifier, status, price, experience_gain, payout_cash, payout_crypto, vehicle_model, vehicle_model_name, vehicle_license_plate, vehicle_class, is_vehicle_tuned, expiration_date) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, TIMESTAMPADD(MINUTE, ?, CURRENT_TIMESTAMP()))"

RegisterNetEvent("rahe-boosting:server:tabDataRequested", function(tab)
    if tab == TAB_ID then
        loadHomeTabData(source)
    end
end)

function loadHomeTabData(playerId)
    local boostingData = getPlayerBoostingData(playerId)

    TriggerClientEvent("rahe-boosting:client:tabDataReceived", playerId, TAB_ID, {
        ownedContract = boostingData.ownedContract or "",
        availableContracts = boostingData.availableContracts,
        levelPercentage = getPlayerLevelPercentage(playerId)
    })
end

CreateThread(function()
    while true do
        Wait(60000 * svConfig.minutesBetweenGenerations)
        generateContracts(false)
    end
end)

AddEventHandler("playerDropped", function()
    removePlayerFromQueue(source)
end)

function generateContracts(isManual)
    local policeAmount = getOnDutyPoliceAmount()
    infoPrint(
        ("Starting the ^3contract generator^0 (^3%s^0 trigger). There are currently ^3%d^0 police online (^3%d^0 is required for ^3isImportant^0 classes to generate).")
            :format(isManual and "manual" or "automatic", policeAmount, svConfig.requiredPoliceAmount)
    )

    if not next(playersInQueue) then
        infoPrint("The ^3contract generator^0 stopped as there are no players in the queue.")
        return
    end

    MySQL.query(
        "SELECT * FROM ra_boosting_contracts WHERE owner_identifier IN (?) AND (status IN('AVAILABLE', 'BOUGHT', 'IN_PROGRESS', 'IN_PROGRESS_VIN'))",
        { playersInQueue },
        function(activeContracts)
            MySQL.query(
                "SELECT player_identifier, experience FROM ra_boosting_user_settings WHERE player_identifier IN (?)",
                { playersInQueue },
                function(playerRows)
                    local contractsByPlayer = getContractsSortedByCharacter(activeContracts or {})
                    local contractsToInsert = {}
                    generatedThisCycle = {}

                    for _, playerIdentifier in ipairs(playersInQueue) do
                        if not generatedThisCycle[playerIdentifier] then
                            local playerContracts = getContractsForPlayer(
                                playerIdentifier,
                                contractsByPlayer[playerIdentifier],
                                getPlayerBoostingExperience(playerIdentifier, playerRows or {}),
                                policeAmount
                            )

                            for _, contract in ipairs(playerContracts) do
                                table.insert(contractsToInsert, contract)
                            end

                            generatedThisCycle[playerIdentifier] = true
                        end
                    end

                    insertContracts(contractsToInsert, true)
                end
            )
        end
    )
end

function getContractsForPlayer(playerIdentifier, existingContracts, playerExperience, policeAmount)
    local contracts = {}
    local now = os.time()

    for _, classConfig in pairs(svConfig.vehicleClasses) do
        local canGenerate = true

        if classConfig.timeBetweenGenerations ~= 0 then
            local lastGeneration = lastGenerationByClass[classConfig.class]
            if lastGeneration and now - lastGeneration < classConfig.timeBetweenGenerations * 60 then
                canGenerate = false
            end
        end

        if canGenerate and classConfig.isImportant and policeAmount < svConfig.requiredPoliceAmount then
            canGenerate = false
        end

        if canGenerate and classConfig.maxContractsPerSession ~= 0 then
            generatedPerSessionByPlayer[playerIdentifier] = generatedPerSessionByPlayer[playerIdentifier] or {}
            local generatedAmount = generatedPerSessionByPlayer[playerIdentifier][classConfig.class] or 0

            if generatedAmount >= classConfig.maxContractsPerSession then
                canGenerate = false
            end
        end

        if canGenerate and playerExperience < classConfig.xpRequired then
            canGenerate = false
        end

        if canGenerate and getContractTypeAmount(existingContracts, classConfig.class) >= classConfig.maxContractsOfType then
            canGenerate = false
        end

        if canGenerate then
            local contract = getClassContractForPlayer(playerIdentifier, classConfig, true)
            if contract then
                table.insert(contracts, contract)
            end
        end
    end

    return contracts
end

function getClassContractForPlayer(playerIdentifier, classConfig, shouldUseGenerationChance)
    if shouldUseGenerationChance and math.random(0, 100) > classConfig.generationPercentage then
        return nil
    end

    lastGenerationByClass[classConfig.class] = os.time()

    generatedPerSessionByPlayer[playerIdentifier] = generatedPerSessionByPlayer[playerIdentifier] or {}
    generatedPerSessionByPlayer[playerIdentifier][classConfig.class] =
        (generatedPerSessionByPlayer[playerIdentifier][classConfig.class] or 0) + 1

    local vehicle = getRandomVehicleForClass(classConfig.class)
    local contract = generateContractForPlayer(playerIdentifier, classConfig, vehicle)

    if shouldUseGenerationChance then
        contract.expirationMinutes = math.random(60, 180)
    end

    return contract
end

function getRandomVehicleForClass(classId)
    local availableVehicles = {}
    local vehicles = supportedVehicles

    if shConfig.isBls then
        vehicles = exports.veh_shop:getVehicleList()
    end

    for _, vehicle in ipairs(vehicles) do
        if vehicle.class == classId and (not shConfig.isBls or vehicle.type == "CAR") then
            table.insert(availableVehicles, vehicle)
        end
    end

    return availableVehicles[math.random(1, #availableVehicles)]
end

function getContractTypeAmount(contracts, classId)
    local amount = 0

    for _, contract in ipairs(contracts or {}) do
        if contract.vehicle_class == classId then
            amount = amount + 1
        end
    end

    return amount
end

function getPlayerBoostingExperience(playerIdentifier, playerRows)
    for _, playerData in ipairs(playerRows or {}) do
        if playerData.player_identifier == playerIdentifier then
            return playerData.experience
        end
    end

    return 0
end

function getContractsSortedByCharacter(contracts)
    local sorted = {}

    for _, contract in ipairs(contracts or {}) do
        sorted[contract.owner_identifier] = sorted[contract.owner_identifier] or {}
        table.insert(sorted[contract.owner_identifier], contract)
    end

    return sorted
end

function getPlayerBoostingData(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)

    MySQL.query.await(
        "DELETE FROM ra_boosting_contracts WHERE owner_identifier = ? AND CURRENT_TIMESTAMP() > expiration_date AND status != 'COMPLETED'",
        { playerIdentifier }
    )

    local availableContracts = MySQL.query.await(
        "SELECT bc.*, TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date) AS hours_to, TIMESTAMPDIFF(MINUTE, CURRENT_TIMESTAMP(), bc.expiration_date) - (60 * TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date)) AS minutes_to FROM ra_boosting_contracts bc WHERE status = 'AVAILABLE' AND owner_identifier = ? ORDER BY expiration_date ASC",
        { playerIdentifier }
    )

    local groupData = getGroupDataForPlayer(playerIdentifier)
    local ownedContract = nil

    if groupData then
        ownedContract = getGroupOwnedContract(groupData.contract.id)

        if ownedContract and ownedContract.hours_to < 0 and ownedContract.minutes_to < 0 then
            MySQL.query.await("DELETE FROM ra_boosting_contracts WHERE id = ?", { ownedContract.id })
            removeGroupContract(ownedContract.id)
            ownedContract = nil
        end

        if ownedContract then
            local classConfig = getVehicleClassFromId(ownedContract.vehicle_class)
            ownedContract.groupData = {
                isPlayerOwner = groupData.ownerIdentifier == playerIdentifier,
                bonusAvailable = svConfig.splitExperienceInGroups and classConfig.bonusExperienceMultiplier > 1,
                bonusMinimumMembers = classConfig.bonusExperienceMinimumMembers,
                bonusMultiplier = classConfig.bonusExperienceMultiplier,
                participants = groupData.participants
            }
        end
    else
        ownedContract = getOwnedContract(playerIdentifier)
    end

    return {
        availableContracts = availableContracts,
        ownedContract = ownedContract
    }
end

function getGroupOwnedContract(contractId)
    return MySQL.single.await(
        "SELECT bc.*, TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date) AS hours_to, TIMESTAMPDIFF(MINUTE, CURRENT_TIMESTAMP(), bc.expiration_date) - (60 * TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date)) AS minutes_to FROM ra_boosting_contracts bc WHERE (status = 'IN_PROGRESS' OR status = 'BOUGHT' OR status = 'IN_PROGRESS_VIN') AND id = ?",
        { contractId }
    )
end

function getOwnedContract(playerIdentifier)
    return MySQL.single.await(
        "SELECT bc.*, TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date) AS hours_to, TIMESTAMPDIFF(MINUTE, CURRENT_TIMESTAMP(), bc.expiration_date) - (60 * TIMESTAMPDIFF(HOUR, CURRENT_TIMESTAMP(), bc.expiration_date)) AS minutes_to FROM ra_boosting_contracts bc WHERE (status = 'IN_PROGRESS' OR status = 'BOUGHT' OR status = 'IN_PROGRESS_VIN') AND owner_identifier = ?",
        { playerIdentifier }
    )
end

function getPlayerLevelPercentage(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)
    local playerData = MySQL.single.await(
        "SELECT experience FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )

    local experience = playerData.experience
    local previousClass = svConfig.vehicleClasses[#svConfig.vehicleClasses]

    for index, classConfig in ipairs(svConfig.vehicleClasses) do
        if experience >= classConfig.xpRequired then
            if index == 1 then
                return 100
            end

            previousClass = svConfig.vehicleClasses[index - 1]
            return math.floor(((experience - classConfig.xpRequired) / (previousClass.xpRequired - classConfig.xpRequired)) * 100)
        end
    end

    return 0
end

function generateInitialContractsIfNeeded(playerId, playerIdentifier)
    local contractCount = MySQL.scalar.await(
        "SELECT COUNT(*) FROM ra_boosting_contracts WHERE owner_identifier = ?",
        { playerIdentifier }
    )

    if contractCount ~= 0 then
        return
    end

    MySQL.update.await(
        "UPDATE ra_boosting_user_settings SET is_initialized = 1 WHERE player_identifier = ?",
        { playerIdentifier }
    )

    insertContracts(generatePlayerStarterContracts(playerIdentifier), false)
end

function generatePlayerStarterContracts(playerIdentifier)
    local contracts = {}
    local classConfig = svConfig.vehicleClasses[#svConfig.vehicleClasses]

    for _ = 1, svConfig.initialContractAmount do
        local vehicle = getRandomVehicleForClass(classConfig.class)
        table.insert(contracts, generateContractForPlayer(playerIdentifier, classConfig, vehicle))
    end

    return contracts
end

function generateContractForPlayer(playerIdentifier, classConfig, vehicle)
    local isTuned = math.random(0, 100) <= classConfig.tuningChance

    return {
        playerIdentifier = playerIdentifier,
        status = "AVAILABLE",
        price = math.random(classConfig.priceMin, classConfig.priceMax),
        experienceGain = classConfig.experiencePerJob,
        rewardCash = math.random(classConfig.rewardCashMin, classConfig.rewardCashMax),
        rewardCrypto = math.random(classConfig.rewardCryptoMin, classConfig.rewardCryptoMax),
        vehicleModel = vehicle.model,
        vehicleModelName = vehicle.name,
        vehicleLicensePlate = generateLicensePlate(),
        vehicleClass = classConfig.class,
        isTuned = isTuned,
        expirationMinutes = math.random(60, 180)
    }
end

function insertContracts(contracts, shouldNotifyPlayers)
    if not contracts or #contracts == 0 then
        infoPrint("No contracts were generated by the ^3contract generator^0.")
        return
    end

    local parameters = {}

    for index, contract in ipairs(contracts) do
        parameters[index] = {
            contract.playerIdentifier,
            contract.status,
            contract.price,
            contract.experienceGain,
            contract.rewardCash,
            contract.rewardCrypto,
            contract.vehicleModel,
            contract.vehicleModelName,
            contract.vehicleLicensePlate,
            contract.vehicleClass,
            contract.isTuned,
            contract.expirationMinutes
        }
    end

    MySQL.prepare(insertContractQuery, parameters, function()
        infoPrint(("Generated ^3%d^0 %s."):format(#contracts, #contracts == 1 and "contract" or "contracts"))

        if shouldNotifyPlayers then
            TriggerClientEvent("rahe-boosting:client:contractsUpdated", -1)
        end
    end)
end

function getContractDbData(contractId)
    return MySQL.single.await("SELECT * FROM ra_boosting_contracts WHERE id = ?", { contractId })
end

RegisterNetEvent("rahe-boosting:server:acceptContract", function(contractId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if getPlayerActiveContract(playerIdentifier) or getPlayerGroupId(playerIdentifier) then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_ALREADY_ACTIVE,
            5000
        )
        return
    end

    local contract = getContractDbData(contractId)
    if not contract or contract.owner_identifier ~= playerIdentifier or contract.status ~= "AVAILABLE" then
        return
    end

    if not removePlayerCrypto(playerId, playerIdentifier, contract.price) then
        return
    end

    MySQL.update("UPDATE ra_boosting_contracts SET status = 'BOUGHT' WHERE id = ?", { contractId }, function()
        loadHomeTabData(playerId)
    end)
end)

RegisterNetEvent("rahe-boosting:server:startContract", function(contractId, startType)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local contract = getContractDbData(contractId)

    if not contract or contract.owner_identifier ~= playerIdentifier or contract.status ~= "BOUGHT" then
        return
    end

    if startType == "STEAL" and not svConfig.vinScratchingEnabled then
        notifyPlayerTablet(playerId, translations["NOTIFICATION_TABLET_VIN_SCRATCHING_NOT_AVAILABLE"])
        return
    end

    local contractType = contractHasGroup(contractId) and "GROUP" or "PERSONAL"
    local newStatus = startType == "STEAL" and "IN_PROGRESS_VIN" or "IN_PROGRESS"

    if startType == "STEAL" then
        local price = vehicleStealPrices[contractId] or 0

        if getPlayerCryptoAmount(playerIdentifier) < price then
            TriggerClientEvent(
                "rahe-boosting:client:errorNotification",
                playerId,
                translations.NOTIFICATION_TABLET_NO_CRYPTO,
                5000
            )
            return
        end

        removePlayerCrypto(playerId, playerIdentifier, price)
    end

    MySQL.update.await("UPDATE ra_boosting_contracts SET status = ? WHERE id = ?", { newStatus, contractId })
    contract.status = newStatus

    startGameContract(playerId, contract, playerIdentifier, contractType)
end)

function getPlayerAlias(playerIdentifier)
    return MySQL.single.await("SELECT experience FROM ra_boosting_user_settings WHERE player_identifier = ?", { playerIdentifier })
end

RegisterNetEvent("rahe-boosting:server:transferContract", function(contractId, recipientIdentifier)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local contract = getContractDbData(contractId)

    if not contract or contract.owner_identifier ~= playerIdentifier then
        return
    end

    MySQL.single(
        "SELECT player_identifier, experience FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { recipientIdentifier },
        function(recipient)
            if not recipient then
                TriggerClientEvent(
                    "rahe-boosting:client:errorNotification",
                    playerId,
                    translations["NOTIFICATION_TABLET_ERROR_ADMIN_IDENTIFIER_INVALID"],
                    5000
                )
                return
            end

            if recipientIdentifier:lower() == playerIdentifier:lower() then
                return
            end

            if recipient.experience < getVehicleClassFromId(contract.vehicle_class).xpRequired then
                TriggerClientEvent(
                    "rahe-boosting:client:errorNotification",
                    playerId,
                    translations["NOTIFICATION_TABLET_ERROR_RECIPIENT_LEVEL"],
                    5000
                )
                return
            end

            MySQL.update(
                "UPDATE ra_boosting_contracts SET status = 'AVAILABLE', price = 0, owner_identifier = ? WHERE id = ?",
                { recipient.player_identifier, contractId },
                function()
                    TriggerClientEvent(
                        "rahe-boosting:client:infoNotification",
                        playerId,
                        translations["NOTIFICATION_TABLET_INFO_CONTRACT_TRANSFERRED"]:format(recipientIdentifier),
                        5000
                    )

                    loadHomeTabData(playerId)
                end
            )
        end
    )
end)

RegisterNetEvent("rahe-boosting:server:cancelContract", function(contractId, vehicleNetId)
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)
    local contract = getContractDbData(contractId)

    if not contract or contract.owner_identifier ~= playerIdentifier then
        return
    end

    MySQL.query("DELETE FROM ra_boosting_contracts WHERE id = ?", { contractId }, function()
        lastStartedContractsByPlayer[playerIdentifier] = nil

        if contractHasGroup(contractId) then
            removeGroupContract(contractId)
        end

        loadHomeTabData(playerId)
    end)

    if vehicleNetId then
        local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
        if DoesEntityExist(vehicle) then
            DeleteEntity(vehicle)
        end
    end
end)

lib.callback.register("rahe-boosting:server:getVehicleStealPrice", function(source, contractId)
    if vehicleStealPrices[contractId] then
        return vehicleStealPrices[contractId]
    end

    local contract = getContractDbData(contractId)
    local classConfig = getVehicleClassFromId(contract.vehicle_class)

    vehicleStealPrices[contractId] = math.random(classConfig.minScratchPrice, classConfig.maxScratchPrice)
    return vehicleStealPrices[contractId]
end)

function removePlayerCrypto(playerId, playerIdentifier, amount)
    if amount > getPlayerCryptoAmount(playerIdentifier) then
        TriggerClientEvent(
            "rahe-boosting:client:errorNotification",
            playerId,
            translations.NOTIFICATION_TABLET_NO_CRYPTO,
            5000
        )
        return false
    end

    MySQL.update.await(
        "UPDATE ra_boosting_user_settings SET crypto = crypto - ? WHERE player_identifier = ?",
        { amount, playerIdentifier }
    )

    return true
end

function getPlayerCryptoAmount(playerIdentifier)
    return MySQL.scalar.await(
        "SELECT crypto FROM ra_boosting_user_settings WHERE player_identifier = ?",
        { playerIdentifier }
    )
end

local function randomChance(chance)
    return math.random(0, 100) < chance
end

local function randomOffset()
    local maxOffset = math.floor(svConfig.vehicleAreaMaximumOffset)
    return math.random(-maxOffset, maxOffset)
end

function getGameContractData(contract, ownerIdentifier, contractType)
    local classConfig = getVehicleClassFromId(contract.vehicle_class)
    local riskChances = classConfig.riskChances
    local risks = {
        doorsLocked = false,
        advancedLock = false,
        advancedSystem = false,
        npcs = false
    }

    local deliveryLocation = shConfig.deliveryCoords[math.random(1, #shConfig.deliveryCoords)]
    local pickUpLocation
    local pickupIndex

    if classConfig.isImportant then
        pickupIndex = math.random(1, #shConfig.advancedVehicleCoords)
        pickUpLocation = shConfig.advancedVehicleCoords[pickupIndex].carCoords
    else
        pickupIndex = math.random(1, #shConfig.vehicleCoords)
        pickUpLocation = shConfig.vehicleCoords[pickupIndex]
    end

    risks.advancedSystem = randomChance(riskChances.advancedSystemChance)
    risks.doorsLocked = randomChance(riskChances.doorsLocked)
    risks.advancedLock = randomChance(riskChances.advancedLockChance)

    if classConfig.isImportant and randomChance(riskChances.npcChance) then
        risks.npcs = true
        risks.npcCoords = shConfig.advancedVehicleCoords[pickupIndex].peds
    end

    return {
        id = contract.id,
        ownerIdentifier = ownerIdentifier,
        licensePlate = contract.vehicle_license_plate,
        isVehicleTuned = contract.is_vehicle_tuned,
        pickUpLocation = pickUpLocation,
        areaXOffset = randomOffset(),
        areaYOffset = randomOffset(),
        deliveryLocation = deliveryLocation,
        vehicleModel = contract.vehicle_model,
        vehicleModelName = contract.vehicle_model_name,
        vehicleClass = contract.vehicle_class,
        risks = risks,
        type = contractType,
        vehicleSpawned = false
    }
end

function startGameContract(playerId, contract, ownerIdentifier, contractType)
    local gameContract = getGameContractData(contract, ownerIdentifier, contractType)
    lastStartedContractsByPlayer[ownerIdentifier] = gameContract

    if contractType ~= "GROUP" then
        loadHomeTabData(playerId)
        TriggerClientEvent("rahe-boosting:client:startContract", playerId, gameContract, true)
        return
    end

    setGroupContractAsStarted(contract.id)
    syncGroupData(contract.id)
    sendGroupContract(contract.id, gameContract)
end

lib.callback.register("rahe-boosting:server:vehicleMarkedAsSpawned", function(source, contractId)
    if not isGroupVehicleSpawned(contractId) then
        setGroupVehicleAsSpawned(contractId)
        return true
    end

    return false
end)

RegisterNetEvent("rahe-boosting:server:setContractVehicleAsSpawned", function()
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if lastStartedContractsByPlayer[playerIdentifier] then
        lastStartedContractsByPlayer[playerIdentifier].vehicleSpawned = true
    end
end)

function getPlayerActiveContract(playerIdentifier)
    return MySQL.scalar.await(
        "SELECT 1 FROM ra_boosting_contracts WHERE owner_identifier = ? AND (status = 'BOUGHT' or status = 'IN_PROGRESS' or status = 'IN_PROGRESS_VIN')",
        { playerIdentifier }
    )
end

RegisterNetEvent("rahe-boosting:server:setEntityData", function(vehicleNetId, contractData)
    while not DoesEntityExist(NetworkGetEntityFromNetworkId(vehicleNetId)) do
        Wait(0)
    end

    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local classConfig = getVehicleClassFromId(contractData.vehicleClass)
    local groupIdentifiers = nil

    if contractHasGroup(contractData.id) then
        groupIdentifiers = getGroupPlayerIdentifiers(contractData.id)
    end

    Entity(vehicle).state.boostingData = {
        cid = contractData.ownerIdentifier,
        groupIdentifiers = groupIdentifiers,
        class = contractData.vehicleClass,
        isImportant = classConfig.isImportant,
        gpsHackMinTime = classConfig.gpsHackMinTime,
        gpsHackMaxTime = classConfig.gpsHackMaxTime,
        advancedLock = contractData.risks.advancedLock,
        advancedSystem = contractData.risks.advancedSystem,
        advancedSystemDoorsHacked = false,
        advancedSystemEngineHacked = false,
        npcs = contractData.risks.npcs,
        npcCoords = contractData.risks.npcCoords,
        npcsSpawned = false
    }
end)

RegisterServerEvent("rahe-boosting:server:addPlayerCharacterToQueue")
AddEventHandler("rahe-boosting:server:addPlayerCharacterToQueue", function()
    local playerId = source
    local playerIdentifier = getPlayerIdentifier(playerId)

    if getCharacterQueueIndex(playerIdentifier) == -1 then
        table.insert(playersInQueue, playerIdentifier)

        TriggerClientEvent(
            "rahe-boosting:client:infoNotification",
            playerId,
            translations.NOTIFICATION_TABLET_IN_QUEUE,
            3000
        )
    end
end)

RegisterServerEvent("rahe-boosting:server:removePlayerCharacterFromQueue")
AddEventHandler("rahe-boosting:server:removePlayerCharacterFromQueue", function()
    local playerId = source

    removePlayerFromQueue(playerId)

    TriggerClientEvent(
        "rahe-boosting:client:infoNotification",
        playerId,
        translations.NOTIFICATION_TABLET_OUT_OF_QUEUE,
        3000
    )
end)

function removePlayerFromQueue(playerId)
    local playerIdentifier = getPlayerIdentifier(playerId)
    local queueIndex = getCharacterQueueIndex(playerIdentifier)

    if queueIndex ~= -1 then
        table.remove(playersInQueue, queueIndex)
    end
end

function getCharacterQueueIndex(playerIdentifier)
    for index, queuedIdentifier in ipairs(playersInQueue) do
        if queuedIdentifier == playerIdentifier then
            return index
        end
    end

    return -1
end
