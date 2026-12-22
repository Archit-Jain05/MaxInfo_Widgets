-- Homelab card (2x2, stacked with To Do as stack C, Stacks.lua) and the Homelab strip (4x1, on its own: Stack=none). Reads the homelab dashboard's read-only widget feed
-- (the whole JSON, from [Feed]) and fills the card's variables: uptime, memory / temperature / storage with their
-- bars, one row per app with its state, the newest alerts, then sessions and the last backup.
-- The card (Graphs=1) draws a graph under each reading instead of a bar, and has a Clear alerts button: see below.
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

-- ---- What the card remembers (Graphs=1): readings for the graphs, and the alerts that were cleared ----
-- Kept in Rainmeter's settings folder, not with the skin, so it survives a Pulse update and never gets published.
-- Lines: "temp <time> <value>" and "clear <from> <to> <alert text>".
local statePath                     -- nil on the strip: it keeps nothing
local hist = { temp = {} }
local EVERY, KEEP = 50, 3600        -- one a minute, for an hour
local cleared = {}                  -- alert text -> { from, to }: when the cleared one happened, as closely as known

local function load()
  local f = io.open(statePath, 'r')
  if not f then return end
  for line in f:lines() do
    local k, a, b, text = line:match('^(%a+) (%-?[%d%.]+) (%-?[%d%.]+) ?(.*)$')
    if hist[k] then table.insert(hist[k], { tonumber(a), tonumber(b) })
    elseif k == 'clear' then cleared[text] = { tonumber(a), tonumber(b) } end
  end
  f:close()
end

local function save()
  local f = io.open(statePath, 'w')
  if not f then return end
  for k, list in pairs(hist) do for _, p in ipairs(list) do f:write(k, ' ', p[1], ' ', p[2], '\n') end end
  for text, c in pairs(cleared) do f:write('clear ', c[1], ' ', c[2], ' ', text, '\n') end
  f:close()
end

local function sample(k, value)
  local list, now = hist[k], os.time()
  while list[1] and (list[1][1] < now - KEEP or list[1][1] > now) do table.remove(list, 1) end
  if not list[1] or now - list[#list][1] >= EVERY then list[#list + 1] = { now, value } end
  local points = { unpack(list) }   -- what to draw: the saved readings, then this one
  points[#points + 1] = { now, value }
  return points
end

-- A graph in the box (x, GT)-(x + GW, GB), logical px: variables <name>Line, <name>Area and the end dot <name>X, <name>Y.
-- points: { position, value }, oldest first, stretched over the width. The scale fits the values, at least span high
-- (so a steady reading looks steady, not jagged).
local GW, GT, GB = 58, 60, 74
local function graph(name, x, points, span)
  local S = tonumber(SKIN:GetVariable('S'))
  local lo, hi = math.huge, -math.huge
  for _, p in ipairs(points) do lo, hi = math.min(lo, p[2]), math.max(hi, p[2]) end
  local pad = math.max(0, span - (hi - lo)) / 2
  lo, hi = lo - pad, hi + pad
  local first, last = points[1][1], points[#points][1]
  local out, px, py = {}
  for i, p in ipairs(points) do
    px = (x + (last > first and (p[1] - first) / (last - first) or 1) * GW) * S
    py = (GB - (p[2] - lo) / (hi - lo) * (GB - GT)) * S
    out[i] = string.format('%.1f,%.1f', px, py)
  end
  if #out == 1 then out[2] = out[1] end   -- a first reading: just the dot
  local line = table.concat(out, ' | LineTo ')
  set(name .. 'Line', line)
  set(name .. 'Area', string.format('%s | LineTo %.1f,%.1f | LineTo %s,%.1f | ClosePath 1', line, px, GB * S, out[1]:match('^[^,]+'), GB * S))
  set(name .. 'X', string.format('%.1f', px)); set(name .. 'Y', string.format('%.1f', py))
end

-- The feed says "12 h ago", not when. So: the span of time an alert can have happened in, given the rounding.
local function happened(when, now)
  local n, unit = when:match('^(%d+) (%a+)')
  local size = unit == 'h' and 3600 or unit == 'days' and 86400 or 60
  local at = now - (tonumber(n) or 0) * size
  local slack = size / 2 + (unit == 'days' and 1800 or 60)
  return at - slack, at + slack
end

-- Cleared, and not happened again since? (A later one counts as new; the span narrows as the age ticks over.)
local function isCleared(text, when, now)
  local c = cleared[text]
  if not c then return false end
  local from, to = happened(when, now)
  if from > c[2] then cleared[text] = nil; return false end
  if math.max(from, c[1]) <= math.min(to, c[2]) then c[1], c[2] = math.max(from, c[1]), math.min(to, c[2]) end
  return true
end

-- The Clear alerts button: hides the alerts the card knows of, on this PC only. (The key is read-only, and the
-- dashboard and the phone keep their own read marks too.)
function ClearAlerts()
  local js = SKIN:GetMeasure('Feed'):GetStringValue()
  if not statePath or not js:find('"v":1', 1, true) then return end
  local now = tonumber(field(js, 'at')) or os.time()
  for text, c in pairs(cleared) do if c[2] < now - 15 * 86400 then cleared[text] = nil end end   -- the feed drops them after 14 days
  for _, a in ipairs(split(field(js, 'alerts'), ';')) do
    local text, when = a:match('^!?(.*)=(.-)$')
    if text then cleared[text] = { happened(when, now) } end
  end
  Show('ok')
end

-- The refresh icon: asks the server now. The card says Refreshing until it answers, or Server down after WAIT seconds
-- without one (Update, below). After that it keeps asking every RETRY seconds.
local WAIT, RETRY = 20, 20
local asked, retryAt
local function ask()
  if asked then return end
  asked, retryAt = os.time(), nil
  SKIN:Bang('!CommandMeasure', 'Feed', 'Update')
end
function Refresh()
  set('Uptime', 'Refreshing'); set('RefreshC', '10,132,255')
  SKIN:Bang('!UpdateMeterGroup', 'Head'); SKIN:Bang('!Redraw')
  ask()
end

function Initialize()
  Stacks = dofile(SKIN:GetVariable('@') .. 'Stacks.lua')
  if SELF:GetNumberOption('Graphs', 0) == 1 then
    local copy = tonumber(SKIN:GetVariable('Mirror', '0')) or 0   -- a copy on another monitor keeps its own
    statePath = SKIN:GetVariable('SETTINGSPATH') .. 'PulseHomelab' .. (copy > 0 and ('-' .. copy) or '') .. '.txt'
    load()
  end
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
  asked, retryAt = nil, nil
  set('RefreshC', MUTED)
  if state == 'ok' then
    js = SKIN:GetMeasure('Feed'):GetStringValue()
    -- (with the Pi down, Cloudflare still answers, with an error page of its own: that's down too)
    if not js:find('"v":1', 1, true) then
      state = js:find('Widget key', 1, true) and 'nokey' or js:find('could not be found', 1, true) and 'old' or 'down'
    end
  end
  if state ~= 'ok' then
    local m = MESSAGES[state] or MESSAGES.nokey
    set('Dot', state == 'down' and RED or AMBER)
    set('Uptime', m[1]); set('Status', m[1]); set('UpShort', '--'); set('AppsUp', '')
    set('Note', m[2]); set('NoteA', 255); set('FootS', ''); set('FootB', '')
    for i = 1, APPS do set('A' .. i .. 'N', ''); set('A' .. i .. 'S', ''); set('A' .. i .. 'A', 0) end
    set('L1T', m[2]); set('L1W', ''); set('L1C', MUTED); set('L1G', '')   -- the strip has no note area: the hint goes on its alert line
    SKIN:Bang('!HideMeterGroup', 'Alerts')
    if statePath then
      SKIN:Bang('!HideMeterGroup', 'Stats'); set('L1T', '')   -- the hint takes their place
      if state == 'down' then retryAt = os.time() + RETRY end
    end
    SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
    return
  end
  local ok, attention = field(js, 'ok') == 'true', tonumber(field(js, 'attention')) or 0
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
  set('TempV', temp); set('TempW', math.min(100, math.floor(temp / 85 * 100 + 0.5))); set('TempC', temp >= 70 and RED or temp >= 60 and AMBER or GREEN)   -- the degree sign is in the meter (Lua text reaches Rainmeter as ANSI)
  set('DiskV', disk .. '%'); set('DiskW', disk); set('DiskC', usage(disk))

  if statePath then
    local total, free = tonumber(field(js, 'totalMb')) or 0, split(field(js, 'trend'), ',')   -- free MB, one a minute, oldest first
    local points = {}
    for i = math.max(1, #free - 59), #free do
      if total > 0 then points[#points + 1] = { i, 100 * (total - tonumber(free[i])) / total } end
    end
    graph('Mem', 16, points[1] and points or { { 0, mem } }, 10)
    graph('Temp', 96, sample('temp', temp), 10)
    local up, of = tonumber(field(js, 'appsUp')) or 0, tonumber(field(js, 'appsTotal')) or 0
    set('AppsV', up .. '/' .. of .. ' apps up'); set('AppsC', up < of and AMBER or MUTED)
    SKIN:Bang('!ShowMeterGroup', 'Stats')
  end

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

  local alerts, all = {}, split(field(js, 'alerts'), ';')
  local now, warning = tonumber(field(js, 'at')) or os.time(), false
  for _, a in ipairs(all) do
    local text, when = a:match('^!?(.*)=(.-)$')
    if not (text and isCleared(text, when, now)) then
      alerts[#alerts + 1] = a
      warning = warning or a:sub(1, 1) == '!'
    end
  end
  local count = #alerts
  if #alerts == #all then warning, count = attention > 0, math.max(count, attention) end   -- (attention also counts alerts past the few the feed lists)
  set('AlertsN', count); set('AlertsC', count > 0 and AMBER or INK)
  set('Dot', (ok and not warning) and GREEN or AMBER)
  if statePath then
    SKIN:Bang(#alerts > 0 and '!ShowMeterGroup' or '!HideMeterGroup', 'Alerts')
    save()
  end
  for i = 1, ALERTS do
    local a = alerts[i]
    local text, when
    if a then text, when = a:match('^(.*)=(.-)$') end
    if text then
      local warn = text:sub(1, 1) == '!'
      if warn then text = text:sub(2) end
      set('L' .. i .. 'T', text); set('L' .. i .. 'W', when); set('L' .. i .. 'C', warn and AMBER or INK); set('L' .. i .. 'G', warn and '!' or '')
    else
      set('L' .. i .. 'T', i == 1 and (#all > 0 and 'No new alerts' or 'No alerts in the last 14 days') or ''); set('L' .. i .. 'W', ''); set('L' .. i .. 'C', MUTED); set('L' .. i .. 'G', '')
    end
  end
  local sessions = tonumber(field(js, 'sessions')) or 0
  set('FootS', sessions .. ' Claude ' .. (sessions == 1 and 'session' or 'sessions')); set('FootB', 'backup ' .. (field(js, 'backupAgo') or 'never'))
  SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
end

-- (hiding waits for the first update: Rainmeter shows the window after Initialize, undoing a hide there)
function Update()
  if not checked then checked = true; if stack ~= 'none' then Stacks.hideIfNotShown(stack) end end
  if asked and os.time() - asked >= WAIT then Show('down')
  elseif retryAt and os.time() >= retryAt then ask() end
  return 0
end
