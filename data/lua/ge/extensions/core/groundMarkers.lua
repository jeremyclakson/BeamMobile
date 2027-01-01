-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}

local endWP = nil
local lastControlPoints = {}
local debugPath = false

local function setFocus(wp)
  endWP = wp
end

local function getPathPositionDirection(path, dist)
  local mapData = map.getMap()
  local pathSize = tableSize(path)
  local walkDist = 0
  for i=1, (pathSize - 1) do
    local a = vec3(mapData.nodes[path[i]].pos)
    local b = vec3(mapData.nodes[path[i + 1]].pos)
    if i ==1 and lastControlPoints[path[i]] then a = lastControlPoints[path[i]] end
    local nodeDist = (b-a):length()
    if walkDist + nodeDist >= dist then
      local factor = (dist - walkDist) / nodeDist
      local position = (a * (1 - factor)) + (b * factor)
      local normal = (b-a):normalized()
      return position, normal, path[i]
    else
      walkDist = walkDist + nodeDist
    end
  end
end

local function calculateFade(dist, min, max)
  dist = math.min(max, math.max(min, dist))
  return (dist - min) / (max - min)
end

local function vec3FromPoint3F(v)
  return vec3(v.x, v.y, v.z)
end

local function getBestNode(vPos, vFVec, wpNameA, wpNameB)
  local mapData = map.getMap()
  local a = (vec3(mapData.nodes[wpNameA].pos) - vPos):normalized()
  local b = (vec3(mapData.nodes[wpNameB].pos) - vPos):normalized()
  local dotPosA = vFVec:dot(a)
  local dotPosB = vFVec:dot(b)
  if dotPosA > dotPosB then 
    return wpNameB
  else
    return wpNameA
  end 
end

local function onPreRender(dt)
  --setFocus("w146")

  if not endWP then return end

  local pv = be:getPlayerVehicle(0)
  if not pv then return end

  local vPos = pv:getPosition()
  local vec3Pos = vec3FromPoint3F(vPos)
  local first, second, distance = map.findClosestRoad(vec3Pos)

  local wp = getBestNode(vec3Pos, -vec3FromPoint3F(pv:getRefNodeMatrix():getColumn(1)):normalized(), first, second)
  local path = map.getPath(wp, endWP)
  local newControlPoints = {}

  if debugPath then    
    local mapData = map.getMap()
    debugDrawer:drawSphere(vec3(mapData.nodes[first].pos):toPoint3F(), 2.1, ColorF(0.0,0.0,1.0,1.0))
    debugDrawer:drawSphere(vec3(mapData.nodes[second].pos):toPoint3F(), 2.1, ColorF(0.0,0.0,1.0,1.0))
    debugDrawer:drawSphere(vec3(mapData.nodes[wp].pos):toPoint3F(), 2.2, ColorF(1.0,1.0,1.0,1.0))
    for i, v in ipairs(path) do
      debugDrawer:drawSphere(vec3(mapData.nodes[v].pos):toPoint3F(), 2, ColorF(0.0,1.0,0.0,1.0))
    end
  end

  -- create decals
  local data = {}
  local stepDistance = 4
  local stopOnFarFade = false
  for i = 0, 1000, stepDistance do
    local pos, normal, wpName = getPathPositionDirection(path, i)
    if not pos or not normal then break end
    newControlPoints[wpName] = newControlPoints[wpName] or pos
    local distanceToDecal = (pos:toPoint3F() - vPos):len()
    local farAlpha = 1 - calculateFade(distanceToDecal, 50, 75)
    if stopOnFarFade and farAlpha < 0.01 then break end
    local nearAlpha = calculateFade(distanceToDecal, 10, 30)
    local alpha = math.min(nearAlpha, farAlpha)    
    if debugPath then debugDrawer:drawSphere(pos:toPoint3F(), 0.5, ColorF(0.0,1.0,1.0,1.0)) end
    if alpha > 0.01 then
      stopOnFarFade = true
      data.texture = 'art/arrow_waypoint_1.dds'
      data.position = pos:toPoint3F()
      data.color = ColorF(0.2, 0.53, 1, alpha )
      data.forwardVec = normal:toPoint3F()
      data.scale = Point3F(stepDistance, stepDistance, 1.5)
      Engine.Render.DynamicDecalMgr.addDecal(data)
    end
  end
  lastControlPoints = newControlPoints
end

-- public interface
M.onPreRender = onPreRender
M.setFocus = setFocus

return M
