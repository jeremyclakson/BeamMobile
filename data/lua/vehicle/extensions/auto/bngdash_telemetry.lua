-- BeamNG telemetry exporter for the phone instrument cluster.
--
-- Dropped into <game>/lua/vehicle/extensions/auto/ so the game loads it for
-- every vehicle automatically (see lua/vehicle/main.lua:
--   extensions.loadModulesInDirectory("lua/vehicle/extensions/auto", true))
--
-- It streams the OFFICIAL streams (electrics / engineInfo) as one JSON
-- object per frame over UDP to the PC bridge.  Field names are exactly the
-- ones the game itself uses, so the phone app needs no translation.
--
-- Configuration (optional), in the game's settings or this file:
--   BNGDASH_TELEMETRY_HOST / _PORT

local M = {}

local HOST = os.getenv('BNGDASH_TELEMETRY_HOST') or '127.0.0.1'
local PORT = tonumber(os.getenv('BNGDASH_TELEMETRY_PORT')) or 4445
local RATE = 1 / 30          -- 30 Hz

local ffi = require('ffi')
local socket = require('socket')

local udp = nil
local acc = 0
local last = 0

local function jsonEscape(s)
  return (tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' end
    if c == '\\' then return '\\\\' end
    if c == '\n' then return '\\n' end
    if c == '\r' then return '\\r' end
    if c == '\t' then return '\\t' end
    return string.format('\\u%04x', string.byte(c))
  end))
end

local function num(v)
  if type(v) == 'number' then
    if v ~= v or v == math.huge or v == -math.huge then return 'null' end
    return string.format('%.6g', v)
  end
  return 'null'
end

-- the electrics fields the dashboard needs, in the official spelling
local ELECTRICS_FIELDS = {
  'wheelspeed', 'airspeed', 'rpm', 'rpmTacho', 'gear_A', 'gearIndex',
  'signal_L', 'signal_R', 'turnsignal', 'hazard', 'hazard_enabled',
  'lights', 'lights_state', 'lowbeam', 'highbeam', 'lowhighbeam', 'fog',
  'fuel', 'watertemp', 'oiltemp', 'oil', 'oilpressure',
  'throttle', 'brake', 'clutch', 'steering',
  'parkingbrake', 'reverse', 'abs', 'lowfuel', 'lowpressure',
  'battery', 'checkengine', 'rpmTacho',
}

local function collectElectrics()
  local v = electrics.values
  local t = {}
  for i = 1, #ELECTRICS_FIELDS do
    local name = ELECTRICS_FIELDS[i]
    if v[name] ~= nil then
      t[#t + 1] = '"' .. name .. '":' .. num(v[name])
    end
  end
  return table.concat(t, ',')
end

local function collectEngineInfo()
  local e = engineInfo.values
  local t = {}
  -- engineInfo is an array-indexed table; keep the official indices
  for k, val in pairs(e) do
    if type(k) == 'number' then
      t[#t + 1] = '"' .. tostring(k) .. '":' .. num(val)
    end
  end
  return table.concat(t, ',')
end

local function updateGFX(dt)
  if not udp then
    udp = socket.udp()
    udp:settimeout(0)
    log('I', 'bngdash-telemetry', 'streaming to ' .. HOST .. ':' .. PORT)
  end
  acc = acc + dt
  if acc < RATE then return end
  acc = 0

  local body = '{"type":"stream","electrics":{' .. collectElectrics() ..
      '},"engineInfo":{' .. collectEngineInfo() .. '}}'
  udp:sendto(body, HOST, PORT)
end

function M.onExtensionLoaded()
  log('I', 'bngdash-telemetry', 'loaded')
  return true
end

function M.updateGFX(dt)
  updateGFX(dt)
end

return M
