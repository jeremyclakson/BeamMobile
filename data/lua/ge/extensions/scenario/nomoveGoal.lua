local M = {}
local count = 0
local function checkNomove(scenario,goal,state)
    if not goal.obj then
        print("no fobj in nomove")
        return
    end
    if state == 'onScenarioRaceCountingDone' then
        local vehicle = goal.obj and scenetree.findObjectById(goal.obj) or nil
        if vehicle then goal.startPos = vehicle:getPosition() end
        return
    end
    if state == 'onRaceResult' or state=='onRaceTick' then
        local vehicle = scenetree.findObjectById(goal.obj)
        if vehicle and (goal.startPos - vehicle:getPosition()):len() > 0.1 then
            log( 'D', 'raceGoals', 'checkRaceGoals failed: '..goal.vehicleName..' moved '..tostring(goal.startPos)..' '..tostring( vehicle:getPosition() ) )
            if goal.value.triggerEndOnly then
                scenario_scenarios.endScenario(0.25)
            else
                goal.status.result = "failed"
                scenario_scenarios.finish({ failed = goal.value.msg })
            end
        else
            if not goal.value.triggerEndOnly then
                goal.status.result = "passed"
            end
        end
    end
end

local function init(scenario,goal)
    local vehicle = goal.obj and scenetree.findObjectById(goal.obj) or nil
    if vehicle then
        goal.startPos = vehicle:getPosition()
        return checkNomove
    else
        return nil
    end
end

local function updateFinalStatus(scenario, goal)
      if not goal.value.triggerEndOnly then
        statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
        local playerVid = be:getPlayerVehicleID(0)
        statistics_statistics.setGoalProgress(playerVid, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
    end
end

M.updateFinalStatus = updateFinalStatus
M.init = init
M.checkNomove = checkNomove
return M