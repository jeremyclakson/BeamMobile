-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}
M.mainController = nil
M.isFrozen = false

local blacklist = {"shiftLogic-automaticGearbox", "shiftLogic-cvtGearbox", "shiftLogic-dctGearbox", "shiftLogic-manualGearbox", "shiftLogic-sequentialGearbox"}
local blacklistLookup = nil

local loadedControllers = {}
local sortedControllers = {}
local physicsUpdates = {}
local physicsUpdateCount = nil
local wheelsIntermediateUpdates = {}
local wheelsIntermediateUpdateCount = nil
local gfxUpdates = {}
local gfxUpdateCount = nil
local debugDraws = {}
local debugDrawCount = nil
local beamBrokens = {}
local beamBrokenCount = nil
local beamDeformeds = {}
local beamDeformedCount = nil
local couplerFoundEvents = {}
local couplerFoundEventCount = {}
local couplerAttachedEvents = {}
local couplerAttachedEventCount = {}
local couplerDetachedEvents = {}
local couplerDetachedEventCount = {}
local controllerJbeamData = {}

local function updateGFX(dt)
  for i = 1, gfxUpdateCount, 1 do
    gfxUpdates[i](dt)
  end
end

local function update(dt)
  for i = 1, physicsUpdateCount, 1 do
    physicsUpdates[i](dt)
  end
end

local function updateWheelsIntermediate(dt)
  for i = 1, wheelsIntermediateUpdateCount, 1 do
    wheelsIntermediateUpdates[i](dt)
  end
end

local function beamBroke(id, energy)
  for i = 1, beamBrokenCount, 1 do
    beamBrokens[i](id, energy)
  end
end

local function beamDeformed(id, ratio)
  for i = 1, beamDeformedCount, 1 do
    beamDeformeds[i](id, ratio)
  end
end

local function onCouplerFound(nodeId, obj2id, obj2nodeId)
  for i = 1, couplerFoundEventCount, 1 do
    couplerFoundEvents[i](nodeId, obj2id, obj2nodeId)
  end
end

local function onCouplerAttached(nodeId, obj2id, obj2nodeId)
  for i = 1, couplerAttachedEventCount, 1 do
    couplerAttachedEvents[i](nodeId, obj2id, obj2nodeId)
  end
end

local function onCouplerDetached(nodeId, obj2id, obj2nodeId)
  for i = 1, couplerDetachedEventCount, 1 do
    couplerDetachedEvents[i](nodeId, obj2id, obj2nodeId)
  end
end

local function debugDraw(focusPos)
  for i = 1, debugDrawCount, 1 do
    debugDraws[i](focusPos)
  end
end

local function settingsChanged()
  for _,v in pairs(loadedControllers) do
    if v.settingsChanged then
      v.settingsChanged()
    end
  end
end

local function getController(name)
  return loadedControllers[name]
end

local function getControllersByType(typeName)
  local controllers = {}
  for _,v in pairs(loadedControllers) do
    if v.typeName == typeName then
      table.insert(controllers, v)
    end
  end
  return controllers
end

local function setFreeze(mode)
  M.isFrozen = mode == 1
  if M.mainController then
    M.mainController.setFreeze(mode)
  end
end

local function adjustControllersPreInit(controllers)
  local escBehavior = settings.getValue("escBehavior") or "realistic"
  if escBehavior ~= "realistic" then
    if escBehavior == "arcade" and controllers.esc == nil then --only add arcade esc if we don't have a factory esc
      --we want arcade esc so we add that controller
      --controllers.escArcade = {fileName = "escArcade"}
    end
  end
  return controllers
end

local function init()
  loadedControllers = {}
  sortedControllers = {}
  controllerJbeamData = {}

  M.mainController = nil

  local jbeamControllers = v.data.controller
  if not jbeamControllers then
    jbeamControllers = {{fileName = "dummy"}}
    log("D", "controller.init", "No controllers found, adding a dummy controller!")
  end

  blacklistLookup = {}
  for _,v in pairs(blacklist) do
    blacklistLookup[v] = true
  end

  local controllers = {}
  for _,v in pairs(jbeamControllers) do
    if v.fileName and not blacklistLookup[v.fileName] then
      local name = v.name or v.fileName
      controllers[name] = v
    end
  end

  controllers = adjustControllersPreInit(controllers)

  local directory = 'controller/'
  for k,c in pairs(controllers) do
    local filePath = directory..c.fileName
    local loadFunc = function()
      local controller = rerequire(filePath)
      if controller then
        local data = tableMergeRecursive(c, v.data[k] or {})
        c.name = c.name or k
        controllerJbeamData[c.name] = data
        controller.name = c.name
        controller.init(data)
        controller.typeName = k
        controller.manualOrder = data.manualOrder
        loadedControllers[c.name] = controller

        if controller.type == "main" then
          if not M.mainController then
            M.mainController = controller
          else
            log("W", "controller.init", string.format("Found more than one main controller, 1: '%s', 2: '%s', unloading the first one...", M.mainController.name, controller.name))
            loadedControllers[M.mainController.name] = nil
            M.mainController = controller
          end
        end
      end
    end
    local result, errorStr = pcall(loadFunc)
    if not result then
      log("E", "controller.init", string.format("Can't load controller '%s', looking for file: '%s'", c.fileName, filePath))
      log("E", "controller.init", errorStr)
      log("E", "controller.init", debug.traceback())
    end
  end

  if not M.mainController then
    log("W", "controller.init", "No main controller found, adding a dummy controller!")
    local dummyName = "dummy"
    local controller = require(directory..dummyName)
    if controller then
      loadedControllers[dummyName] = controller
      controller.init()
      controller.name = dummyName
      M.mainController = controller
    end
  end

  for _, v in pairs(loadedControllers) do
    table.insert(sortedControllers, v)
  end

  local ranks = {}
  for k, v in ipairs(powertrain.getOrderedDevices()) do
    ranks[v.name] = k * 100
  end
  table.sort(sortedControllers,
    function(a,b)
      local ra, rb = ranks[a.relevantDevice or ''] or a.manualOrder or a.defaultOrder or 100000, ranks[b.relevantDevice or ''] or b.manualOrder or b.defaultOrder or 100000
      if ra == rb then
        return a.name < b.name
      else
        return ra < rb
      end
    end)

  --backwards compatiblity for old scenario.lua:freeze(), we don't know if any mod ever used this, just here as a precaution
  scenario = {freeze = function(mode)
      log("W", "controller", "scenario.freeze(mode) is deprecated. Please switch to controller.setFreeze(mode)")
      setFreeze(mode)
    end
  }
end

local function cacheControllerFunctions(controller)
  if controller.update then
    table.insert(physicsUpdates, controller.update)
  end
  if controller.updateWheelsIntermediate then
    table.insert(wheelsIntermediateUpdates, controller.updateWheelsIntermediate)
  end
  if controller.updateGFX then
    table.insert(gfxUpdates, controller.updateGFX)
  end
  if controller.debugDraw then
    table.insert(debugDraws, controller.debugDraw)
  end
  if controller.beamBroken then
    table.insert(beamBrokens, controller.beamBroken)
  end
  if controller.beamDeformed then
    table.insert(beamDeformeds, controller.beamDeformed)
  end
  if controller.onCouplerFound then
    table.insert(couplerFoundEvents, controller.onCouplerFound)
  end
  if controller.onCouplerAttached then
    table.insert(couplerAttachedEvents, controller.onCouplerAttached)
  end
  if controller.onCouplerDetached then
    table.insert(couplerDetachedEvents, controller.onCouplerDetached)
  end
end

local function updateFunctionCounts()
  physicsUpdateCount = #physicsUpdates
  wheelsIntermediateUpdateCount = #wheelsIntermediateUpdates
  gfxUpdateCount = #gfxUpdates
  debugDrawCount = #debugDraws
  beamBrokenCount = #beamBrokens
  beamDeformedCount = #beamDeformeds
  couplerFoundEventCount = #couplerFoundEvents
  couplerAttachedEventCount = #couplerAttachedEvents
  couplerDetachedEventCount = #couplerDetachedEvents

  M.update = physicsUpdateCount > 0 and update or nop
  M.updateWheelsIntermediate = wheelsIntermediateUpdateCount > 0 and updateWheelsIntermediate or nop
  M.updateGFX = gfxUpdateCount > 0 and updateGFX or nop
  M.debugDraw = debugDrawCount > 0 and debugDraw or nop
  M.beamBroke = beamBrokenCount > 0 and beamBroke or nop
  M.beamDeformed = beamDeformedCount > 0 and beamDeformed or nop
  M.onCouplerFound = couplerFoundEventCount > 0 and onCouplerFound or nop
  M.onCouplerAttached = couplerAttachedEventCount > 0 and onCouplerAttached or nop
  M.onCouplerDetached = couplerDetachedEventCount > 0 and onCouplerDetached or nop
end

local function cacheAllControllerFunctions()
  physicsUpdates = {}
  wheelsIntermediateUpdates = {}
  gfxUpdates = {}
  beamBrokens = {}
  couplerAttachedEvents = {}
  couplerDetachedEvents = {}
  couplerFoundEvents = {}
  debugDraws = {}

  for _,controller in ipairs(sortedControllers) do
    cacheControllerFunctions(controller)
  end

  updateFunctionCounts()
end

local function initSecondStage()
  for _,v in pairs(sortedControllers) do
    if v.initSecondStage then
      v.initSecondStage()
    end
  end

  cacheAllControllerFunctions()
end

local function reset()
  for _,v in pairs(sortedControllers) do
    if not v.reset then
      v.init(controllerJbeamData[v.name])
    end
  end
end

local function resetSecondStage()
  for _,v in pairs(sortedControllers) do
    if v.reset then
      v.reset()
    elseif v.initSecondStage then
      v.initSecondStage()
    end
  end
  
  cacheAllControllerFunctions()
end

local function onDeserialize(data)
  if not data or type(data) ~= "table" then
    return
  end

  for name, controllerData in pairs(data) do
    if name and loadedControllers[name] and loadedControllers[name].deserialize then
      loadedControllers[name].deserialize(controllerData)
    end
  end
end

local function onSerialize()
  local data = {}
  for _,controller in ipairs(sortedControllers) do
    if controller.serialize then
      data[controller.name] = controller.serialize()
    end
  end
  return data
end

M.init = init
M.reset = reset
M.resetSecondStage = resetSecondStage
M.initSecondStage = initSecondStage

M.cacheAllControllerFunctions = cacheAllControllerFunctions

M.setFreeze = setFreeze

M.update = nop
M.updateWheelsIntermediate = nop
M.updateGFX = nop
M.beamBroke = nop
M.beamDeformed = nop
M.debugDraw = nop

M.onCouplerFound = nop
M.onCouplerAttached = nop
M.onCouplerDetached = nop

M.getController = getController
M.getControllersByType = getControllersByType

M.settingsChanged = settingsChanged
M.onDeserialize  = onDeserialize
M.onSerialize  = onSerialize

return M