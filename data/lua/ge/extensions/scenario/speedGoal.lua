local M = {}
local helper = require('scenario/scenariohelper')
local next =next
local function showMsg(goal,scenario)
    local finalTime = scenario.timer
    local minutes = math.floor(finalTime / 60);
    local seconds = finalTime - (minutes * 60);
    local timeStr = ''
    if minutes > 0 then
        timeStr = string.format("%02.0f:%05.2f", minutes, seconds)
    else
        timeStr = string.format("%0.2f", seconds) .. 's'
    end
    if goal.value.purpose == "fail" then
        goal.status.result = "failed"
        statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
        local errMsg = goal.value.msg or "extensions.scenario.speedGoal.fail.msg"
        local result = { failed = errMsg }
        scenario_scenarios.finish(result)
        return
    elseif goal.value.purpose == "win" then
        goal.status.result = "passed"
        statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})      
        local winMsg = {txt = goal.value.msg, context = {time = timeStr}} or {txt = "extensions.scenario.speedGoal.win.msg", context = { time = timeStr }}
        local result = { msg = winMsg }
        scenario_scenarios.finish(result)
        return
    end
end

local function playerSpeed(fobjData,goal,scenario)
    if goal.value.delay and scenario.timer <= goal.value.delay then
        return
    end
    --print(goal.value.minSpeed .. " " ..fobjData.vel:length())
    if (goal.value.minSpeed and fobjData.vel:length() < goal.value.minSpeed) or (goal.value.maxSpeed and fobjData.vel:length() > goal.value.maxSpeed) then 
        goal.Timeout = goal.Timeout + goal.raceTickTime 
        if goal.Timeout % 1 == 0 then
            local countdown = goal.value.maxTimeout - math.modf(goal.Timeout)
            if countdown > 0 then
                helper.flashUiMessage({txt = "extensions.scenario.speedGoal.countdown", context = {countdown = tostring(countdown)}}, 0.5, true)
            end
        end
    else 
        goal.Timeout = 0
    end        
    if  goal.Timeout > goal.value.maxTimeout then
        showMsg(goal,scenario)
        goal.Timeout = 0
    end    
end

local function checkSpeed(scenario,goal,state)
    goal.raceTickTime = 0.25
     if goal.value.maxSpeed == 0  then
        log('E', 'In '..tostring(scenario.name), 'maxSpeed must be greater than zero')
        return
    end
    local fobjData = map.objects[map.objectNames[goal.vehicleName]]
    local vehicle = scenetree.findObjectById(goal.obj)
    if not fobjData and vehicle then
        vehicle:queueLuaCommand('mapmgr.enableTracking("'..goal.vehicleName..'")')-- reset vehicle (tricky step to prevent executing setMode and initialition in the same time TODO
        return
    end
        ---for scenarios that check speed at waypoint
    if state == 'onRaceTick' then
        local vehWpData = scenario_waypoints.getVehicleWaypointData(goal.vId)
        if vehWpData and goal.value.wayPointNum then
            if next(goal.value.wayPointNum) == nil then
                log('E', 'In '..tostring(scenario.name), ' wayPointNum is empty ')
                return
           end
            for _,i in ipairs (goal.value.wayPointNum) do
                if type(i) == "number" then
                    if vehWpData.cur ==i  then
                        playerSpeed(fobjData,goal,scenario)
                    end
                else
                    log('E', 'In '..tostring(scenario.name), ' wayPointNum must be a number ')    
                    return
                end
            end
        else
            playerSpeed(fobjData,goal,scenario)
        end
    end
end

local function init(scenario,goal)   
    if goal.value.minSpeed and type(goal.value.minSpeed)~="number" then
        log('E', 'In '..tostring(scenario.name), ' minSpeed must contain number value  ')
        return
    end
    if goal.value.maxSpeed and type(goal.value.maxSpeed)~= "number" then
        log('E', 'In '..tostring(scenario.name), ' maxSpeed must contain number value  ')
        return
    end
    if goal.value.wayPointNum and type(goal.value.wayPointNum) ~="table" then
        log('E', 'In '..tostring(scenario.name), ' wayPointNum is not of type array ')
        return
    end
    if not goal.value.maxTimeout  then
        goal.value.maxTimeout = 0
    end
    if goal.value.delay and type(goal.value.delay)~="number" then
        log('E', 'In '..tostring(scenario.name),'delay must contain number value ')
        return
    end
    if goal.value.purpose and type(goal.value.purpose)~="string" then
        log('E', 'In '..tostring(scenario.name),'purpose is missing in json file or purpose has wrong type ')
        return
    end
    if not goal.value.purpose then
        goal.value.purpose ="fail"
    end
    --[[if not goal.value.delay then
        goal.value.delay = 0.3
    end--]]
    goal.Timeout =0
    return checkSpeed
end

local function updateFinalStatus(scenario, goal) 
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.checkSpeed = checkSpeed
M.init = init

return M
