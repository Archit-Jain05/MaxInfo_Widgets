-- The stack card (Pulse\Stack): AI limits and GitHub as two pages of ONE window, so switching never
-- changes the window under the cursor (two separate windows lost the mouse on every switch, and the
-- wheel stopped reaching the card until the mouse moved). Each page's meters sit in a container
-- (PageA, PageB) that this script moves and fades.
--   * scroll: the page slides up and out while the other slides up in (down = next, up = previous).
--     One scroll GESTURE is one switch: a touchpad flick sends dozens of tiny wheel events plus its
--     momentum, and Rainmeter doesn't say how far each one scrolls, so events with no pause of GAP
--     between them are one gesture. A gesture still going at full speed (events faster than BUSY)
--     switches again every REPEAT seconds; a flick's slowing momentum tail doesn't. Switches asked
--     for mid-slide are queued (at most MAX_PENDING) and played one after another, faster.
--   * double-click on the GitHub page runs its action (opens your profile)
--   * every AutoScroll seconds (0 = off), paused while the cursor is over the card
-- The page showing is remembered in the skin (Page variable).

local PAGES = { 'PageA', 'PageB' }
local SLOW, FAST, MAX_PENDING = 0.32, 0.2, 4
local GAP, REPEAT, BUSY = 0.2, 1.0, 0.06

local H, page, auto, double
local sliding, from, to, dir, start, duration = false, 1, 1, 1, 0, SLOW
local pending = 0
local lastWheel, lastStep = -1e9, -1e9
local taps = 0
local hovered, lastSwitch = false, 0

local function setPage(i, y, a)
  SKIN:Bang('!SetVariable', PAGES[i] .. 'Y', string.format('%.1f', y))
  SKIN:Bang('!SetVariable', PAGES[i] .. 'A', math.floor(a + 0.5))
  SKIN:Bang('!UpdateMeter', PAGES[i])
end

local function ease(x) return x < 0.5 and 4 * x ^ 3 or 1 - (-2 * x + 2) ^ 3 / 2 end

function Initialize()
  local S, unit, gap = tonumber(SKIN:GetVariable('S')), tonumber(SKIN:GetVariable('Unit')), tonumber(SKIN:GetVariable('Gap'))
  H = (2 * unit + gap) * S
  page = math.max(1, math.min(#PAGES, tonumber(SKIN:GetVariable('Page')) or 1))
  auto = SELF:GetNumberOption('AutoScroll', 0)
  double = SELF:GetOption('DoubleAction', '')
  lastSwitch = os.clock()
  for i = 1, #PAGES do setPage(i, 0, i == page and 255 or 0) end
  SKIN:Bang('!Redraw')
end

-- Slides to the page n steps away (1 next, -1 previous).
local function switch(n)
  lastSwitch = os.clock()
  from, dir = page, n
  to = (page - 1 + n) % #PAGES + 1
  page = to
  duration = pending ~= 0 and FAST or SLOW
  start, sliding = os.clock(), true
  SKIN:Bang('!SetVariable', 'Page', page)
  SKIN:Bang('!WriteKeyValue', 'Variables', 'Page', page)
  SKIN:Bang('!CommandMeasure', 'PagerTimer', 'Execute 1')
end

function Frame()
  if not sliding then return end
  local t = math.min(1, (os.clock() - start) / duration)
  local e = ease(t)
  setPage(from, -dir * H * e, 255 * (1 - e))
  setPage(to, dir * H * (1 - e), 255 * e)
  SKIN:Bang('!Redraw')
  if t == 1 then
    sliding = false
    setPage(from, 0, 0)
    SKIN:Bang('!CommandMeasure', 'PagerTimer', 'Stop 1')
    -- a timer can't restart itself from inside its own action: the next queued step runs from list 2
    if pending ~= 0 then SKIN:Bang('!CommandMeasure', 'PagerTimer', 'Execute 2') end
  end
end

function RunQueued()
  if sliding or pending == 0 then return end
  local step = pending > 0 and 1 or -1
  pending = pending - step
  switch(step)
end

function Scroll(n)
  if taps > 0 then return end
  local now = os.clock()
  local gap = now - lastWheel
  local step = gap >= GAP or (now - lastStep >= REPEAT and gap < BUSY)
  lastWheel = now
  if not step then return end
  lastStep = now
  if sliding then pending = math.max(-MAX_PENDING, math.min(MAX_PENDING, pending + n)) else switch(n) end
end

function Tap()
  if sliding then return end
  taps = taps + 1
  SKIN:Bang('!CommandMeasure', 'PagerTimer', 'Stop 3')
  SKIN:Bang('!CommandMeasure', 'PagerTimer', 'Execute 3')
end

function Resolve()
  if taps == 2 and double ~= '' and PAGES[page] == 'PageB' then SKIN:Bang(double) end
  taps = 0
end

function Hover(on)
  hovered = on == 1
  if not hovered then lastSwitch = math.max(lastSwitch, os.clock() - auto + 2) end
end

function Update()
  if auto > 0 and not hovered and not sliding and os.clock() - lastSwitch >= auto then switch(1) end
  return page
end
