-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local allowUnassigned = false -- allows specific devices to NOT be assigned to any vehicle. cannot be enabled until input system supports it

local M = {}

local scenario
local vehicleNames     -- simple list of user-drivable vehicles, where the numeric index is the vehicleId. E.g. { "redCar", "bluecar" }
local vehicleIds       -- vehicleID assigned to each devName. 0 means not assigned. E.g. { 'xinput0'=3, 'xinput1'=1, 'keyboard'=0 }
local lastInputMS      -- store time of last steering event for each device. E.g. { 'xinput0'=146740389, 'keyboard'=1479999 }

local function isMultiseatScenario()
    if not scenario then return false end
    return scenario.playersCountRange.max > 1
end

-- return which devices are selected for each vehicle in UI. E.g. { "blackCar"={"xinput0", "keyboard"}, "redCar"={} }
local function getVehicleDevices()
  local vehicleDevices = {}
  for vehicleId, vehicleName in ipairs(vehicleNames) do
    vehicleDevices[vehicleName] = {}
  end
  for devName, vehicleId in pairs(vehicleIds) do
    if vehicleId > 0 then
      table.insert( vehicleDevices[ vehicleNames[vehicleId] ], devName )
    end
  end
  return vehicleDevices
end

-- return next playable vehicle (or '0' for unassigned vehicle)
local function getNextVehicleId( vehicleId, step )
  if allowUnassigned then
      local nChoices = tableSize(vehicleNames) + 1 -- the extra choice is "no vehicle assigned", represented by number 0
      return (vehicleId + step) % nChoices
  else
      local nChoices = tableSize(vehicleNames)
      return ((vehicleId - 1 + step) % nChoices) + 1 -- vehicleIds range is 1..N
  end
end

local function getVehicleInvalidStates()
  local state = {}
  state.invalidVehicles = {}
  local validVehicles = 0
  for vehicleName, devNames in pairs(getVehicleDevices()) do
    if tableSize(devNames) > 1 then
      state.invalidVehicles[vehicleName] = true
      state.errorMessage = vehicleName..' cannot be controlled by several players'
    end
    if scenario.vehicles[vehicleName].driver.required and tableSize(devNames) ~= 1 then
      state.invalidVehicles[vehicleName] = true
      state.errorMessage = "At least one player must drive vehicle "..vehicleName
    end

    if tableSize(devNames) == 1 and not state.invalidVehicles[vehicleName] then
      validVehicles = validVehicles + 1
    end
  end

  if not state.errorMessage and validVehicles < scenario.playersCountRange.min then
    state.errorMessage = 'At least '..tostring(scenario.playersCountRange.min)..' players are required'
  end

  if not state.errorMessage and validVehicles > scenario.playersCountRange.max then
    state.errorMessage = 'Only up to '..tostring(scenario.playersCountRange.max)..' players are allowed'
  end

  return state
end

local function updatePlayersUI()
  if not isMultiseatScenario() then return end

  local state = getVehicleInvalidStates()
  local data = { vehicles = {}, players = vehicleIds, playerValid = state.errorMessage == nil, inv = state.invalidVehicles, invalidMsg = state.errorMessage, devices = bindings.getDevices() }

  data.vehicles[0] = allowUnassigned and 'Unassigned' or "" -- empty string tells UI to hide that column
  for vehicleId, vehicleName in ipairs(vehicleNames) do
    data.vehicles[vehicleId] = vehicleName
    local vehicleObj = scenetree.findObject(vehicleName)
    if vehicleObj and vehicleObj.internalName and vehicleObj.internalName ~= "" then
      data.vehicles[vehicleId] = vehicleObj.internalName
    end
  end

  guihooks.trigger('PlayersChanged', data )
end

local function onFilteredInputChanged( devName, action, value)
  if not isMultiseatScenario() then return end

  if action ~= 'steering' and action ~= 'steer_left' and action ~= 'steer_right' then return end -- discard non-steering events
  if math.abs(value) < 0.2 then return end -- stop cycling vehicles when control is centered

  -- discard events that are too soon in time
  local now = Engine.Platform.getRealMilliseconds()
  local deltaMS = now - (lastInputMS[devName] or 0)
  if deltaMS < 500 then return end
  lastInputMS[devName] = now -- update last processed event

  -- process event - move player to new vehicle
  local step = (value > 0) and 1 or -1
  if action == "steer_left"  then step = -1 end
  if action == "steer_right" then step =  1 end
  vehicleIds[devName] = getNextVehicleId(vehicleIds[devName], step)
  updatePlayersUI()
end

local function onStartScenarioCountdown()
  if not isMultiseatScenario() then return end

  -- remove empty vehicles
  if scenario.vehicles and type(scenario.vehicles) == 'table' then
    local vehicleDevices = getVehicleDevices()
    for vehicleId, vehicleName in ipairs(vehicleNames) do
      if tableSize(vehicleDevices[vehicleName]) == 0 and scenario.vehicles[vehicleName].driver.removeIfEmpty then
          TorqueScript.eval('if(isObject('..vehicleName..')) {'..vehicleName..'.delete(); }')
      end
    end
  end

  -- reseat players in their new vehicles
  local assignedPlayers = bindings.getAssignedPlayers()
  for devName, vehicleId in pairs(vehicleIds) do
    local player = assignedPlayers[devName]
    if vehicleId == 0 then
      be:exitVehicle(player)
    else
      local vehicleName = vehicleNames[vehicleId]
      local vehicle = scenetree.findObject(vehicleName)
      if vehicle then
        be:enterVehicle(player, vehicle.obj)
      else
        log("E", "", "Couldn't find vehicle: "..dumps(vehicleName))
      end
    end
  end
end

local function init(sc)
  scenario = sc
  if not isMultiseatScenario() then return end

  local isRestricted = settings.getValue('restrictScenarios', true) or (campaign_campaigns and campaign_campaigns.getCampaignActive())
  core_gamestate.setGameState('multiseatscenario', sc.uilayout, isRestricted and 'scenario' or 'freeroam')

  vehicleNames   = {}
  vehicleIds     = {}
  lastInputMS    = {}
  local assignedPlayers = bindings.getAssignedPlayers()
  local defaultVehicleId = allowUnassigned and 0 or 1
  for devName, _ in pairs(assignedPlayers) do
    local devicetype = string.split(devName, "%D+")[1] -- strip trailing number, if it exists (xinput0 -> xinput)
    if devicetype ~= "mouse" then vehicleIds[devName] = defaultVehicleId end
  end

  --assign vehicles
  if scenario.vehicles and type(scenario.vehicles) == 'table' then
    for vehicleName, vehicleData in pairs(scenario.vehicles) do
      if not vehicleData.driver then vehicleData.driver = {} end
      if vehicleData.driver.player then
        table.insert(vehicleNames, vehicleName)
      end
    end
  end

  updatePlayersUI()
end

M.init = init
M.onStartScenarioCountdown = onStartScenarioCountdown
M.updatePlayersUI = updatePlayersUI
M.isMultiseatScenario = isMultiseatScenario
M.onFilteredInputChanged = onFilteredInputChanged

return M
