-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

-- this utility compiles .dae to .cdae for faster loading
-- keep in mind that existing .cdae will be reused. Delete them beforehand if a clean state is required

-- path to compile dae files in. They are loaded separetly in their subfolders
local compilePaths = {'art/', 'vehicles/', 'levels/'}

local M = {}

local function resetObjects(cleanOnly)
  -- clean the old one before
  SimObject.setDefaultAddGroup('')

  if scenetree.ObjectsTempGroup then
    scenetree.ObjectsTempGroup:deleteAllObjects()
    scenetree.ObjectsTempGroup:delete()
  end
  -- recreate it freshly
  if not cleanOnly then
    createObject("SimGroup"):registerObject('ObjectsTempGroup')
    SimObject.setDefaultAddGroup('ObjectsTempGroup')
  end
end

local function loadMaterials(path)
  -- old material.cs support
  local matFiles = FS:findFilesByRootPattern( path, 'materials.cs', -1, true, false)
  for k,v in pairs(matFiles) do
    TorqueScript.exec(v)
  end
  local matFiles = FS:findFilesByRootPattern( path, '.material.json', -1, true, false)
  for k,v in pairs(matFiles) do
    Sim.deserializeObjectsFromFile(v, false)
  end
end

local function work(job)
  TorqueScript.eval("$disableTerrainMaterialCollisionWarning=1;$disableCachedColladaNotification=1;")

  local allFilesCheckOnly = FS:findFilesByRootPattern('', '*.dae', -1, true, false) -- do not use for iterating

  local fileCount = #allFilesCheckOnly
  local fileCountDone = 0
  local compiledFiles = {}

  -- we need to load the separate folders isolated, as the names of materials and objects will clash otherwise
  for _, baseDir in pairs(compilePaths) do
    local dirs = getDirectories(baseDir)
    for _, dir in pairs(dirs) do
      resetObjects()
      loadMaterials(dir)

      log('D', 'collada compile', '*** Converting collada files in path: ' .. tostring(dir))
      local files = FS:findFilesByRootPattern( dir, '*.dae', -1, true, false)
      -- filter paths to only return filename without extension
      for i = 1, #files do
        job.yield() -- lets give the game some time and space :)
        local f = files[i]
        local dir, filename, ext = string.match(f, "(.-)([^/]-([^%.]+))$")
        local src = f
        local dst = dir .. filename:sub(1, -4) .. 'cdae'
        local dstData = '' -- dir .. filename:sub(1, -4) .. 'meshes.json' -- do not use this feature for now
        if compileCollada(src, dst, dstData) ~= 0 then
          log('E', 'collada compile', 'unable to compile file: '..src)
        else
          -- log('D', 'collada compile', '* '..src .. ' : OK')
          compiledFiles[src] = 1
        end
        fileCountDone = fileCountDone + 1
        log('A', 'compilemeshes', 'progress: file ' .. fileCountDone .. ' / ' .. fileCount .. ' ( ' .. round((fileCountDone/fileCount)*100) .. '% ): ' .. src)
      end
    end
  end
  resetObjects(true)

  dump(compiledFiles)

  -- checking for missed files
  local exitCode = 0
  for _, f in pairs(allFilesCheckOnly) do
    if not compiledFiles[f] then
      log('E', 'compilemeshes', 'Missed compilation of file: ' .. tostring(f))
      exitCode = 1
    end
  end

  log('A', 'compilemeshes', 'Script done. Exit code: ' .. tostring(exitCode))
  shutdown(exitCode)
end

local function onExtensionLoaded()
  extensions.core_jobsystem.create(work, 1) -- yield every second, good for background tasks
end

-- interface
M.onExtensionLoaded = onExtensionLoaded
M.work = work

return M
