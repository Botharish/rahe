local activeContract = nil
local deliveryBlip = nil
local pickupAreaBlip = nil
local pickupAreaPoint = nil
local vehicleSpawnPoint = nil
local dropOffPoint = nil
local dropOffDealer = nil

local hackPosition = nil
local hackVehicle = nil
local currentHackIsImportant = nil

RegisterNetEvent("rahe-boosting:client:startContract", function(contract, shouldShowStartedMessage)
    activeContract = contract

    if not contract.vehicleSpawned then
        createVehicleSpawnPoint()
    end

    createBlips(not contract.vehicleSpawned, contract.areaXOffset, contract.areaYOffset)
    createVehicleDropOffPoint()

    local message
    if shouldShowStartedMessage then
        message = translations.NOTIFICATION_TABLET_CONTRACT_STARTED
    elseif not contract.vehicleSpawned then
        message = translations["NOTIFICATION_TABLET_CONTRACT_RECOVERED_FULLY"]
    else
        message = translations["NOTIFICATION_TABLET_CONTRACT_RECOVERED_PARTIALLY"]
    end

    TriggerEvent("rahe-boosting:client:infoNotification", message, 7000)
end)

function createBlips(showPickupArea, areaXOffset, areaYOffset)
    deleteBlips()

    pickupAreaPoint = lib.points.new({
        coords = vector3(
            activeContract.pickUpLocation.x + areaXOffset,
            activeContract.pickUpLocation.y + areaYOffset,
            activeContract.pickUpLocation.z
        ),
        distance = clConfig.vehicleAreaRadius + 25
    })

    function pickupAreaPoint:onEnter()
        if self.hasEntered then
            return
        end

        self.hasEntered = true
        TriggerServerEvent("rahe-boosting:server:enteredArea", activeContract.id)
    end

    if showPickupArea then
        pickupAreaBlip = AddBlipForRadius(
            activeContract.pickUpLocation.x + areaXOffset,
            activeContract.pickUpLocation.y + areaYOffset,
            0.0,
            clConfig.vehicleAreaRadius
        )

        SetBlipSprite(pickupAreaBlip, 9)
        SetBlipColour(pickupAreaBlip, clConfig.pickUpAreaColor)
        SetBlipAlpha(pickupAreaBlip, 80)
    end

    deliveryBlip = AddBlipForCoord(
        activeContract.deliveryLocation.x,
        activeContract.deliveryLocation.y,
        activeContract.deliveryLocation.z
    )

    SetBlipSprite(deliveryBlip, clConfig.dropOffAreaBlipSprite)
    SetBlipColour(deliveryBlip, clConfig.dropOffAreaBlipColor)
    SetBlipAlpha(deliveryBlip, 200)
    SetBlipDisplay(deliveryBlip, 4)

    BeginTextCommandSetBlipName("STRING")
    AddTextComponentSubstringPlayerName(translations.LABEL_MAP_BLIP_DELIVER_HERE)
    EndTextCommandSetBlipName(deliveryBlip)
end

function deleteBlips()
    if DoesBlipExist(pickupAreaBlip) then
        RemoveBlip(pickupAreaBlip)
    end

    if DoesBlipExist(deliveryBlip) then
        RemoveBlip(deliveryBlip)
    end

    if pickupAreaPoint then
        pickupAreaPoint:remove()
        pickupAreaPoint = nil
    end
end

function createVehicleSpawnPoint()
    vehicleSpawnPoint = lib.points.new(
        vector3(activeContract.pickUpLocation.x, activeContract.pickUpLocation.y, activeContract.pickUpLocation.z),
        clConfig.vehicleCreationDistance,
        {}
    )

    function vehicleSpawnPoint:onEnter()
        if activeContract.type == "PERSONAL" then
            if activeContract.vehicleSpawned then
                return
            end

            activeContract.vehicleSpawned = true
            TriggerServerEvent("rahe-boosting:server:setContractVehicleAsSpawned")
            spawnBoostVehicle(activeContract)
            return
        end

        if activeContract.type == "GROUP" and not activeContract.vehicleSpawned then
            local shouldSpawnVehicle = lib.callback.await(
                "rahe-boosting:server:vehicleMarkedAsSpawned",
                false,
                activeContract.id
            )

            activeContract.vehicleSpawned = true

            if shouldSpawnVehicle then
                spawnBoostVehicle(activeContract)
            end
        end
    end
end

function createVehicleDropOffPoint()
    dropOffPoint = lib.points.new(
        vector3(activeContract.deliveryLocation.x, activeContract.deliveryLocation.y, activeContract.deliveryLocation.z),
        20,
        {}
    )

    function dropOffPoint:onEnter()
        lib.showTextUI(translations.INTERACTION_VEHICLE_DROP_OFF, {
            position = clConfig.dropOffUiPosition,
            icon = clConfig.dropOffUiIcon
        })

        createDealer()
    end

    function dropOffPoint:onExit()
        lib.hideTextUI()

        if dropOffDealer then
            destroyDealer()
        end
    end

    local shouldDrawMarker = clConfig.createDropOffMarker
    local dropOffKeybind = clConfig.dropOffKeybind

    function dropOffPoint:nearby()
        if shouldDrawMarker then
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

        if IsControlJustReleased(0, dropOffKeybind) then
            if self.currentDistance < 5 then
                deliverVehicle()
            else
                notifyPlayer(translations.NOTIFICATION_GAME_DROP_OFF_TOO_FAR, G_NOTIFICATION_TYPE_ERROR)
            end
        end
    end
end

function destroyVehicleSpawnPoint()
    if vehicleSpawnPoint then
        vehicleSpawnPoint:remove()
        vehicleSpawnPoint = nil
    end
end

function destroyVehicleDropOffPoint()
    if dropOffPoint then
        lib.hideTextUI()
        dropOffPoint:remove()
        dropOffPoint = nil
    end
end

function createDealer()
    if not clConfig.createDropOffNpc then
        return
    end

    local model = GetHashKey(clConfig.dropOffNpcModels[math.random(1, #clConfig.dropOffNpcModels)])
    lib.requestModel(model)

    dropOffDealer = CreatePed(
        1,
        model,
        activeContract.deliveryLocation.x,
        activeContract.deliveryLocation.y,
        activeContract.deliveryLocation.z - 1.0,
        activeContract.deliveryLocation.h,
        false,
        true
    )

    SetBlockingOfNonTemporaryEvents(dropOffDealer, true)
    SetPedTalk(dropOffDealer)
    SetPedCanPlayAmbientAnims(dropOffDealer, true)
    SetPedCanRagdollFromPlayerImpact(dropOffDealer, false)
    SetEntityInvincible(dropOffDealer, true)
    FreezeEntityPosition(dropOffDealer, false)
    TaskStartScenarioInPlace(dropOffDealer, clConfig.dropOffPedAnim, 0, true)
end

function destroyDealer()
    if not clConfig.createDropOffNpc or not dropOffDealer then
        return
    end

    DeleteEntity(dropOffDealer)
    dropOffDealer = nil
end

function applyVehicleTuning(vehicle)
    if not DoesEntityExist(vehicle) or not IsEntityAVehicle(vehicle) then
        return
    end

    SetVehicleModKit(vehicle, 0)

    for _, modIndex in ipairs(clConfig.tunedVehiclePerformanceModIndices) do
        SetVehicleMod(vehicle, modIndex, GetNumVehicleMods(vehicle, modIndex) - 1, false)
    end

    if clConfig.tunedVehicleToggleTurbo then
        ToggleVehicleMod(vehicle, 18, true)
    end

    for _, modIndex in ipairs(clConfig.tunedVehicleVisualModIndices) do
        local maxMod = GetNumVehicleMods(vehicle, modIndex) - 1
        if maxMod >= 0 then
            SetVehicleMod(vehicle, modIndex, math.random(-1, maxMod), false)
        end
    end

    SetVehicleColours(vehicle, math.random(0, 157), math.random(0, 157))
end

local function handleHackingDeviceResult(success)
    if success then
        if hackPosition == "INSIDE" then
            local plate = GetVehicleNumberPlateText(hackVehicle)

            unlockVehicleDoors(hackVehicle)
            SetNetworkIdCanMigrate(VehToNet(hackVehicle), true)
            SetEntityAsMissionEntity(hackVehicle, 0, 0)
            SetVehicleHasBeenOwnedByPlayer(hackVehicle, true)

            TriggerServerEvent("rahe-boosting:server:startVehicleTracking", VehToNet(hackVehicle))
            TriggerServerEvent("rahe-boosting:server:vehicleHacked", VehToNet(hackVehicle), "ENGINE")

            if currentHackIsImportant then
                TriggerEvent(
                    "rahe-boosting:client:importantBoostStarted",
                    GetEntityCoords(PlayerPedId()),
                    GetVehiclePedIsIn(PlayerPedId()),
                    currentHackClass
                )

                notifyPlayer(translations.NOTIFICATION_GAME_GPS_TRACKER_INSTALLED, G_NOTIFICATION_TYPE_INFORM)
            end

            Wait(1000)
            TriggerEvent("rahe-boosting:client:giveKeys", hackVehicle, plate)
            notifyPlayer(translations.NOTIFICATION_GAME_VEHICLE_HACKED, G_NOTIFICATION_TYPE_SUCCESS)
            isInEscapingCar = true
            return
        end

        if hackPosition == "OUTSIDE" then
            unlockVehicleDoors(hackVehicle)
            TriggerServerEvent("rahe-boosting:server:vehicleHacked", VehToNet(hackVehicle), "DOOR")
            notifyPlayer(translations.NOTIFICATION_GAME_VEHICLE_OPENED, G_NOTIFICATION_TYPE_SUCCESS)
        end

        return
    end

    notifyPlayer(translations.NOTIFICATION_GAME_HACKING_FAILED, G_NOTIFICATION_TYPE_ERROR)
    hackType = nil
end

function useHackingDevice()
    local ped = cache.ped
    hackVehicle = GetVehiclePedIsUsing(ped)
    hackPosition = "INSIDE"
    currentHackIsImportant = false

    if hackVehicle == 0 then
        local coords = GetEntityCoords(ped)
        hackVehicle = GetClosestVehicle(coords.x, coords.y, coords.z, 3.0, 0, 127)
        hackPosition = "OUTSIDE"
    end

    if hackVehicle == 0 then
        notifyPlayer(translations["NOTIFICATION_GAME_HACKING_VEHICLE_NOT_FOUND"], G_NOTIFICATION_TYPE_ERROR)
        hackPosition = nil
        return
    end

    local boostingData = Entity(hackVehicle).state.boostingData
    if not boostingData or not boostingData.advancedSystem then
        return
    end

    if hackPosition == "INSIDE" and boostingData.advancedSystemEngineHacked then
        return
    end

    currentHackClass = boostingData.class
    currentHackIsImportant = true

    if hackPosition == "OUTSIDE" and boostingData.npcs and not boostingData.npcsSpawned then
        local model = GetHashKey(clConfig.pickUpAreaNpcModels[math.random(1, #clConfig.pickUpAreaNpcModels)])
        local guardAmount = 5

        lib.requestModel(model)

        boostingData.npcsSpawned = true
        Entity(hackVehicle).state.boostingData = boostingData

        createVehicleGuardPeds(guardAmount, model, boostingData.npcCoords)
    end

    notifyPlayer(translations.NOTIFICATION_GAME_HACKING_STARTING, G_NOTIFICATION_TYPE_INFORM)

    TriggerEvent(
        "rahe-hackingdevice:start-hacking",
        "NUMERIC",
        "NORMAL",
        math.random(25, 30),
        handleHackingDeviceResult
    )
end

function getVehicleInDirection(fromCoords, toCoords)
    local heightOffset = 0
    local vehicle = nil

    for _ = 0, 100 do
        local rayHandle = CastRayPointToPoint(
            fromCoords.x, fromCoords.y, fromCoords.z,
            toCoords.x, toCoords.y, toCoords.z + heightOffset,
            10,
            PlayerPedId(),
            0
        )

        local _, _, _, _, hitEntity = GetRaycastResult(rayHandle)
        vehicle = hitEntity
        heightOffset = heightOffset - 1

        if vehicle ~= 0 then
            break
        end
    end

    if vehicle and vehicle ~= 0 and Vdist2(fromCoords, GetEntityCoords(vehicle)) <= 25 then
        return vehicle
    end

    return 0
end

function deliverVehicle()
    local vehicle = GetVehiclePedIsIn(cache.ped, false)

    if vehicle == 0 then
        notifyPlayer(translations.NOTIFICATION_GAME_NOT_IN_VEHICLE, G_NOTIFICATION_TYPE_ERROR)
        return
    end

    if GetVehicleNumberPlateText(vehicle) ~= activeContract.licensePlate then
        notifyPlayer(translations.NOTIFICATION_GAME_INVALID_VEHICLE, G_NOTIFICATION_TYPE_ERROR)
        return
    end

    TriggerServerEvent("rahe-boosting:server:requestVehicleDelivery", lib.getVehicleProperties(vehicle))
end

RegisterNetEvent("rahe-boosting:client:resetData", function()
    destroyVehicleDropOffPoint()
    destroyVehicleSpawnPoint()

    activeContract = nil
    activeVehicle = nil

    deleteBlips()
end)

RegisterNetEvent("rahe-boosting:client:successfulDelivery", function()
    local vehicle = GetVehiclePedIsIn(cache.ped, false)

    TaskLeaveVehicle(cache.ped, vehicle, 1)

    if dropOffDealer ~= nil then
        ClearPedTasksImmediately(dropOffDealer)
        Wait(1500)
        TaskEnterVehicle(dropOffDealer, vehicle, 2.0, -1, 1, 1, 0)
        SetEntityAsNoLongerNeeded(dropOffDealer)
    end

    Wait(15000)
    destroyDealer()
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

function GetPedVehicleSeat(ped)
    local vehicle = GetVehiclePedIsIn(ped, false)

    for seat = -2, GetVehicleMaxNumberOfPassengers(vehicle) do
        if GetPedInVehicleSeat(vehicle, seat) == ped then
            return seat
        end
    end

    return -2
end

local function waitFor(predicate, name, value, timeout)
    timeout = timeout or 1000
    local originalTimeout = timeout

    while not predicate(value) do
        Wait(0)
        timeout = timeout - 1

        if timeout < 1 then
            return print(("Unable to load %s after %s ticks (%s)"):format(name, originalTimeout, value))
        end
    end

    return value
end

function requestModel(model, timeout)
    model = tonumber(model) or joaat(model)

    if HasModelLoaded(model) then
        return model
    end

    assert(IsModelValid(model), ("Attempted to load an invalid model (%s)"):format(model))

    RequestModel(model)
    return waitFor(HasModelLoaded, "model", model, timeout)
end
