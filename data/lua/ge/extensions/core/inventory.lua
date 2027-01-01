-- This Source Code Form is subject to the terms of the bCDDL, v. 1.1.
-- If a copy of the bCDDL was not distributed with this
-- file, You can obtain one at http://beamng.com/bCDDL-1.1.txt

local M = {}
local logTag = 'inventory'

local itemsTable = {}
local function existItem(entryTable, valueObj)
  -- log('I', logTag, 'existItem called ... type(entryTable) = '..type(entryTable) ..'  type(valueObj) = '..type(valueObj))
  -- dump(entryTable)
  -- dump(valueObj)
  local found = false
  for _,item in ipairs(entryTable) do
    for k,v in pairs(item) do
      if valueObj[k] == v then
        found = true
      end
    end

    if found then
      -- log('I', logTag, 'Found duplicate!')
      goto continue
    end
  end
  ::continue::
  return found
end

local function addItem(itemType, valueObj)
  log('I', logTag, 'addItem called... itemType '..tostring(itemType)..' '..type(valueObj))

  local valueObjType = type(valueObj)

  if itemType and valueObj then
    itemType = string.upper(itemType)
    if not itemsTable[itemType] then
      if valueObjType == 'table' then
        itemsTable[itemType] = {}
      else
        itemsTable[itemType] = 0
      end
    end

    if valueObjType == 'table' then
      local entry = itemsTable[itemType]
      if not existItem(entry, valueObj) then
        table.insert(entry, valueObj)
      end
    else
      itemsTable[itemType] = itemsTable[itemType] + valueObj    
    end
  end

  dump(itemsTable)
end

local function removeItem()
end

local function getItem(itemType, itemId)
  local itemEntry = itemsTable[itemType]
  local result = nil
  if type(itemEntry) == 'table' then
    for _,v in ipairs(itemEntry) do
      if v.itemId == itemId then
        result = deepcopy(v)
      end      
    end
  else
    result = itemEntry or 0
  end

  return result
end

local function useItem(itemType, itemId)
end

local function getItemList(itemType)
  -- object containing a list of objects for the itemType
  -- {
  --   $$$Parts: {
  --       {model = 'filter', config = 'etk800_m', color = '1 1 1 1',},
  --       {model = 'muffler', config = 'etk800_m', color = '1 1 1 1',},
  --       {model = 'tire', config = 'etk800_m', color = '1 1 1 1',},
  --       {itemId = 8, model = 'door', config = 'etk800_m', color = '1 1 1 1',},
  --   },
  --   $$$_Cars: {
  --       {itemId = 1, model = 'etk800', config = 'etk800_m', color = '1 1 1 1',},
  --       {itemId = 2, model = 'etk800', config = 'etk800_m', color = '1 1 1 1',},
  --       {itemId = 3, model = 'etk800', config = 'etk800_m', color = '1 1 1 1',},
  --       {itemId = 4, model = 'etk800', config = 'etk800_m', color = '1 1 1 1',},
  --       {itemId = 5, model = 'etk800', config = 'etk800_m', color = '1 1 1 1',},
  --   } 
  -- }

  itemsTable[itemType] = itemsTable[itemType] or {}
  local result = deepcopy(itemsTable[itemType])
  return result
end

local function save()
end

local function load()
end

local function onInit()
end

local function processOnEvent(onEventData)
  -- log('I', logTag, 'processOnEvent called...')
  if onEventData then
    for key,entry in pairs(onEventData) do
      local itemType = '$$$_'..string.upper(key)
      if type(entry) == 'table' then
        for _,item in ipairs(entry) do
          addItem(itemType, item)
        end
      else
          addItem(itemType, entry)
      end
    end
  end
end

M.addItem = addItem
M.getItem = getItem
M.getItemList = getItemList
M.processOnEvent = processOnEvent
return M

-- core_inventory.addItem("$$$_Money", 200)

-- core_inventory.addItem("$$$_Part", {name='etk800', config='etk800_m'})
-- core_inventory.addItem("$$$_Car", {model='etk800', config='etk800_m', color='1 1 1 1'})
-- core_inventory.useItem("$$$_Car", 5)
-- core_inventory.useItem("$$$_Part", 'muffler', 5)


