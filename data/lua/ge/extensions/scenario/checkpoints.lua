-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt
local M = {}
local helper = require('scenario/scenariohelper')

local logTag = 'checkpoint'

local vehicleCheckpoints = {}
local aiVehiclePath = {}

local function enableCheckpoints(scenario)
  return scenario and scenario.lapConfig and (#scenario.lapConfig > 1)
end

local function onScenarioRestarted(scenario)
  log('I', logTag,'onScenarioRestarted called')
  vehicleCheckpoints = {}
  aiVehiclePath = {}
end

local function saveCheckpoint(vehicleId, vehicleName)
  local vehicle = be:getObjectByID(vehicleId)
  if not vehicle then return end
  -- log('I', logTag,'saving point for '..vehicleName)
  if not vehicleCheckpoints[vehicleId] then
    vehicleCheckpoints[vehicleId] = {}
  end
  if not vehicleName then
    vehicleName = 'unnamed_'..vehicleId
  end
  vehicleCheckpoints[vehicleId].vehicleName = vehicleName
  vehicleCheckpoints[vehicleId].checkTimer = 0
  vehicle:queueLuaCommand("recovery.savePoint('"..vehicleName.."')")
end

local function onRaceWaypointReached(data)
  -- log('I', logTag,'onRaceWaypointReached called')
  local vehicle = be:getObjectByID(data.vehicleId)
  if not vehicle or vehicle.playerUsable then return end
  saveCheckpoint(data.vehicleId, data.vehicleName)

  if scenario_waypoints.isFinalWaypoint(data.vehicleId, data.waypointName) then
    vehicleCheckpoints[data.vehicleId].raceOver = true
  end

  if aiVehiclePath[data.vehicleName] then
    -- dump(aiVehiclePath[data.vehicleName])
    -- dump(data.waypointName)
    local waypoints = aiVehiclePath[data.vehicleName].waypoints
    for index, wpName in ipairs(waypoints) do
      if wpName == data.waypointName then
        -- log('I', logTag,'removing '..wpName)
        table.remove(waypoints, index)
        break
      end
    end
    -- dump(aiVehiclePath[data.vehicleName])    
  end
end

local function onRaceStart()
  -- log('I', logTag,'onRaceStart called')
  vehicleCheckpoints = {}
  local scenario = scenario_scenarios.getScenario()
  if enableCheckpoints(scenario) then
    for _, vid in pairs(scenario.vehiclesByID) do
      local vehicle = be:getObjectByID(vid)
      if vehicle and not vehicle.playerUsable then
        saveCheckpoint(vid, vehicle:getField('name', ''))
        vehicleCheckpoints[vid].initialPos = vehicle:getPosition()
      end
    end
  end
end

local function completeReset(vehicleName)
  -- log('I', logTag,'completeReset called for '..vehicleName)
  if aiVehiclePath[vehicleName] then
    local arg = aiVehiclePath[vehicleName]    
    helper.setAiPath(arg)    
  end
end

local function ResetToSavedCheckpoint(vehicle, vehicleName)
  -- log('I', logTag,'resetting to saved checkpoint for '..vehicleName)

  local callbackCommand = string.format('"checkpoints.completeReset(%s)"', "'"..vehicleName.."'")
  local command = string.format("recovery.loadPoint('%s');obj:queueGameEngineLua(%s)", vehicleName, callbackCommand)
  -- dump(command)
  vehicle:queueLuaCommand(command)
end

local function onPreRender(dt)
  local scenario = scenario_scenarios.getScenario()
  if not scenario or scenario.state ~= 'running' then 
    return 
  end

  for vid,data in pairs(vehicleCheckpoints) do
    data.checkTimer = data.checkTimer + dt
    if data.checkTimer >= 1 then
      data.checkTimer = data.checkTimer - 1
      local vehicle = be:getObjectByID(vid)
      if vehicle then
        local vehPos = vehicle:getPosition()
        if (vehPos - data.initialPos):len() > 1 then
          if data.prevVehPos and not data.raceOver then
            if (vehPos - data.prevVehPos):len() < 0.04 then
              log('I', logTag,'Resetting '..vid..' to last checkpoint')
              ResetToSavedCheckpoint(vehicle, data.vehicleName)
            end
          end
        end
        data.prevVehPos = vehPos
      end
    end
  end
end

local function initialise(scenario)
  -- log('I', logTag,'initialise called')
  for _, vid in pairs(scenario.vehiclesByID) do
    local vehicle = be:getObjectByID(vid)
    if vehicle and not vehicle.playerUsable then
      saveCheckpoint(vid, vehicle:getField('name', ''))      
    end
  end
end

local function saveAIPath(vehicleName, arg)
  -- log('I', logTag,'saveAIPath called for '..vehicleName)
  aiVehiclePath[vehicleName] = arg
  -- dump(aiVehiclePath[vehicleName])
end

local function onSerialize()
  -- log('D', logTag, 'onSerialize called...')
  local data = {}
  data.vehicleCheckpoints = convertVehicleIdKeysToVehicleNameKeys(vehicleCheckpoints)
  data.aiVehiclePath = convertVehicleIdKeysToVehicleNameKeys(aiVehiclePath)
  -- dump(data)
  --writeFile("checkpoints.txt", dumps(data))
  return data
end

local function onDeserialized(data)
  -- log('D', logTag, 'onDeserialized called...')
  vehicleCheckpoints = convertVehicleNameKeysToVehicleIdKeys(data.vehicleCheckpoints)
  aiVehiclePath = convertVehicleNameKeysToVehicleIdKeys(data.aiVehiclePath)
end

-- public interface
M.onRaceStart             = onRaceStart
M.onScenarioRestarted     = onScenarioRestarted
M.onRaceWaypointReached   = onRaceWaypointReached
M.onPreRender             = onPreRender

M.initialise              = initialise
M.completeReset           = completeReset
M.saveAIPath              = saveAIPath
M.onSerialize             = onSerialize
M.onDeserialized          = onDeserialized
return M

