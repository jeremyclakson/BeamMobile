local M = {}
local helper = require('scenario/scenariohelper')
local driftState = 0
local driftCooldown = 0
local driftPoints = 0
local driftCombo = 0
local messageTimer = 1
local displayMessage = ""
local driftSummary = ""
local driftDescription = {"Tiny Drift","Small Drift", "Nice Drift", "Great Drift!", "Awesome Drift!", "Spectacular Drift!", "Incredible Drift!", "Absurd Drift!"}     --insert adjectives here   
local next =next

local function reset()
    driftState = 0
    driftCooldown = 0
    driftPoints = 0
    driftCombo = 0
    messageTimer = 1
    displayMessage = ""
    driftSummary = ""
end

local function sessionEnd(goal)    

    local  result = {}

    if goal.driftScore >= goal.value.minDrift then
        if goal.value.msg then
            result = {msg={txt = goal.value.msg, context = {score = goal.driftScore}}}
        else
            result = {msg={txt = "extensions.scenario.drift.passGoal", context = {driftPoints = tostring(goal.value.driftPoints)}}}
        end  
        goal.status.result = "passed"
    else
        if goal.value.failMsg then
            result = {failed={txt = goal.value.failMsg, context = {score = goal.driftScore}}}
        else
            result = {failed={txt = "extensions.scenario.drift.failedGoal", context = {minDrift = tostring(goal.value.minDrift)}}}
        end        
        goal.status.result = "failed"
    end

    goal.driftScore = math.min(goal.driftScore, goal.value.maxDrift)
    goal.status.completed = true    
    reset()
    scenario_scenarios.finish(result)
end

local function checkDrift(scenario,goal,state)
    local fobjData = map.objects[map.objectNames[goal.vehicleName]]
    local vehicle = scenetree.findObjectById(goal.obj)
    if fobjData then
        local vecDifx = fobjData.dirVec.x - (fobjData.vel.x/fobjData.vel:length())  --find the difference between the x speed and rotation vectors
        local vecDify = fobjData.dirVec.y - (fobjData.vel.y/fobjData.vel:length())  --find the difference between the y speed and rotation vectors
 
        local angleBonus = math.floor(math.sqrt(vecDifx * vecDifx + vecDify * vecDify) * 10)    --distance between speed and rotation vectors
        local speedBonus = fobjData.vel:length() * 0.15
        local lastDriftPoints = 0
        angleBonus = angleBonus < 11 and angleBonus or 0    --don't consider spin-outs to be drifting
        angleBonus = angleBonus > 1 and angleBonus or 0     --don't consider overly shallow drifts
        speedBonus = speedBonus > 1 and speedBonus or 0     --don't consider very low-speed drifts
        
        local driftBonus = math.floor(angleBonus * speedBonus) --combine speed and angle to make a score
        if driftBonus > 0 then      --If a drift is happening
            if driftCooldown > 0 and driftState == 0 then   --allow combined drifts with a score multiplier
                driftCombo = driftCombo + 1
            end
            
            goal.driftScore = goal.driftScore + driftBonus * (driftCombo + 1)   --add the instantaneous drift score to the total scenario score
            driftPoints = driftPoints + driftBonus  * (driftCombo + 1)          --add the instantaneous drift score to the current drift score
            lastDriftPoints = 0         
            
            if driftCombo == 0 then     --normal display message                     
                displayMessage = "Drift: "..driftPoints
            else
                displayMessage = "Combo x"..(driftCombo + 1)..": "..driftPoints --combo drift display message
            end
            driftState = 1
        else    --if not drifting
            if driftState == 1 then --if just finished a drift
                driftCooldown = 1   --allow chained drifts within a grace period
                driftState = 0      --end the drift
                messageTimer = 1
                lastDriftPoints = driftPoints   --remember what the score was
                displayMessage = driftDescription[math.min(math.floor(math.sqrt(lastDriftPoints/30))+1, 8)] --pick an adjective to describe the drift
                driftPoints = 0      --no more points from this drift
            end
            driftCooldown = driftCooldown > 0 and driftCooldown - 0.25 or 0 --short cooldown during which additional drifts can be chained
            driftCombo = driftCooldown > 0 and driftCombo or 0  --reset combos after cooldown period
            messageTimer = messageTimer > 0 and messageTimer - 0.1 or 0
            if messageTimer == 0 then
                displayMessage = ""
            end
        end
        
        if goal.driftScore > 0 then 
            helper.realTimeUiDisplay(displayMessage) --display whatever message is relevant
        end
        
    end
    
    if not goal.status.completed then
        if state == 'onRaceResult' or (goal.value.timeAllowance and scenario.timer > goal.value.timeAllowance) then
            sessionEnd(goal)
        end
    end
    
    if not fobjData and vehicle then
        vehicle:queueLuaCommand('mapmgr.enableTracking("'..goal.vehicleName..'")')-- reset vehicle (tricky step to prevent executing setMode and initialition in the same time TODO
        return
    end
    
end

local function init(scenario,goal)
   
    if goal.value.minDrift and type(goal.value.minDrift)~="number" then
        log('E', 'In '..tostring(scenario.name), ' minDrift must contain number value  ')
        return
    end
    if goal.value.maxDrift and type(goal.value.maxDrift)~= "number" then
        log('E', 'In '..tostring(scenario.name), ' maxDrift must contain number value  ')
        return
    end
        
    goal.driftScore = 0
    goal.status.completed = false
    driftState = 0
    driftCooldown = 0
    driftPoints = 0
    driftCombo = 0
    messageTimer = 1
    displayMessage = ""
    driftSummary = ""
    return checkDrift
end

local function updateFinalStatus(scenario, goal)
    if goal.driftScore < goal.value.minDrift then
        goal.status.result = "failed"
    else
        goal.status.result = "passed"
    end    
    goal.status.completed = true

    statistics_statistics.setGoalProgress(goal.vId, goal.id, goal.obj, {status=goal.status.result,points=goal.driftScore,  maxPoints=goal.value.maxDrift})        
end

M.updateFinalStatus = updateFinalStatus
M.checkDrift = checkDrift
M.init = init

return M
