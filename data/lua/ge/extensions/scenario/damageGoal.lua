local M ={}
local helper = require('scenario/scenariohelper')

local function showMsg(scenario,goal)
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
    local errMsg = goal.value.msg or "extensions.scenario.damageGoal.fail.msg"
    local result = { failed = errMsg }
    scenario_scenarios.finish(result)
    return
  elseif goal.value.purpose == "win" then
    goal.status.result = "passed"
    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
    local winMsg = {txt = goal.value.msg, context = {timeStr = timeStr}} or {txt = "extensions.scenario.damageGoal.win.msg", context = {timeStr = timeStr}}
    local result = { msg = winMsg }
    scenario_scenarios.finish(result)
    return
  end
end

local function checkDamage( scenario,goal,state)
  local fobjData = map.objects[map.objectNames[goal.vehicleName]]
  if not fobjData  then
    helper.trackVehicle(goal.vehicleName, goal.vehicleName) -- reset vehicle (tricky step to prevent executing setMode and initialition in the same time TODO
    return
  end

  if state == 'onRaceTick' then
    if goal.value.damageLimit and goal.value.damageThreshold and fobjData.damage > 0 and fobjData.damage < goal.value.damageLimit then
      local progress = math.floor((fobjData.damage / goal.value.damageLimit) * 100)
      local thresholdPercentage = ((goal.value.damageThreshold / goal.value.damageLimit) * 100)      
      if (progress - goal.lastProgress) >= thresholdPercentage then
        local progressStr = tostring(progress)
        if goal.value.purpose == "win" then
          helper.flashUiMessage({txt = "extensions.scenario.damageGoal.checkDamage.win.msg", context = {damage = progressStr} }, 1)
        elseif goal.value.purpose == "fail" then
          helper.flashUiMessage({txt = "extensions.scenario.damageGoal.checkDamage.fail.msg", context = {damage = progressStr}}, 1)
        end
      end
      goal.lastProgress = progress
    end
    if (goal.value.damageLimit and fobjData.damage > goal.value.damageLimit and fobjData.damage ~= 0) then
      showMsg(scenario,goal)
    else
      goal.status.result = "passed"
    end
  end
end

local function init(scenario,goal)

  if goal.value.damageLimit and type(goal.value.damageLimit) ~= "number" then
    log('E', 'In '..tostring(scenario.name), ' damageLimit must contain number value  ')
    return
  end
  if goal.value.damageThreshold and type(goal.value.damageThreshold) ~= "number" then
    log('E', 'In '..tostring(scenario.name), ' damageThreshold must contain number value  ')
    return
  end
  if goal.value.purpose and type(goal.value.purpose)~="string" then
    log('E', 'In '..tostring(scenario.name),'purpose is missing in json file or purpose has wrong type ')
    return
  end
  if not goal.value.purpose then
    goal.value.purpose ="fail"
  end

  goal.lastProgress = 0
  return checkDamage
end

local function updateFinalStatus(scenario, goal)
  statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result, maxPoints=nil})
end

M.updateFinalStatus = updateFinalStatus
M.init = init
M.checkDamage =checkDamage
return M
