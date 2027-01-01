local M = {}

 --"position":{"endPoint":"object in scenetree", "msg":"You are not in the brake area..."}
      --Do move: car needs to be at a specific position (potentially with a threshold)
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

        local errMsg = goal.value.msg or "Not in brake area"
        local result = { failed = errMsg }
        scenario_scenarios.finish(result)
        return
    elseif goal.value.purpose == "win" then
        goal.status.result = "passed"
        statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})

        local winMsg = goal.value.msg .. timeStr or "IN brake area "..timeStr
        local result = { msg = winMsg }
        scenario_scenarios.finish(result)
        return
    end
end

local function checkPosition(scenario,goal,state)
    goal.endobj = scenetree.findObject(goal.value.endPoint)
    if not goal.endobj then
        log('E', 'In '..tostring(scenario.name), ' this value ' ..tostring(goal.value.endPoint) .. ' is not an object in scenetree')
        return
    end
    local vehicle = scenetree.findObjectById(goal.obj)
    if goal.endobj and vehicle then
        local distance = (goal.endobj:getPosition() - vehicle:getPosition()):len()
        if state == 'onRaceResult'  then
            if distance > goal.endobj.scale.x then
                showMsg(goal,scenario)
            else
                goal.status.result = "passed"
            end
        end
    end
end

local function init(scenario,goal)
    if goal.value.purpose and type(goal.value.purpose)~="string" then
        log('E', 'In '..tostring(scenario.name),'purpose is missing in json file or purpose has wrong type ')
        return
    end
    if not goal.value.purpose then
        goal.value.purpose ="fail"
    end
    return checkPosition
end

local function updateFinalStatus(scenario, goal)
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.init = init
M.checkPosition = checkPosition
return M
