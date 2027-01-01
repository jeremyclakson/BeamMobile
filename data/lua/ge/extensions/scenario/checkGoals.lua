local M = {}
---require----
local timeGoal = require("scenario/timeLimit")
local posGoal = require("scenario/positionGoal")
local disGoal = require("scenario/distanceGoal")
local damageGoal = require("scenario/damageGoal")
local speedGoal = require ("scenario/speedGoal")
local driftGoal = require ("scenario/driftGoal")
local nomoveGoal=require("scenario/nomoveGoal")
local waypointAction=require("scenario/waypointAction")
local finishRaceGoal=require("scenario/finishRaceGoal")
local helper = require('scenario/scenariohelper')
----------------------------------

local function initChecks(scenario)
    if scenario.state ~= 'pre-running' then  return end
          for i, goal in pairs(scenario.goals.vehicles) do
            goal.obj = scenetree.findObject(goal.vehicleName)
            if goal.obj then
              goal.obj = goal.obj:getID() 
            else
              goal.obj = nil
            end
            ---------------------------------------------NOMOVE GOAL----------------------------------------------------------------------------------------------------------
            -- Don't move: car must not move from within its initial position (potentially with a threshold)
            if goal.id == 'nomove'  then 
                goal.checkFunction = nomoveGoal.init(scenario,goal)
                goal.updateFinalStatus = nomoveGoal.updateFinalStatus
            end    
            if goal.id == 'wayPointAction'  then 
                goal.checkFunction = waypointAction.init(scenario,goal)
                goal.updateFinalStatus = waypointAction.updateFinalStatus
            end        
        --------------------------------------------------TIMELIMIT GOAL-----------------------------------------------------------------------------------------------------------
        ---{"timeLimit":{"maxTime":8,"msg":"used more than 8 sec"}    
                --Scenario must be completed in less than X time
            if goal.id =='timeLimit'  then
                goal.checkFunction = timeGoal.init(scenario,goal)
                goal.updateFinalStatus = timeGoal.updateFinalStatus
            end
        ----------------------------------------------POSITION GOAL---------------------------------------------------------------------------------------------------------------------
              --"position":{"endPoint":"object in scenetree", "msg":"You are not in the brake area..."}
              --Do move: car needs to be at a specific position (potentially with a threshold)
            if goal.id=='position'  then
                goal.checkFunction = posGoal.init(scenario,goal)
                goal.updateFinalStatus = posGoal.updateFinalStatus
            end
        --------------------------------------------------DISTANCE GOAL-------------------------------------------------------------------------------------------------------------------        
        ---{"distance":{"maxDistance":150,"distanceEnable":50 ,"msg":"You got too far away from the suspect","target":"speeder"}
            if goal.id=="distance"   then
                goal.checkFunction = disGoal.init(scenario,goal)
                goal.updateFinalStatus = disGoal.updateFinalStatus
            end
        -----------------------------------------------------SPEED GOAL---------------------------------------------------------------------------------------------------------------
            if goal.id=='speed'  then    
                goal.checkFunction = speedGoal.init(scenario,goal)     
                goal.updateFinalStatus = speedGoal.updateFinalStatus
            end
            ----------------------------------------------------DRIFT GOAL---------------------------------------------------------------------------------------------------------------
            if goal.id=='drift'  then    
                goal.checkFunction = driftGoal.init(scenario,goal)     
                goal.updateFinalStatus = driftGoal.updateFinalStatus
            end
        --------------------------------------------------DAMAGE GOAL----------------------------------------------------------------------------------------------------------
            if goal.id=="damage"  then    
                goal.checkFunction = damageGoal.init(scenario,goal)
                goal.updateFinalStatus = damageGoal.updateFinalStatus
            end
        ----------------------------------------------------FINISH RACE GOAL---------------------------------------------------------------------------------------------------------------
            if goal.id=='finishRace'  then    
                goal.checkFunction = finishRaceGoal.init(scenario,goal)     
                goal.updateFinalStatus = finishRaceGoal.updateFinalStatus
            end                
        end
 end
---------------------------------------------------------------------------------
local function check_goals(status, statusData)
  -- only check if the scenario started already 
  local scenario = scenario_scenarios.getScenario()
  if not scenario then return end

 if scenario.state ~= 'running' and scenario.state ~= 'finished' then  return end
  --    print('check_goals '..scenario.state)
  if status == "onRaceInit" then

    math.randomseed(os.time())   
    for vName, vObjId in pairs(scenario.vehiclesByName) do
      if scenario.vehicles[vName] then
        local targetvehicle,targetVehId
        if scenario.vehicles[vName].driver["fleeTarget"] then
         targetvehicle = scenetree.findObject(scenario.vehicles[vName].driver["fleeTarget"])
         targetVehId = targetvehicle:getID()
         helper.queueLuaCommandByName(vName,'ai.setTargetVehicleID('..targetVehId..')')
        end
        if scenario.vehicles[vName].driver["ModeAI"] then 
          helper.setAiMode(vName, scenario.vehicles[vName].driver["ModeAI"])  
        end
        if scenario.vehicles[vName].driver["roadDrivability"] then 
          helper.setCutOffDrivability(vName, scenario.vehicles[vName].driver["roadDrivability"])  
        end       
        if scenario.vehicles[vName].driver["command"] then
          if type(scenario.vehicles[vName].driver["command"]) == "table" then
            for i,v in pairs (scenario.vehicles[vName].driver["command"]) do
              helper.queueLuaCommandByName(vName, scenario.vehicles[vName].driver["command"][i])
            end
          elseif type(scenario.vehicles[vName].driver["command"]) == "string" then
            helper.queueLuaCommandByName(vName, scenario.vehicles[vName].driver["command"])
          end
        end
        if scenario.vehicles[vName].driver["targetAI"] then
          local targetName = scenario.vehicles[vName].driver["targetAI"][math.random(#scenario.vehicles[vName].driver["targetAI"])]
          scenario.targetName=targetName                  
          helper.setAiTarget(vName,targetName)
        end
        if scenario.vehicles[vName].driver["AiAggression"] then
          helper.setAiAggression(vName,scenario.vehicles[vName].driver["AiAggression"])
        end
        if scenario.vehicles[vName].driver["frozen"] then
          local carName = helper.getVehicleByName(vName)
          carName:queueLuaCommand('controller.setFreeze(1)')     
        end
      end
    end
  end
  if status == "onRaceStart" then
    for vName, vObjId in pairs(scenario.vehiclesByName) do            
      if scenario.vehicles[vName] then
        if scenario.vehicles[vName].driver["frozen"] then
            local carName = helper.getVehicleByName(vName)
            carName:queueLuaCommand('controller.setFreeze(1)')     
         end
      end
    end
  end
  for i, goal in pairs(scenario.goals.vehicles) do                         
    goal.checkFunction(scenario,goal,status,statusData)
  end    
end

M.check_goals = check_goals
M.initChecks = initChecks

 return M
