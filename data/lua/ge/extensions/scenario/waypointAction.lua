local M ={}
local helper = require('scenario/scenariohelper')
local next = next
local function checkWaypoint(scenario,goal,state)
   if next(goal.value.wayPointNum) == nil then
        log('E', 'In '..tostring(scenario.name), ' wayPointNum is empty ')
        return
    end
    if next(scenario.lapConfig) == nil then
        log('E', 'In '..tostring(scenario.name), ' lapConfig is empty ')
        return
    end
    ---for scenarios that check speed at waypoint
    if state == 'onRaceWaypointReached' then
        local vehWpData = scenario_waypoints.getVehicleWaypointData(goal.vId)
              --print(vehWpData.cur)
        for i =1,#goal.value.wayPointNum do
            if type(goal.value.wayPointNum[i]) =="number" then
               if vehWpData.cur == goal.value.wayPointNum[i] then
                    helper.flashUiMessage(goal.value.wayPointMsg[i],2)
                end
            else
                log('E', 'In '..tostring(scenario.name), ' wayPointNum must be a number ')    
                return
            end
        end    
    end
end

local function init(scenario,goal)
    
    if goal.value.wayPointNum and type(goal.value.wayPointNum) ~="table" then
        log('E', 'In '..tostring(scenario.name), ' wayPointNum is not of type array ')
        return
    end
    if not goal.value.wayPointMsg then
        goal.value.wayPointMsg = " "
    end
    return checkWaypoint
end

local function updateFinalStatus(scenario, goal)
end

M.updateFinalStatus = updateFinalStatus
M.init =init
M.checkWaypoint = checkWaypoint
return M
