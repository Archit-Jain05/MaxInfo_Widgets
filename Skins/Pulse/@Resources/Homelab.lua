-- Homelab card (2x2, stacked with To Do as stack C, Stacks.lua) and the Homelab strip (4x1, on its own: Stack=none). Reads the homelab dashboard's read-only widget feed
-- (the whole JSON, from [Feed]) and fills the card's variables: uptime, memory / temperature / storage with their
-- bars, one row per app with its state, the newest alerts, then sessions and the last backup.
-- Switching to To Do and back: Switch(), from a left or right swipe or a double-click on either card (a cross-fade).

local Stacks, stack
local APPS, ALERTS = 5, 1   -- slots in the skin (options Apps and Alerts)
local GREEN, AMBER, RED, MUTED, INK = '48,209,88', '255,204,0', '255,69,58', '150,155,164', '237,238,240'
local lastSwitch = -1e9
local checked = false

local function set(k, v) SKIN:Bang('!SetVariable', k, tostring(v)) end

local function field(js, key)   -- "key":"text" -> text; "key":12 / true -> "12" / "true"
  local s = js:match('"' .. key .. '":"(.-)"%s*[,}]')
  if s then return (s:gsub('\\"', '"'):gsub('\\\\', '\\')) end
  return js:match('"' .. key .. '":%s*([^,}]*)')
end

local function split(s, sep)
  local out = {}
  for part in (s or ''):gmatch('[^' .. sep .. ']+') do out[#out + 1] = part end
  return out
end

local function usage(p)   -- Pulse's ring colours: blue, yellow from 60 %, red from 85 %
  if p >= 85 then return RED elseif p >= 60 then return AMBER end
  return '10,132,255'
end

function Initialize()
  Stacks = dofile(SKIN:GetVariable('@') .. 'Stacks.lua')
  stack = SELF:GetOption('Stack', 'C')
  APPS = SELF:GetNumberOption('Apps', APPS)
  ALERTS = SELF:GetNumberOption('Alerts', ALERTS)
end

-- Shows the other card of the stack in this spot (one switch per swipe gesture or double-click).
function Switch()
  if stack == 'none' then return end
  if os.clock() - lastSwitch < 0.6 then return end
  lastSwitch = os.clock()
  Stacks.next(stack)
end

-- state: 'ok' (the feed answered: Lua checks it is the summary), 'down' (no answer) or 'nokey' (an unreadable answer).
-- An answer that isn't the summary is either a refused key (the dashboard's JSON error) or an older dashboard
-- without widgets (its 404 page).
local MESSAGES = {
  down = { 'Server down', 'No answer from the Pi. Retrying every 20 s.' },
  nokey = { 'Add a widget key', 'Dashboard, Widgets: make a key. Right-click this card: Edit the address and key.' },
  old = { 'No widget data yet', 'Update the dashboard on the Pi, then make a key on its Widgets page.' },
}
function Show(state)
  local js = ''
  if state == 'ok' then
    js = SKIN:GetMeasure('Feed'):GetStringValue()
    if not js:find('"v":1', 1, true) then state = js:find('Widget key', 1, true) and 'nokey' or 'old' end
  end
  if state ~= 'ok' then
    local m = MESSAGES[state] or MESSAGES.nokey
    set('Dot', state == 'down' and RED or AMBER)
    set('Uptime', m[1]); set('Status', m[1]); set('UpShort', '--'); set('AppsUp', '')
    set('Note', m[2]); set('NoteA', 255); set('FootS', ''); set('FootB', '')
    for i = 1, APPS do set('A' .. i .. 'N', ''); set('A' .. i .. 'S', ''); set('A' .. i .. 'A', 0) end
    set('L1T', m[2]); set('L1W', ''); set('L1C', MUTED); set('L1G', '')   -- the strip has no note area: the hint goes on its alert line
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
    return
  end
  local ok, attention = field(js, 'ok') == 'true', tonumber(field(js, 'attention')) or 0
  set('Dot', (ok and attention == 0) and GREEN or AMBER)
  set('NoteA', 0)
  local up = field(js, 'uptime') or ''
  set('Uptime', up ~= '' and ('Up ' .. up) or '')
  local secs = tonumber(field(js, 'uptimeS')) or -1   -- short form for the strip: "12h 31m", "3d 4h"
  local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
  set('UpShort', secs < 0 and '--' or d > 0 and (d .. 'd ' .. h .. 'h') or h > 0 and (h .. 'h ' .. m .. 'm') or (m .. 'm'))
  set('Status', field(js, 'status') or '')
  set('AppsUp', (field(js, 'appsUp') or '?') .. ' of ' .. (field(js, 'appsTotal') or '?') .. ' up')

  local mem, temp, disk = tonumber(field(js, 'usedPct')) or 0, tonumber(field(js, 'tempC')) or 0, tonumber(field(js, 'diskUsedPct')) or 0
  set('MemV', mem .. '%'); set('MemW', mem); set('MemC', usage(mem))
  set('TempV', temp)   -- the degree sign is in the meter (Lua text reaches Rainmeter as ANSI); set('TempW', math.min(100, math.floor(temp / 85 * 100 + 0.5))); set('TempC', temp >= 70 and RED or temp >= 60 and AMBER or GREEN)
  set('DiskV', disk .. '%'); set('DiskW', disk); set('DiskC', usage(disk))

  local apps = split(field(js, 'apps'), ';')
  for i = 1, APPS do
    local a = apps[i]
    if i == APPS and #apps > APPS then a = nil end   -- the last slot says how many more
    local name, st
    if a then name, st = a:match('^(.*)=(%a+)$') end   -- ("a and a:match()" would keep only the first capture)
    if name then
      set('A' .. i .. 'N', name); set('A' .. i .. 'A', 255)
      set('A' .. i .. 'S', st:sub(1, 1):upper() .. st:sub(2))
      set('A' .. i .. 'C', st == 'running' and GREEN or st == 'unhealthy' and AMBER or RED)
      set('A' .. i .. 'SC', st == 'running' and MUTED or st == 'unhealthy' and AMBER or RED)
    elseif i == APPS and #apps > APPS then
      set('A' .. i .. 'N', (#apps - APPS + 1) .. ' more apps'); set('A' .. i .. 'S', ''); set('A' .. i .. 'A', 0); set('A' .. i .. 'SC', MUTED)
    else
      set('A' .. i .. 'N', ''); set('A' .. i .. 'S', ''); set('A' .. i .. 'A', 0)
    end
  end

  local alerts = split(field(js, 'alerts'), ';')
  for i = 1, ALERTS do
    local a = alerts[i]
    local text, when
    if a then text, when = a:match('^(.*)=(.-)$') end
    if text then
      local warn = text:sub(1, 1) == '!'
      if warn then text = text:sub(2) end
      set('L' .. i .. 'T', text); set('L' .. i .. 'W', when); set('L' .. i .. 'C', warn and AMBER or INK); set('L' .. i .. 'G', warn and '!' or '')
    else
      set('L' .. i .. 'T', i == 1 and 'No alerts in the last 14 days' or ''); set('L' .. i .. 'W', ''); set('L' .. i .. 'C', MUTED); set('L' .. i .. 'G', '')
    end
  end
  local sessions = tonumber(field(js, 'sessions')) or 0
  set('FootS', sessions .. ' Claude ' .. (sessions == 1 and 'session' or 'sessions')); set('FootB', 'backup ' .. (field(js, 'backupAgo') or 'never'))
  SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
end

-- (hiding waits for the first update: Rainmeter shows the window after Initialize, undoing a hide there)
function Update()
  if not checked then checked = true; if stack ~= 'none' then Stacks.hideIfNotShown(stack) end end
  return 0
end
