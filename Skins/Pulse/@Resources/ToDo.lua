-- To Do card (2x2), like the iOS Reminders widget: a header with "To Do" and the list name (accent) on the
-- left and the number of open tasks in big type on the right; below, that list's tasks as a continuous list
-- across the full width (6 visible), each with a check circle, its title and its due date (blue today, red overdue;
-- a yellow star when important), with hairlines between rows and a thin scrollbar.
-- Clicking a circle ticks the task off: the circle fills with a check, the task fades out after a
-- moment, and PulseAct writes it to the To Do app's database (right away if the app is closed,
-- otherwise as soon as it closes; the app syncs it from there). Repeating tasks open To Do instead,
-- since completing one there also creates its next occurrence. Clicking the rest of a row opens To Do.
-- Each wheel notch glides the list one row (quick notches add up). The rows are recycled: 6 row
-- meters in ToDo.ini are refilled from the list as it scrolls, so a list can be any length.
-- The list pill in the header opens a dropdown of the lists over the card (the shown one checked; the wheel
-- scrolls it when there are more than fit); clicking one shows it (remembered in ToDo.ini), clicking anywhere
-- else closes it. Hovering a task shows a bin on its right: the first click arms it (red), a second within
-- ARM seconds deletes the task (PulseAct, queued like ticks in ToDoDeleting while the app is open).
-- After the open tasks come the list's checked-off ones (the 25 newest, from ToDoDone, which PulseAct
-- todo-completed publishes whenever the data changes) under an 'N completed' row, filled and struck through;
-- a task ticked here moves there straight away. Clicking a checked-off task's circle reopens it: it goes back
-- to the top of the list (PulseAct todo-undone, queued in ToDoReopening while the app is open).
-- The box at the bottom adds a task to the list shown: it appears at the top straight away, and PulseAct
-- writes it to the app's database the same way as ticks (queued in ToDoAdding while the app is open).
-- Data comes from PulseTemps (HKCU\Software\Pulse ToDo / ToDoLists / ToDoSynced / ToDoPending),
-- read from the To Do app's own database, so it's as fresh as the app's last sync.
-- This file is saved as UTF-16 so Rainmeter hands Lua UTF-8: titles keep emoji and any script.

local SLOTS, VISIBLE = 11, 6               -- row meters in ToDo.ini, rows that fit below the header
local TOP, PITCH = 62, 25                  -- first row's text top, row pitch
local TITLE_W = 190                        -- title width with nothing on the right (room left for the bin)
local BAR_TOP, BAR_H = 58, 150             -- scrollbar track
local BLUE, RED, MUTED = '10,132,255', '255,69,58', '150,155,164'
local DURATION = 0.2                       -- glide per notch, seconds (on the Anim ActionTimer)
local TICK_SHOW = 1.2                      -- seconds a ticked task stays (checked) before it goes
local STRIKE = 0.3                          -- seconds for the strike line to cross a ticked title
local ARM = 3                               -- seconds an armed bin waits for the second click
local DROP_ROWS, DROP_PITCH = 9, 20         -- dropdown rows (meters in ToDo.ini) and their pitch

local sent, S = {}, nil
local items = {}                           -- rows: { title, right, rightColor, fill, id, repeating, kind ('head'/'done') }
local pos, target = 0, 0                   -- scroll offset in rows (pos animates toward target)
local from, start, sliding = 0, 0, false
local picking = false                      -- the list dropdown is open
local dropOff = 0                          -- first list shown in the dropdown
local deleting = {}                         -- task id -> os.clock() when deleted here
local armed, armedAt = nil, 0               -- the task whose bin was clicked once, and when
local loaded = 0                           -- os.clock() at load
local lists = {}                           -- { id, name, open, default } in the app's order
local ticked = {}                          -- task id -> os.clock() when ticked here
local tickedInfo = {}                      -- task id -> { title, list id }, for the completed section
local lastSynced = nil                      -- the data stamp ToDoDone was last published for
local reopened = {}                         -- task id -> { os.clock(), title, list id }: reopened here, shown first
local widths = {}                          -- title -> its drawn width in px (for the strike line)
local added = {}                           -- guid -> { list id, title }: added here, until the app's data has it
local taps, firstTap = 0, nil              -- clicks in the current burst, and what the first one hit
local lastFlush = 0

local function set(name, value)
  if sent[name] ~= value then sent[name] = value; SKIN:Bang('!SetVariable', name, value) end
end

local function str(m) return SKIN:GetMeasure(m):GetStringValue() end

-- Records split by \30, fields by \31; keeps those with at least `fields` fields.
local function records(s, fields)
  local out = {}
  for rec in (s .. '\30'):gmatch('([^\30]*)\30') do
    local f = {}
    for v in (rec .. '\31'):gmatch('([^\31]*)\31') do f[#f + 1] = v end
    if #f >= fields then out[#out + 1] = f end
  end
  return out
end

local function act(args)
  SKIN:Bang('["' .. SKIN:GetVariable('@') .. 'PulseTemps\\PulseAct.exe" ' .. args .. ']')
end

local function openToDo() SKIN:Bang('["shell:AppsFolder\\Microsoft.Todos_8wekyb3d8bbwe!App"]') end

local function maxPos() return math.max(0, #items - VISIBLE) end

-- "Today", "Tomorrow", a weekday within the week, else "12 Nov"; and its colour.
local function due(d)
  local y, m, dd = d:match('^(%d+)-(%d+)-(%d+)$')
  if not y then return nil end
  local t = os.time { year = y, month = m, day = dd, hour = 12 }
  local now = os.date('*t')
  local days = math.floor((t - os.time { year = now.year, month = now.month, day = now.day, hour = 12 }) / 86400 + 0.5)
  local text = days == 0 and 'Today' or days == 1 and 'Tomorrow' or (days > 1 and days < 7) and os.date('%a', t)
    or (tonumber(os.date('%d', t)) .. os.date(' %b', t))
  return text, days < 0 and RED or days == 0 and BLUE or MUTED
end

local function ago(secs)
  if secs < 3600 then return math.floor(secs / 60) .. 'm' end
  if secs < 86400 then return math.floor(secs / 3600) .. 'h' end
  return math.floor(secs / 86400) .. 'd'
end

-- The list being shown: the remembered one if it still exists, else the default list.
local function current()
  local id = SKIN:GetVariable('ListId')
  for _, l in ipairs(lists) do if l[1] == id then return l end end
  for _, l in ipairs(lists) do if l[4] == '1' then return l end end
  return lists[1]
end

-- Fills the row slots from the items for the current scroll offset, positions them, and sets the
-- scrollbar. Slot k shows item floor(pos) + k; the fraction of pos shifts them all up.
local function render()
  local base = math.floor(pos)
  local frac = pos - base
  for k = 1, SLOTS do
    local idx, it = base + k, items[base + k]
    set('Y' .. k, string.format('%.1f', (TOP + (k - 1 - frac) * PITCH) * S))
    if it then
      local kind = it[7]
      local done = kind == 'done' or (it[5] and ticked[it[5]])
      local changed = sent['R' .. k] ~= it[2]
      set('R' .. k, it[2])
      if changed then SKIN:Bang('!UpdateMeter', 'R' .. k) end
      local rw = it[2] == '' and 0 or SKIN:GetMeter('R' .. k):GetW()
      set('T' .. k, it[1])
      set('TW' .. k, string.format('%.1f', TITLE_W * S - (rw > 0 and rw + 6 * S or 0)))
      set('RC' .. k, it[3])
      set('CF' .. k, done and BLUE or it[4])
      set('MA' .. k, done and 255 or 0)            -- the check mark
      set('TA' .. k, kind == 'head' and 150 or done and 110 or 255)   -- a ticked title dims
      -- and a line strikes through it, left to right (Frame keeps drawing until it's across)
      local sw = 0
      if done then
        if not widths[it[1]] then
          SKIN:Bang('!SetOption', 'Measurer', 'Text', it[1]); SKIN:Bang('!UpdateMeter', 'Measurer')
          widths[it[1]] = SKIN:GetMeter('Measurer'):GetW()
        end
        local x = kind == 'done' and 1 or math.min(1, (os.clock() - done) / STRIKE)
        sw = math.min(widths[it[1]], tonumber(sent['TW' .. k]) or 0) * (1 - (1 - x) ^ 3)
      end
      set('SW' .. k, string.format('%.1f', sw))
      set('A' .. k, kind == 'head' and 0 or 255)   -- the 'completed' row has no circle (nor hover)
      set('LA' .. k, idx > 1 and 18 or 0)          -- hairline above every row but the first
      -- the bin (shown on hover): only for tasks the app knows (an id), red while armed
      set('DO' .. k, (it[5] and (kind == 'done' or not done)) and 1 or 0)
      set('DC' .. k, (it[5] and it[5] == armed and os.clock() - armedAt < ARM) and RED or '237,238,240')
    else
      set('T' .. k, ''); set('R' .. k, ''); set('A' .. k, 0); set('TA' .. k, 0); set('MA' .. k, 0); set('LA' .. k, 0); set('SW' .. k, '0'); set('DO' .. k, 0)
    end
  end
  local n = #items
  if n > VISIBLE then
    local h = math.max(BAR_H * VISIBLE / n, 12)
    set('BarA', 90)
    set('BarH', string.format('%.1f', h * S))
    set('BarY', string.format('%.1f', (BAR_TOP + (BAR_H - h) * pos / maxPos()) * S))
  else
    set('BarA', 0)
  end
end

-- The dropdown: DROP_ROWS rows from dropOff, the shown list checked, its height fitted to the lists.
local function renderDrop()
  local cur = current()
  for j = 1, DROP_ROWS do
    local l = lists[dropOff + j]
    set('PN' .. j, l and l[2] or ''); set('PC' .. j, l and l[3] or '')
    set('PM' .. j, (l and cur and l[1] == cur[1]) and 255 or 0)
  end
  set('DropH', string.format('%.1f', (12 + math.min(#lists, DROP_ROWS) * DROP_PITCH) * S))
end

-- Sizes the count badge to the count and "pending" (right-aligned), then the list pill: centred in the space left between
-- "To Do" and the badge, with long list names shortened to fit.
local function header()
  SKIN:Bang('!UpdateMeter', 'BigText'); SKIN:Bang('!UpdateMeter', 'BigWord'); SKIN:Bang('!UpdateMeter', 'Head')
  local nw, ww, hw = SKIN:GetMeter('BigText'):GetW(), SKIN:GetMeter('BigWord'):GetW(), SKIN:GetMeter('Head'):GetW()
  local gap = 3 * S                                   -- between the count and "pending"
  local w = nw + gap + ww + 20 * S
  set('BadgeW', string.format('%.1f', w)); set('BadgeX', string.format('%.1f', 240 * S - w))
  set('NumX', string.format('%.1f', 240 * S - w + 10 * S))
  set('WordX', string.format('%.1f', 240 * S - w + 10 * S + nw + gap))
  local left, right = 33 * S + hw, 240 * S - w
  local c = (left + right) / 2
  set('LabelMax', string.format('%.1f', math.max(30 * S, right - left - 40 * S)))
  set('LabelX', string.format('%.1f', c))
  SKIN:Bang('!UpdateMeter', 'Label')
  local pw = SKIN:GetMeter('Label'):GetW() + 24 * S
  set('PillW', string.format('%.1f', pw)); set('PillX', string.format('%.1f', c - pw / 2))
end
-- Builds the items (the current list's tasks, or the lists while picking) and the left side.
-- Tasks ticked here more than TICK_SHOW ago are left out (the helper drops them too).
local function fill()
  local list = current()
  local now = os.clock()
  items = {}
  -- deleted here, or still queued for the app to close (ToDoDeleting, so they stay gone after a refresh)
  local gone = {}
  for id in pairs(deleting) do gone[id] = true end
  for id in (str('Deleting') .. '\30'):gmatch('([^\30]+)\30') do if id ~= '0' then gone[id] = true end end
  if list then
    -- tasks added here first (newest on top), until they show up in the app's data (their local_id ends
    -- in the guid); those still queued for the app to close come from ToDoAdding, so they survive a refresh
    local tasks, seen, extra = records(str('Tasks'), 4), {}, {}
    for _, t in ipairs(tasks) do if t[5] then seen[t[5]:sub(-32)] = true end end
    for g in pairs(added) do if seen[g] then added[g] = nil end end
    for _, a in ipairs(records(str('Adding'), 3)) do
      if not seen[a[3]] and not added[a[3]] and a[1] == list[1] then extra[#extra + 1] = a[2] end
    end
    for _, a in pairs(added) do if a[1] == list[1] then table.insert(extra, 1, a[2]) end end
    -- reopened tasks first (newest first): from here, or still queued for the app (ToDoReopening, titles
    -- from the completed data), until the open data has them back
    local reopenQueued, placed, back = {}, {}, {}
    for id in (str('Reopening') .. '\30'):gmatch('([^\30]+)\30') do if id ~= '0' then reopenQueued[id] = true end end
    for id, r in pairs(reopened) do if r[3] == list[1] then back[#back + 1] = { id, r[1], r[2] } end end
    for _, d in ipairs(records(str('Done'), 3)) do
      if reopenQueued[d[3]] and not reopened[d[3]] and d[2] == list[1] then back[#back + 1] = { d[3], 0, d[1] } end
    end
    table.sort(back, function(a, b) return a[2] > b[2] end)
    local byId = {}
    for _, t in ipairs(tasks) do if t[5] then byId[t[5]] = t end end
    for _, b in ipairs(back) do
      if not gone[b[1]] and not ticked[b[1]] then
        local t = byId[b[1]]
        items[#items + 1] = { t and t[1] or b[3], '', MUTED, '0,0,0,0', b[1], t and t[6] == '1' }
        placed[b[1]] = true
      end
    end
    for _, title in ipairs(extra) do items[#items + 1] = { title, '', MUTED, '0,0,0,0' } end
    for _, t in ipairs(tasks) do
      local when = t[5] and ticked[t[5]]
      if t[2] == list[1] and not (when and now - when > TICK_SHOW) and not gone[t[5]] and not placed[t[5]] then
        local text, color = due(t[3])
        items[#items + 1] = { t[1], (t[4] == '1' and '[\\x2605] ' or '') .. (text or ''), color or MUTED, '0,0,0,0', t[5], t[6] == '1' }
      end
    end
    -- checked off: ticked here (newest first), then the app's own, without repeats or deleted ones
    local done, have = {}, {}
    local mine = {}
    for id, when in pairs(ticked) do
      local info = tickedInfo[id]
      if info and info[2] == list[1] and now - when > TICK_SHOW then mine[#mine + 1] = { id, when, info[1] } end
    end
    table.sort(mine, function(a, b) return a[2] > b[2] end)
    for _, m in ipairs(mine) do if not gone[m[1]] then done[#done + 1] = { m[3], m[1] }; have[m[1]] = true end end
    for _, d in ipairs(records(str('Done'), 3)) do
      if d[2] == list[1] and not have[d[3]] and not gone[d[3]] and not reopened[d[3]] and not reopenQueued[d[3]] then done[#done + 1] = { d[1], d[3] }; have[d[3]] = true end
    end
    if #done > 0 then
      items[#items + 1] = { #done .. ' completed', '', MUTED, '0,0,0,0', nil, false, 'head' }
      for _, d in ipairs(done) do items[#items + 1] = { d[1], '', MUTED, BLUE, d[2], false, 'done' } end
    end
  end

  local synced = tonumber(str('Synced')) or 0
  local age = synced > 0 and os.time() - synced or 0
  local pending = 0
  -- (a missing registry value reads as '0', so only real ids count)
  for id in (str('Pending') .. '\30'):gmatch('([^\30]+)\30') do if id ~= '0' then pending = pending + 1 end end
  pending = pending + #records(str('Adding'), 3)
  for id in (str('Deleting') .. '\30'):gmatch('([^\30]+)\30') do if id ~= '0' then pending = pending + 1 end end
  for id in (str('Reopening') .. '\30'):gmatch('([^\30]+)\30') do if id ~= '0' then pending = pending + 1 end end
  local open = 0
  for _, it in ipairs(items) do if not it[7] and not (it[5] and ticked[it[5]]) then open = open + 1 end end
  set('Title', (list and list[2] or 'To Do') .. (picking and '  [\\x25B4]' or '  [\\x25BE]'))
  set('Big', tostring(open))
  set('Sub', pending > 0 and (pending .. ' to save') or age > 86400 and (ago(age) .. ' ago') or '')
  header()
  return pending
end

local function easeOut(x) return 1 - (1 - x) ^ 3 end

local function glideTo(p)
  p = math.max(0, math.min(maxPos(), p))
  if p == target and (sliding or pos == p) then return end
  from, target, start, sliding = pos, p, os.clock(), true
  SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 1')
  SKIN:Bang('!CommandMeasure', 'Anim', 'Execute 1')
end

local function jumpTop()
  SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 1')
  pos, target, sliding = 0, 0, false
end

local function redraw()
  SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
end

-- Mouse wheel: one row per notch; notches during a glide add to where it's heading. Ignored for a
-- second after loading (a reload with the cursor over the card sometimes receives a stray scroll).
function Scroll(n)
  if os.clock() - loaded < 1 then return end
  if picking then
    dropOff = math.max(0, math.min(#lists - DROP_ROWS, dropOff + n))
    renderDrop(); redraw()
    return
  end
  glideTo(target + n)
end

-- a strike line still crossing a ticked title
local function striking()
  for _, when in pairs(ticked) do if os.clock() - when < STRIKE then return true end end
  return false
end

function Frame()
  local strike = striking()
  if not sliding and not strike then SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 1'); render(); redraw(); return end
  if sliding then
    local t = math.min(1, (os.clock() - start) / DURATION)
    pos = from + (target - from) * easeOut(t)
    if t == 1 then pos = target; sliding = false end
  end
  render()
  redraw()
end

-- The list pill: open or close the dropdown (opened scrolled so the shown list is in view).
function Pick()
  picking = not picking
  if picking then
    local cur, at = current(), 1
    for i, l in ipairs(lists) do if cur and l[1] == cur[1] then at = i end end
    dropOff = math.max(0, math.min(#lists - DROP_ROWS, at - DROP_ROWS))
    renderDrop()
  end
  SKIN:Bang(picking and '!ShowMeterGroup' or '!HideMeterGroup', 'Drop')
  fill(); render(); redraw()
end

-- Dropdown row j: show that list (and remember it).
function Choose(j)
  local l = lists[dropOff + j]
  if not l then return end
  SKIN:Bang('!SetVariable', 'ListId', l[1])
  SKIN:Bang('!WriteKeyValue', 'Variables', 'ListId', l[1])
  jumpTop()
  Pick()
end

-- The card lost focus (a click anywhere else): close the picker.
function Close()
  if picking then Pick() end
end

-- Row click (slot k): open To Do.
function Click(k)
  if items[math.floor(pos) + k] then openToDo() end   -- slot k shows item floor(pos) + k (see render)
end

-- Bin click (slot k): the first click arms it, a second within ARM seconds deletes the task.
function Delete(k)
  local it = items[math.floor(pos) + k]
  if not it or not it[5] then return end
  if armed == it[5] and os.clock() - armedAt < ARM then
    armed = nil
    deleting[it[5]] = os.clock()
    act('todo-delete ' .. it[5])
    fill()
    if target > maxPos() then pos, target = maxPos(), maxPos() end
  else
    armed, armedAt = it[5], os.clock()
  end
  render(); redraw()
end

-- A checked-off task's circle: reopen it, back at the top of the list (the list glides up to show it).
function Reopen(it)
  local id = it[5]
  ticked[id], tickedInfo[id] = nil, nil
  reopened[id] = { os.clock(), it[1], (current() or {})[1] }
  act('todo-undone ' .. id)
  fill(); render(); redraw()
  glideTo(0)
end

-- Circle click (slot k): tick the task off. Repeating tasks (and data without task ids, from an
-- older helper) open To Do instead.
function Tick(k)
  local it = items[math.floor(pos) + k]
  if not it or it[7] == 'head' then return end
  if it[7] == 'done' then return Reopen(it) end
  if not it[5] or it[6] then return openToDo() end
  if ticked[it[5]] then return end
  ticked[it[5]] = os.clock()
  tickedInfo[it[5]] = { it[1], (current() or {})[1] }
  reopened[it[5]] = nil
  act('todo-done ' .. it[5])
  fill(); render(); redraw()
  if not sliding then SKIN:Bang('!CommandMeasure', 'Anim', 'Execute 1') end
end

-- The add box (InputText, Enter): adds the typed task to the list shown. The title goes to PulseAct as
-- hex UTF-8, so quotes, brackets or emoji can't break the command line; the guid ties it to its row.
function Add()
  local title = SKIN:GetVariable('NewTask') or ''
  title = title:gsub('^%s+', ''):gsub('%s+$', '')
  SKIN:Bang('!SetVariable', 'NewTask', '')
  local list = current()
  if title == '' or not list then return end
  Close()
  local g = ''
  for _ = 1, 32 do g = g .. string.format('%x', math.random(0, 15)) end
  added[g] = { list[1], title }
  act('todo-add "' .. list[1] .. '" ' .. g .. ' ' .. title:gsub('.', function(c) return string.format('%02x', c:byte()) end))
  jumpTop(); fill(); render(); redraw()
end

-- Every click on the card comes here (the card was stacked once; clicks now act straight away).
function Tap(kind, arg)
  firstTap = { kind, arg }
  Resolve()
end

function Resolve()
  local t = firstTap
  taps, firstTap = 0, nil
  if not t then return end
  -- while the dropdown is open, a click anywhere but the pill or a list just closes it
  if picking and t[1] ~= 'pick' and t[1] ~= 'list' then return Close() end
  if t[1] == 'pick' then Pick() elseif t[1] == 'list' then Choose(t[2]) elseif t[1] == 'row' then Click(t[2])
  elseif t[1] == 'tick' then Tick(t[2]) elseif t[1] == 'del' then Delete(t[2]) end
end

function Initialize()
  S = tonumber(SKIN:GetVariable('S'))
  loaded = os.clock()
  math.randomseed(os.time() + math.floor(os.clock() * 1000))

end

function Update()
  lists = records(str('Lists'), 4)
  local stamp = str('Synced')
  if stamp ~= lastSynced then lastSynced = stamp; act('todo-completed') end
  local pending = fill()
  -- ticks waiting for To Do to close: try to save them every 5 s
  if pending > 0 and os.clock() - lastFlush > 5 then lastFlush = os.clock(); act('todo-flush') end
  if target > maxPos() then glideTo(maxPos()) end
  render()
  return #items
end
