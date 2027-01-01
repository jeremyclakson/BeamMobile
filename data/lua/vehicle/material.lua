-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

require("utils")
local M = {}

local triggers = {}

M.switches = {}

local switchMaterialCache = {}
local deformMeshes = {}
local brokenSwitches = {}
local switchedMats = {}

-- really needs to be global as the particle filters use this
mv = {}

local function materialLoadStr(str, name)
  local f, err = loadstring("return function () " .. str .. " end", name or str)
  if f then return f() else return f, err end
end

local function switchMaterial(msc, matname)
  if switchedMats[msc] == nil or switchedMats[msc] ~= matname then
    switchedMats[msc] = matname
    obj:switchMaterial(msc, matname)
  end
end

local function init()
  if obj.ibody == nil then
    return
  end

  -- clean material cache
  switchMaterialCache = {}
  triggers = {}

  -- store the flexbody materials for later usage
  local flexmeshMats = {}
  v.data.flexbodies = v.data.flexbodies or {}

  for flexKey, flexbody in pairs(v.data.flexbodies) do
    local matNamesStr = obj.ibody:getMeshsMaterials(flexbody.mesh)
    --log('D', "material.init", "flexbody mesh '"..flexbody.mesh.."' contains the following materials: " .. matNamesStr)
    flexmeshMats[flexbody.mesh] = split(trim(matNamesStr)," ")
  end

  -- now the glow map
  if v.data.glowMap ~= nil then
    for orgMat, gm in pairs (v.data.glowMap) do
      --log('D', "material.init", "getSwitchableMaterial("..orgMat..")")
      local meshStr = obj.ibody:getMeshesContainingMaterial(orgMat)
      --log('D', "material.init", "[glowmap] meshes containing material " .. orgMat .. ": " .. tostring(meshStr))
      local meshes = split(trim(meshStr)," ")
      --if(not meshes or #meshes == 0 or (#meshes == 1 and meshes[1] == '')) then log('E', "material.init", "[glowmap] No meshes containing material " .. orgMat) end
      for meshi, mesh in pairs(meshes) do
        local gmat = deepcopy(gm)
        gmat.orgMat = orgMat

        if mesh == "" then goto continue end
        gmat.msc = obj.ibody:getSwitchableMaterial(orgMat, gm.off, mesh)
        if gmat.msc and gmat.msc >= 0 then
          --dump(gmat)
          switchMaterialCache[gmat.msc] = orgMat
          local switchName = tostring(orgMat) .. "|"..tostring(mesh)
          --log('D', "material.init", "[glowmap] created materialSwitch '"..switchName.."' [" .. tostring(gmat.msc) .. "] for material " .. tostring(orgMat) .. " on mesh " .. mesh)
          gmat.mesh = mesh
          M.switches[switchName] = gmat.msc
          local fields = {}
          if gm.simpleFunction then
            local cmd = nil
            if type(gm.simpleFunction) == 'string' then
              cmd = "mv."..gm.simpleFunction..""
              mv[gm.simpleFunction] = 0
              if not triggers[gm.simpleFunction] then triggers[gm.simpleFunction] = {} end
              table.insert(triggers[gm.simpleFunction], gmat)
            elseif type(gm.simpleFunction) == 'table' then
              --dump(gm.simpleFunction)
              for fk, fc in pairs(gm.simpleFunction) do
                mv[fk] = 0
                local s = '(mv.'..fk..'*'..fc..')'
                table.insert(fields, s)
                mv[fk] = 0
              end
              cmd = "(" .. join(fields, " + ") .. ")"
              --log('D', "material.init", cmd)
              --dump(gmat)

              for fk, fc in pairs(gm.simpleFunction) do
                if triggers[fk] == nil then triggers[fk] = {} end
                --log('D', "material.init", "adding to triggers " .. fk)
                table.insert(triggers[fk], gmat)
              end
            end
            --if gm.limit then
            --    cmd = 'math.min('..gm.limit..', ('..cmd..'))'
            --end
            cmd = "return "..cmd
            --print (cmd)
            gmat.evalFunction = materialLoadStr(cmd)

          elseif gm.advancedFunction and gm.advancedFunction.triggers and gm.advancedFunction.cmd then
            gmat.evalFunction = materialLoadStr(gm.advancedFunction.cmd)
            for fk, fc in pairs(gm.advancedFunction.triggers) do
              mv[fc] = 0
              if not triggers[fc] then triggers[fc] = {} end
              table.insert(triggers[fc], gmat)
            end
          end
        else
          log('E', "material.init", "[glowmap] failed to create materialSwitch '"..switchName.."' for material " .. tostring(k) .. " on mesh " .. tostring(mesh))
        end
        ::continue::
      end
    end
  end

  --log('D', "material.init", "###########################################################################")
  --dump(triggers)
  --dumpTableToFile(triggers, false, "triggers.js")
  --log('D', "material.init", "###########################################################################")
  -- and the deform groups
  local switchTmp = {}

  -- debug helper: list all materials on a mesh:
  --for flexKey, flexbody in pairs(v.data.flexbodies) do
  --    log('D', "material.init", "flexbody mesh '"..flexbody.mesh.."' contains the following materials: " .. obj.ibody:getMeshsMaterials(flexbody.mesh))
  --end

  for flexKey, flexbody in pairs(v.data.flexbodies) do
    if flexbody.deformGroup and flexbody.deformGroup ~= "" then

      if flexbody.deformSound and flexbody.deformSound ~= "" then    -- cache deform sounds
        deformMeshes[flexbody.deformGroup] = flexbody
      end
      --log('I', "material.init", "found deformGroup "..flexbody.deformGroup.." on flexmesh " .. flexbody.mesh)
      local meshStr = obj.ibody:getMeshesContainingMaterial(flexbody.deformMaterialBase)

      --log('I', "material.init", "[deformgroup] meshes containing material " .. flexbody.deformMaterialBase .. ": " .. tostring(meshStr))
      --log('I', "material.init", "flexbody mesh '"..flexbody.mesh.."' contains the following materials: " .. obj.ibody:getMeshsMaterials(flexbody.mesh))


      for mati, matName in pairs(flexmeshMats[flexbody.mesh]) do
        if matName == "" then goto continue end
        local switchName = tostring(matName) .. "|" .. tostring(flexbody.mesh)
        local s = M.switches[switchName]
        if s == nil then
          s = obj.ibody:getSwitchableMaterial(matName, matName, flexbody.mesh)
          if s >= 0 then
            --log('I', "material.init", "[deformgroup] created materialSwitch '"..switchName.."' [" .. tostring(s) .. "] for material " .. tostring(matName) .. " on mesh " .. tostring(flexbody.mesh))
          end
        else
          --log('I', "material.init", "[deformgroup] reused materialSwitch '"..switchName.."' [" .. tostring(s) .. "] for material " .. tostring(matName) .. " on mesh " .. tostring(flexbody.mesh))
        end
        if s and s >= 0 then
          switchMaterialCache[s] = matName
          M.switches[switchName] = s
          if switchTmp[flexbody.deformGroup] == nil then
            switchTmp[flexbody.deformGroup] = {}
          end
          table.insert(switchTmp[flexbody.deformGroup], {switch = s, dmgMat = flexbody.deformMaterialDamaged, mesh = flexbody.mesh, deformGroup = flexbody.deformGroup})
        else
          log('W', "material.init", "[deformgroup] failed to create materialSwitch '"..switchName.."' for material " .. tostring(matName) .. " on mesh " .. tostring(flexbody.mesh))
        end
        ::continue::
      end
    end
  end

  -- add flexmesh switches to beam of the same deform group
  if v.data.beams ~= nil then
    local assignStats = {}

    for i, b in pairs(v.data.beams) do
      if b.deformGroup then
        local deformGroups = type(b.deformGroup) == "table" and b.deformGroup or {b.deformGroup}
        for _, g in pairs(deformGroups) do
          if switchTmp[g] ~= nil then
            for sk, sv in pairs(switchTmp[g]) do
              if b.deformSwitches == nil then b.deformSwitches = {} end
              b.deformSwitches[sv.switch] = sv
              switchMaterial(sv.switch, sv.dmgMat) -- preload dmg material
              if assignStats[g] == nil then assignStats[g] = 0 end
              assignStats[g] = assignStats[g] + 1
            end
          else
            --log('W', "material.init", "deformGroup on beam not found on any flexmesh: "..beam.deformGroup)
          end
        end
      end
    end
    --log('I', "material.init", "available deformGroups:")
    --for k, va in pairs (assignStats) do
    --    log('I', "material.init", " * " .. k .. " on " .. va .. " beams")
    --end
  end

  -- switch all the materials through their states to precompile the shaders so it doesnt lag when the material switches really
  local matSet = {}
  for tk,tv in pairs(triggers) do
    for k, s in pairs(tv) do
      matSet[s.msc] = s
    end
  end

  for _, s in pairs(matSet) do
    if s.on then
      switchMaterial(s.msc, s.on)
    end
    if s.on_intense then
      switchMaterial(s.msc, s.on_intense)
    end
    obj:resetMaterials(s.msc)
  end

  for k,va in pairs(M.switches) do
    if matSet[va] == nil then
      obj:resetMaterials(va)
    end
  end
  brokenSwitches = {}
  switchedMats = {}
end

local function funcChanged(f, val)
  --log('D', "material.funcChanged", "funcChanged("..f..","..val)
  if not triggers[f] then return end
  if type(val) == "boolean" then val = val and 1 or 0 end
  -- only once
  if mv[f] == val then return end
  mv[f] = val
  -- switch the materials
  for f, vNotUsed in pairs(triggers) do
    for ka, va in pairs(triggers[f]) do
      local localVal = va.evalFunction()
      if localVal == nil then return end -- TODO: error report
      if brokenSwitches[va.msc] == nil then
        local newMat = nil
        if localVal >= 0.01 then
          newMat = va.on
          if va.on_intense ~= nil then -- we have sth with 2 glow layers
            if localVal > 0.5 then
              newMat = va.on_intense
            end
          end
        end
        --log('D', "material.funcChanged", "switchMaterial(" .. tostring(va.msc) .. ", '" .. tostring(newMat).."')")
        if newMat == nil then
          obj:resetMaterials(va.msc)
        else
          obj:switchMaterial(va.msc, newMat)
        end
      end
    end
  end
end

local function switchBrokenMaterial(beam)
  for msc, g in pairs(beam.deformSwitches) do
    --log('D', "material.switchBrokenMaterial", "switchBrokenMaterial(" .. tostring(msc) .. ", '" .. tostring(newMat).."') ["..tostring(switchMaterialCache[msc]).. "]")
    --log('D', "material.switchBrokenMaterial", "mesh broke: "..g.mesh.. " with deformGroup " .. g.deformGroup)
    props.disablePropsInDeformGroup(g.deformGroup)
    local dm = deformMeshes[g.deformGroup]
    if dm then --if there is a mesh assigned to this deformGroup
      if dm.deformSound and dm.deformSound ~= "" and not brokenSwitches[msc] then    --check if the mesh has a deform sound
        sounds.playSoundOnceAtNode(dm.deformSound, beam.id1, dm.deformVolume or 1)   --play the deform sound
        beamstate.addDamage(500)
      end
    end
    obj:switchMaterial(msc, g.dmgMat)
    brokenSwitches[msc] = true
  end
end

local function reset()
  for k,va in pairs(M.switches) do
    obj:resetMaterials(va)
  end
  brokenSwitches = {}
end

local function destroy()
  if obj.ibody == nil then
    -- if it failed to initialize correctly, there is nothing to be destroyed here
    return
  end

  -- switch back all the materials
  for tk,tv in pairs(triggers) do
    for k,s in pairs(tv) do
      --log('D', "material.destroy", "switching material back to its original: "..s.msc.." -> ".. s.orgMat)
      obj:switchMaterial(s.msc, s.orgMat)
    end
  end

  -- and destroy the rest
  obj:destroyMaterials()
  M.switches = {}
  brokenSwitches = {}
  switchMaterialCache = {}
end

-- public interface
M.funcChanged = funcChanged
M.init = init
M.reset = reset
M.destroy = destroy
M.switchBrokenMaterial = switchBrokenMaterial

return M
