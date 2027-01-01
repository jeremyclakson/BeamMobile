local M = {}
local helper = require('scenario/scenariohelper')
----------------------------------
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

        local errMsg = goal.value.msg or "extensions.scenario_scenarios.distanceGoal.fail.msg"
        local result = { failed = errMsg }
        scenario_scenarios.finish(result)
        return
    elseif goal.value.purpose == "win" then
        goal.status.result = "passed"
        statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
        local winMsg = {txt = goal.value.msg, context = {timeStr = timeStr}} or {txt = "extensions.scenario.distanceGoal.win.msg", context = {timeStr = timeStr}}
        local result = { msg = winMsg }
        scenario_scenarios.finish(result)
        return
    end
end

local function checkDistance(scenario, goal,state)
    local targetobj= helper.getVehicleByName(goal.value.target)

    if not targetobj or not goal.obj then
        log('E', 'In '..tostring(scenario.name),"there is no object called " ..goal.value.target)
        return
      end
  --print("inside chec")
      --distance goal: Distance between two vehicles must not be lower(minDistance) or higher(maxDistance) than X

    local vehicle = scenetree.findObjectById(goal.obj)
    if state == 'onRaceTick' and vehicle then

        local dis = (vehicle:getPosition() - targetobj:getPosition() ):len()
    --print("inside maxDistance check")
        if goal.value.distanceEnable then
            if dis < goal.value.distanceEnable then
            --Check if we are close enough to our target to actually start the distance check
                goal.status.checkForCarDistance = true
            end
               --print("CheckForCarDistance")
            if goal.status.checkForCarDistance then
                if (goal.value.maxDistance and  dis > goal.value.maxDistance) or (goal.value.minDistance and dis < goal.value.minDistance) then
                    showMsg(goal,scenario)
                end
            end
        else
            if (goal.value.maxDistance and  dis > goal.value.maxDistance) or (goal.value.minDistance and dis < goal.value.minDistance) then
                showMsg(goal,scenario)
            end
        end
        if scenario.targetName then
            local distance = helper.getDistanceBetweenSceneObjects(goal.vehicleName, scenario.targetName)
            if distance >= 0 and distance <= 5 then
                --print("distance " ..distance)
                goal.status.result = "failed"
                statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})

                local result = { failed = "extensions.scenario_scenarios.DistanceBetweenSceneObjects.fail.msg" }
                scenario_scenarios.finish(result)
                return
            else
                goal.status.result = "passed"
            end
        end

    end

end

local function init(scenario,goal)
    if goal.value.maxDistance and type(goal.value.maxDistance) ~= "number" then
        log('E', 'In '..tostring(scenario.name), ' maxDistance must contain number value')
        return
    end
    if goal.value.distanceEnable and type(goal.value.distanceEnable) ~= "number" then
        log('E', 'In '..tostring(scenario.name), ' distanceEnable must contain number value')
        return
    end
    if goal.value.minDistance and type(goal.value.minDistance) ~= "number" then
        log('E', 'In '..tostring(scenario.name), ' minDistance must contain number value')
        return
    end
    if goal.value.purpose and type(goal.value.purpose)~="string" then
        log('E', 'In '..tostring(scenario.name),'purpose is missing in json file or purpose has wrong type ')
        return
    end
    if not goal.value.purpose then
        goal.value.purpose ="fail"
    end
    goal.status.checkForCarDistance =false
    return checkDistance
end

local function updateFinalStatus(scenario, goal)
   statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.init = init
M.checkDistance = checkDistance

return M
