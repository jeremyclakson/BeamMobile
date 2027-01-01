-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}

local lastObjPosition
local objSpeed_smooth = newExponentialSmoothing(60)

local function onUpdate()
  if not scenetree.Game then return end

  local controlObject = scenetree.Game:getControlObject()
  if not controlObject then return end

  local objs = {
    controlID = controlObject:getID(),
  }

  local mapObjects = deepcopy(map.objects)
  -- convert vec3 to JS table
  for k, v in pairs(mapObjects) do
    v.pos = v.pos:toTable()
    v.vel = v.vel:toTable()
    local dir = v.dirVec:normalized()
    v.rot = math.deg(math.atan2(dir:dot(vec3(1,0,0)), dir:dot(vec3(0,-1,0))))
    v.dirVec = v.dirVec:toTable()
    v.speed = vec3(v.vel):length()
    v.type = 'BeamNGVehicle' -- vehicle
  end

  if not mapObjects[objs.controlID] then
    local sobj = scenetree[objs.controlID]

    local matrix = sobj:getTransformf()
    local forVec = vec3(matrix:getColumn(1))
    local heading = math.atan2(forVec.x, -forVec.y) * 180 / math.pi

    local pos = vec3(sobj:getPosition())
    local vel = vec3(0,0,0)
    if lastObjPosition then
      vel = (lastObjPosition - pos)
    end
    lastObjPosition = pos

    mapObjects[objs.controlID] = {
      pos = pos:toTable(),
      vel = vel:toTable(),
      speed = objSpeed_smooth:get(vel:length()),
      rot = heading,
      dirvec = forVec:toTable(),
      type = sobj.className,
    }

  end

  objs.objects = mapObjects
  guihooks.triggerStream('NavigationMapUpdate', objs)
end

local function requestUIDashboardMap()
  local m = map.getMap()
  local tmpmap = deepcopy(m)
  for _, v in pairs(tmpmap.nodes) do
    v.pos = {v.pos.x, v.pos.y, v.pos.z}
  end

  local d = {}
  d.nodes = tmpmap.nodes

  local terr = getObjectByClass("TerrainBlock")
  if terr then
    d.terrainOffset = vec3(terr:getPosition()):toTable()
    local blockSize = terr:getWorldBlockSize()
    d.terrainSize = vec3(blockSize, blockSize, terr.maxHeight):toTable()
    d.minimapImage = terr.minimapImage:c_str() -- minimapImage is a BString
    d.squareSize = terr:getSquareSize()
  end

  -- points of interest
  local poi_set = scenetree.PointOfInterestSet
  if poi_set then
    local pois = {}
    local poios = poi_set:getObjects() or {}
    for _, pid in pairs(poios) do
      local o = scenetree.findObject(pid)
      if o then
        --dump(o)
        table.insert(pois, {o.name, vec3(o:getPosition()):toTable()})
      end
    end
    if #pois > 0 then
      --dump(pois)
      d.pois = pois
    end
  end

  --dump(d)
  guihooks.trigger('NavigationMap', d)
end

local function requestVehicleDashboardMap(dashboard)
  local m = map.getMap()
  local tmpmap = deepcopy(m)
  for _, v in pairs(tmpmap.nodes) do
    v.pos = {v.pos.x, v.pos.y, v.pos.z}
  end
  local veh = be:getPlayerVehicle(0)
  if veh then
    veh:queueJSUITexture(dashboard, 'map.setData('..encodeJson(tmpmap.nodes)..')')
  end
end

local function onVehicleSwitched(oid, nid)
  -- we need the tracking information for the ui navigation, so enable it
  --if oid ~= -1 then
  --  local veh = scenetree.findObject(oid)
  --  if veh then
  --    veh:queueLuaCommand("mapmgr.enableTracking()")
  --  end
  --end
  --if nid ~= -1 then
   -- local veh = scenetree.findObject(nid)
   -- if veh then
      --veh:queueLuaCommand("mapmgr.enableTracking()")
   -- end
  --end
end


-- public interface
M.onUpdate = onUpdate
M.onVehicleSwitched = onVehicleSwitched


M.requestUIDashboardMap = requestUIDashboardMap
M.requestVehicleDashboardMap = requestVehicleDashboardMap

return M


