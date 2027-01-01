local M = {}
local helper = require('scenario/scenariohelper')
local logTag = 'finishRaceGoal'

local function failedGoal(goal, message)
    goal.status.result = "failed"
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})

    local errMsg = goal.value.failed or message
    local result = { failed = errMsg }
    scenario_scenarios.finish(result)
end

local function passedGoal(goal, message)
    goal.status.result = "passed"
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})

    local finalMsg = goal.value.passed or message
    local result = { msg = finalMsg }
    scenario_scenarios.finish(result)
end

local function checkFinishedRace(scenario, goal, state, stateData)
    if state == 'onRaceWaypointReached' then

      if stateData.next == nil then
        if goal.value.mustWin then
          if not goal.status.result then
            if goal.vId == stateData.vehicleId then
              goal.status.result = 'passed'
            else
              goal.status.result = 'failed'
            end
          end
        else
          if goal.vId == stateData.vehicleId then
            goal.status.result = 'passed'
          else
            goal.status.result = 'failed'
          end
        end
      end
    else
      if state == 'onRaceResult' then
        if not goal.status.result or goal.status.result == 'failed' then
          failedGoal(goal, 'You failed to finish the race.')
        else
          passedGoal(goal, 'You finished the race.')
        end
      end
    end
end

local function init(scenario,goal)
  goal.status.result = nil
  return checkFinishedRace
end

local function updateFinalStatus(scenario, goal)
  statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.checkFinishedRace = checkFinishedRace
M.init = init

return M
