local M = {}
local helper = require('scenario/scenariohelper')
---{"timeLimit":{"maxTime":8,"msg":"used more than 8 sec"}    
--Scenario must be completed in less than X time

local function failedGoal(goal)
    goal.status.result = "failed"
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})

    local errMsg = goal.value.msg or {txt = "extensions.scenario.timeLimit.failedGoal", context = {maxTime = tostring(goal.value.maxTime)}}
    local result = { failed = errMsg }
    scenario_scenarios.finish(result)
end

local function checkTime(scenario,goal,state)
    --goal.wait = 5
    if state == 'onRaceTick' and goal.value.maxTime~=0 and goal.value.waitTime  then
        if goal.value.countdown and goal.value.countdown~=nil then
             --Count down the time left when below 10 seconds
            local timeleft = goal.value.maxTime - scenario.timer
            if  timeleft < goal.wait then
                goal.finish = true
                local countdown = math.floor(timeleft) + 1
                if countdown > 0 and goal.wait > countdown then
                     helper.flashUiMessage({txt = "extensions.scenario.timeLimit.checkTime.countdown", context = {countdown = tostring(countdown)}}, 0.5, true)
                    goal.wait = countdown
                end
            end
        end
        if scenario.timer > goal.value.maxTime + goal.value.waitTime then
            failedGoal(goal)
            return
        end    
    end
    if state == 'onRaceResult' then
        if scenario.finalStatus.finalTime > goal.value.maxTime then
            -- print("inside on raceresult")
            failedGoal(goal)      
            return
        else
            goal.status.result = "passed"
        end
    end
end

local function init(scenario,goal)
    goal.wait= goal.value.countdown
   
    if type(goal.value.maxTime)~="number" and type(goal.value.waitTime)~="number" then
        log('E', 'In '..tostring(scenario.name), ' maxTime or waitTime have a wrong type it should be a number')
        return
    end
    
    if goal.value.countdown and type(goal.value.countdown)~="number" then
        log('E', 'In '..tostring(scenario.name), ' countdown has a wrong type it should be a number')
        return
    end
    return checkTime
end

local function updateFinalStatus(scenario, goal)
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.init = init
M.checkTime = checkTime
return M
