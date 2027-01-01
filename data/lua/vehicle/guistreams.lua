-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}
local streamControl = {}

local function willSend(name)
  return gui.updateStreams and streamControl[name]
end


local function reset()
  streamControl = {}
end

reset()

local function updateStreams()
  -- Wheelinfo --
  if streamControl.wheelInfo then
    local wheelinfo = {}
    for i,wd in pairs(wheels.wheels) do
      wheelinfo[i] = {
        wd.name
        , wd.radius
        , wd.wheelDir
        , wd.angularVelocity
        , wd.propulsionTorque
        , wd.lastSlip
        , 0 --deprecated, used to be lastTorqueMode
        , wd.downForce
        , wd.brakingTorque
        , wd.brakeTorque
      }
    end
    gui.send('wheelInfo', wheelinfo)
  end

  -- Engineinfo --
  if streamControl.engineInfo then
    gui.send('engineInfo', controller.mainController.engineInfo)
  end

  -- Electrics --
  if streamControl.electrics then
    gui.send('electrics', electrics.values)
  end

  -- Stats --
  if streamControl.stats then
    local statsObj = obj:calcBeamStats()
    local stats = {
      beam_count = statsObj.beam_count,
      node_count = statsObj.node_count,
      beams_broken = statsObj.beams_broken,
      beams_deformed = statsObj.beams_deformed,
      wheel_count = statsObj.wheel_count,
      total_weight = statsObj.total_weight,
      wheel_weight = statsObj.wheel_weight,
      tri_count = obj:getTriangleCount(),
      collidable_tri_count = obj:getCollidableTriangleCount()
    }
    gui.send('stats' , stats )
  end

  if streamControl.sensors then
    local dirVector = obj:getDirectionVector()
    local dirVectorUp = obj:getDirectionVectorUp()
    local position = obj:getPosition()
    local sensorvalues = {
      gx = tonumber(sensors.gx),
      gy = tonumber(sensors.gy),
      gz = tonumber(sensors.gz),
      gx2 = tonumber(sensors.gx2),
      gy2 = tonumber(sensors.gy2),
      gz2 = tonumber(sensors.gz2),
      gxMax = tonumber(sensors.gxMax),
      gxMin = tonumber(sensors.gxMin),
      gyMax = tonumber(sensors.gyMax),
      gyMin = tonumber(sensors.gyMin),
      gzMax = tonumber(sensors.gzMax),
      gzMin = tonumber(sensors.gzMin),
      ffbAtWheel = tonumber(hydros.forceAtWheel),
      ffbAtDriver = tonumber(hydros.forceAtDriver),
      maxffb = tonumber(hydros.curForceLimit),
      maxffbRate = tonumber(hydros.maxFFBrate),
      position = {
        x = position.x,
        y = position.y,
        z = position.z
      },
      roll = dirVectorUp.x * -dirVector.y + dirVectorUp.y * dirVector.x,
      pitch = dirVector.z,
      yaw = obj:getDirection(),
      gravity = obj:getGravity()
    }
    gui.send('sensors', sensorvalues)
  end
end

local function updateReferenceCounts(state)
  for k,v in pairs(state) do
    streamControl[k] = v > 0
  end
end

-- public interface
M.reset = reset
M.updateStreams = updateStreams
M.setRequiredStreams = updateReferenceCounts
M.willSend = willSend

return M
