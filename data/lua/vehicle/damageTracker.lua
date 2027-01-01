-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}

local damageData = nil

local damageTrackerDirtyTimer = 0
local damageTrackerDirtyTime = 0.2
local isDirty = false

local function sendWarningStateToUi()
  if not playerInfo.firstPlayerSeated then return end
  --dump(damageData)
  guihooks.trigger('DamageData', damageData)
  isDirty = false
  damageTrackerDirtyTimer = damageTrackerDirtyTime
end

local function setDamage(group, name, value)
  if not damageData[group] then
    damageData[group] = {}
  end
  if damageData[group][name] == value then return end
  --print("setDamage: "..group.."."..name.." -> "..tostring(value))
  damageData[group][name] = value
  if not isDirty then
    isDirty = true
    damageTrackerDirtyTimer = damageTrackerDirtyTime
  end
end

local function getDamage(group, name)
  return damageData[group] and (damageData[group][name] or false) or false
end

local function updateGFX(dt)
  if isDirty then
    damageTrackerDirtyTimer = damageTrackerDirtyTimer - dt
    if damageTrackerDirtyTimer <= 0 then
      sendWarningStateToUi()
      damageTrackerDirtyTimer = damageTrackerDirtyTime
    end
  end
end

local function init()
  damageData = {}
  damageTrackerDirtyTimer = damageTrackerDirtyTime
  isDirty = false
end

M.init = init
M.reset = init
M.updateGFX = updateGFX
M.setDamage = setDamage
M.getDamage = getDamage
M.sendWarningStateToUi = sendWarningStateToUi

return M