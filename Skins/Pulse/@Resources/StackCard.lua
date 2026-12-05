-- For a stacked card (AI limits, GitHub). Ways to switch to the other card in its stack (Stacks.lua):
--   * scroll over the card: this card's contents slide up and out while the next card's slide up
--     into the same frame (down = next, up = previous), on the StackTimer's list 2. One scroll
--     gesture is one step: a touchpad flick sends dozens of tiny wheel events (plus its momentum), and
--     Rainmeter doesn't say how far each one scrolls, so events with no pause of GAP seconds between
--     them count as one gesture. A gesture that keeps going (continuous scrolling, events still coming
--     faster than BUSY) steps again every REPEAT seconds; a flick's slowing momentum tail doesn't. Steps that arrive mid-slide are added up (at most MAX_PENDING) and played one
--     after another, faster while some are waiting, on whichever card is showing by then.
--   * triple-click: clicks wait 0.4 s (StackTimer list 1) for more; three switch with a fade, two run
--     the card's DoubleAction (e.g. GitHub opens your profile), one does nothing
--   * automatically every AutoScroll seconds (0 = off), paused while the cursor is over the card and
--     restarted by any switch
-- The card's meters sit in a [Slide] container (moved and faded as a whole); the background [Bg]
-- stays put and is hidden on the incoming card until it lands, so the glass never doubles up.
-- Options: Stack (default A), DoubleAction (a bang, optional), AutoScroll (seconds, default 0).

local Stacks, stack, double
local taps = 0
local SLOW, FAST, MAX_PENDING = 0.32, 0.2, 4   -- slide time alone / with more steps waiting; step backlog cap
local HIDE_AT = 0.7                        -- the outgoing card hides this far into its slide (it has faded out)
local H                                    -- card height in px
local sliding, mode, dir, start, duration = false, nil, 1, 0, SLOW
local pending = 0                          -- wheel steps waiting for the current slide to land (+ down, - up)
local GAP, REPEAT, BUSY = 0.2, 1.0, 0.06   -- a pause this long ends a gesture; a continuing one steps this often,
                                           -- but only while events still come this fast (a momentum tail slows down)
local lastWheel, lastStep = -1e9, -1e9     -- last wheel event and last step, shared by both cards (Sync)
local auto, hovered, lastSwitch = 0, false, 0   -- auto-scroll interval (s), cursor over the card, last switch

function Initialize()
  Stacks = dofile(SKIN:GetVariable('@') .. 'Stacks.lua')
  stack = SELF:GetOption('Stack', 'A')
  double = SELF:GetOption('DoubleAction', '')
  auto = SELF:GetNumberOption('AutoScroll', 0)
  lastSwitch = os.clock()
  local S, unit, gap = tonumber(SKIN:GetVariable('S')), tonumber(SKIN:GetVariable('Unit')), tonumber(SKIN:GetVariable('Gap'))
  H = (2 * unit + gap) * S
end

local function ease(x) return x < 0.5 and 4 * x ^ 3 or 1 - (-2 * x + 2) ^ 3 / 2 end

local function setSlide(y, a)
  SKIN:Bang('!SetVariable', 'SlideY', string.format('%.1f', y))
  SKIN:Bang('!SetVariable', 'SlideA', math.floor(a + 0.5))
  SKIN:Bang('!UpdateMeter', 'Slide')
  SKIN:Bang('!Redraw')
end

local function addPending(n) pending = math.max(-MAX_PENDING, math.min(MAX_PENDING, pending + n)) end

-- Slides the neighbour in (n = 1 next, -1 previous): from the wheel, a waiting step or auto-scroll.
function switch(n)
  lastSwitch = os.clock()
  duration = pending ~= 0 and FAST or SLOW
  local partner = Stacks.neighbor(stack, n)
  SKIN:Bang('!Move', SKIN:GetX(), SKIN:GetY(), partner)
  SKIN:Bang('!CommandMeasure', 'StackTap', string.format('SlideIn(%d, %.2f, %d)', n, duration, pending), partner)
  pending = 0                              -- the waiting steps travel with the slide to the next card
  Stacks.remember(stack, partner)
  mode, dir, start, sliding = 'out', n, os.clock(), true
  SKIN:Bang('!CommandMeasure', 'StackTimer', 'Execute 2')
end

-- Mouse wheel over the card (n = 1 down/next, -1 up/previous): a step when a new gesture starts, or
-- every REPEAT seconds while one keeps going at full speed (not while a flick's momentum coasts out).
function Scroll(n)
  if taps > 0 then return end
  local now = os.clock()
  local gap = now - lastWheel
  local step = gap >= GAP or (now - lastStep >= REPEAT and gap < BUSY)
  lastWheel = now
  if step then lastStep = now end
  -- mid-slide the wheel goes to whichever card is on top, so both keep the same gesture timing
  SKIN:Bang('!CommandMeasure', 'StackTap', string.format('Sync(%.4f, %.4f)', lastWheel, lastStep), Stacks.neighbor(stack, 1))
  if not step then return end
  if sliding then addPending(n) else switch(n) end
end

function Sync(wheel, stepped)
  lastWheel, lastStep = math.max(lastWheel, wheel), math.max(lastStep, stepped)
end

-- Called on the incoming card: start below (or above) the frame, background hidden, and slide in.
-- It carries the steps still waiting, to play once it lands.
function SlideIn(n, d, carried)
  lastSwitch, duration, pending = os.clock(), d or SLOW, carried or 0
  SKIN:Bang('!HideMeter', 'Bg')
  setSlide(n * H, 0)
  SKIN:Bang('!Show')
  mode, dir, start, sliding = 'in', n, os.clock(), true
  SKIN:Bang('!CommandMeasure', 'StackTimer', 'Execute 2')
end

-- From the other card: steps it received while sliding out belong to the card now showing.
function Queue(n)
  addPending(n)
  if not sliding then SKIN:Bang('!CommandMeasure', 'StackTimer', 'Execute 3') end
end

-- The next waiting step (from the StackTimer's list 3: a timer can't restart itself from inside its
-- own action, so Frame hands over to list 3 instead of calling switch directly).
function RunQueued()
  if sliding or pending == 0 then return end
  local step = pending > 0 and 1 or -1
  pending = pending - step
  switch(step)
end

function Frame()
  if not sliding then return end
  local t = math.min(1, (os.clock() - start) / duration)
  local e = ease(t)
  if mode == 'out' then setSlide(-dir * H * e, 255 * (1 - e)) else setSlide(dir * H * (1 - e), 255 * e) end
  if mode == 'out' and t >= HIDE_AT then
    -- Gone already (faded out): hide now rather than at the end. The wheel keeps going to the window
    -- the cursor last moved over, so the incoming card won't get it until the cursor moves: nudge it
    -- 1 px and back (PulseAct nudge, if the cursor is over the card). Starting it here, before the
    -- incoming card lands, leaves time for the nudge to take effect, so no scroll gets lost.
    sliding = false
    SKIN:Bang('!CommandMeasure', 'StackTimer', 'Stop 2')
    SKIN:Bang('!Hide'); setSlide(0, 255)
    SKIN:Bang(string.format('["%sPulseTemps\\PulseAct.exe" nudge %d %d %d %d]', SKIN:GetVariable('@'), SKIN:GetX(), SKIN:GetY(), SKIN:GetW(), SKIN:GetH()))
    if pending ~= 0 then
      SKIN:Bang('!CommandMeasure', 'StackTap', 'Queue(' .. pending .. ')', Stacks.neighbor(stack, dir))
      pending = 0
    end
  elseif mode == 'in' and t == 1 then
    sliding = false
    SKIN:Bang('!CommandMeasure', 'StackTimer', 'Stop 2')
    SKIN:Bang('!ShowMeter', 'Bg'); SKIN:Bang('!Redraw')
    if pending ~= 0 then SKIN:Bang('!CommandMeasure', 'StackTimer', 'Execute 3') end
  end
end

function Tap()
  if sliding then return end
  taps = taps + 1
  SKIN:Bang('!CommandMeasure', 'StackTimer', 'Stop 1')
  if taps >= 3 then taps = 0; Stacks.next(stack); return end
  SKIN:Bang('!CommandMeasure', 'StackTimer', 'Execute 1')
end

function Resolve()
  if taps == 2 and double ~= '' then SKIN:Bang(double) end
  taps = 0
end

-- (hiding waits for the first update: Rainmeter shows the window after Initialize, undoing a hide there)
local checked = false
function Update()
  if not checked then checked = true; Stacks.hideIfNotShown(stack) end
  -- auto-scroll: only the card that's showing, never under the cursor or mid-slide
  if auto > 0 and not hovered and not sliding and SKIN:GetVariable('Stack' .. stack) == SKIN:GetVariable('CURRENTCONFIG')
      and os.clock() - lastSwitch >= auto then
    switch(1)
  end
  return 0
end

function Hover(on) hovered = on == 1; if not hovered then lastSwitch = math.max(lastSwitch, os.clock() - auto + 2) end end
