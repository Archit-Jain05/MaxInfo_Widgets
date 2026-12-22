-- Media card (2x2): a turntable, laid out like Archit's reference. The album cover is a picture disc
-- that spins at RPM while something plays (it spins up and coasts down like a real platter), with a
-- thin white progress ring and dot around the record. The tonearm runs down the right side and
-- swings onto the record while playing (creeping inward with the song); beside it a small round copy
-- of the disc. The track and artist sit under the record. Play/pause bottom-left, rewind/fast-forward (previous/next)
-- bottom-right. Track info and controls come from the WindowsNowPlaying plugin (Windows' media
-- controls). The disc image is made by PulseAct ("disc"): Rainmeter's Rotator can't scale, so the
-- cover is cropped to a circle at exactly the disc's pixel size.
-- Animation runs on the Anim ActionTimer (~30 fps) only while the disc or arm is moving.
-- Stacked with the calendar (stack B): it appears in the calendar's spot while music plays.
-- This file is saved as UTF-16 so Rainmeter hands Lua UTF-8: titles keep any script.

local RPM = 16                            -- slower than a real 33 1/3: calmer on a small card
local SPIN_UP, SPIN_DOWN = 0.9, 1.8       -- seconds to reach full speed / to stop
-- tonearm angles: parked, song start (stylus on the outer groove), song end (near the label); the arm
-- pivots at (215,52) with the stylus ~178 px down, so 33 degrees lands ~80 px from the centre, 44 ~60 px
local ARM_REST, ARM_START, ARM_END = 0, 33, 44
local ARM_TIME = 0.8                      -- seconds for the arm to swing on or off
local COVER_DELAYS = { 1.5, 4 }           -- re-make the disc this long after a track change (the plugin saves covers late)
local CX, CY, RING = 107, 122, 89         -- record centre and progress ring radius (logical px, as in Media.ini)

local S, D                                -- scale, disc size in px
local angle, speed = 0, 0                 -- disc angle (degrees), speed (0..1 of RPM)
local arm, last = ARM_REST, 0
local running = false
local track, renders, discN, waiting = nil, {}, 0, nil
local prog, progRead, progAt, songLen = 0, 0, 0, 0   -- shown progress (0..1), last reading, when, song length (s)

-- Stack B: this card and the calendar share a spot (the calendar is 2x2 or 2x1, see its variants). The
-- turntable shows only while something plays: it takes over as soon as playback starts, from the
-- calendar's top-left, and hands back GRACE seconds after it stops or pauses (just enough to ride over
-- a track change).
local CALENDAR, GRACE = 'Calendar', 3   -- (names in this copy's folder: Here, from Theme.inc)
local PHOTOS = { 'ScreenTime' }   -- the card under the calendar (screen time since 2026-12-06): the turntable reaches down over it
local function photos(bang) for _, p in ipairs(PHOTOS) do SKIN:Bang(bang, SKIN:GetVariable('Here', 'Pulse\\') .. p) end end
-- A player can close without telling Windows it stopped, leaving a session that says "playing" forever
-- with its position frozen. Real playback moves the position every second, so "playing" with a frozen
-- position for STALE seconds counts as stopped.
local STALE = 5
local rawProg, rawAt, stale = nil, 0, false
-- A session with no length (a web page's video, a live stream) has no position to watch, and a closed
-- tab can leave one stuck at "playing" too. There, "playing" counts only while sound comes out: the
-- Level measure (AudioLevel) is switched on just for that case and silence for STALE seconds = stopped.
local QUIET = 0.001
local levelOn, soundAt = false, 0
local onStage, lastPlayed = nil, -1e9   -- nil until the first Update decides

-- The calendar's window position, from Rainmeter's settings file.
local function calendarSpot()
  local f = io.open(SKIN:GetVariable('SETTINGSPATH') .. 'Rainmeter.ini', 'r')
  if not f then return nil end
  local text = f:read('*a'); f:close()
  text = text:gsub('%z', '')   -- Rainmeter.ini is UTF-16: drop the zero bytes to read it as text
  local section = text:match('%[' .. (SKIN:GetVariable('Here', 'Pulse\\') .. CALENDAR):gsub('%p', '%%%0') .. '%]([^%[]*)')
  if not section then return nil end
  return tonumber(section:match('WindowX=(%-?%d+)')), tonumber(section:match('WindowY=(%-?%d+)'))
end

local function showDeck()
  local x, y = calendarSpot()
  if x and y then SKIN:Bang('!Move', x, y) end   -- on the calendar's top-left (the small calendar is 2x1: it extends below)
  SKIN:Bang('!ShowFade'); SKIN:Bang('!HideFade', SKIN:GetVariable('Here', 'Pulse\\') .. CALENDAR); photos('!HideFade')
  onStage = true
end

local function showCalendar()
  SKIN:Bang('!ShowFade', SKIN:GetVariable('Here', 'Pulse\\') .. CALENDAR); photos('!ShowFade'); SKIN:Bang('!HideFade')
  onStage = false
end
local sent = {}

local function set(name, value)
  if sent[name] ~= value then sent[name] = value; SKIN:Bang('!SetVariable', name, value) end
end

local function str(m) return SKIN:GetMeasure(m):GetStringValue() end
local function num(m) return SKIN:GetMeasure(m):GetValue() end

local function exists(path)
  local f = io.open(path, 'rb')
  if f then f:close() return true end
  return false
end

local function playing() return num('State') == 1 and not stale end
local function progress() return math.max(0, math.min(100, num('Progress'))) / 100 end

local function armTarget()
  if not playing() then return ARM_REST end
  return ARM_START + (ARM_END - ARM_START) * prog
end

-- "3:46" or "1:02:03" to seconds
local function seconds(s)
  local t = 0
  for part in s:gmatch('%d+') do t = t * 60 + tonumber(part) end
  return t
end

-- Point on the progress ring at a fraction of a turn, clockwise from 12 o'clock, in px.
local function ringPoint(f)
  local a = math.rad(f * 360)
  return (CX + RING * math.sin(a)) * S, (CY - RING * math.cos(a)) * S
end

-- The progress arc as a path, drawn in two halves (one arc of ~360 degrees would draw nothing).
local function progressArc(p)
  p = math.max(p, 0.002)
  local x0, y0 = ringPoint(0)
  local xm, ym = ringPoint(p / 2)
  local x1, y1 = ringPoint(p)
  local r = RING * S
  return string.format('%.1f,%.1f | ArcTo %.1f,%.1f,%.1f,%.1f,0,0,0 | ArcTo %.1f,%.1f,%.1f,%.1f,0,0,0', x0, y0, xm, ym, r, r, x1, y1, r, r), x1, y1
end

-- Asks PulseAct for a disc image of the current cover (or a plain record) in a fresh file name, so
-- Rainmeter's image cache can't show the old one; it's swapped in once the file exists.
local function makeDisc(cover)
  discN = discN % 3 + 1
  local out = SKIN:GetVariable('CURRENTPATH') .. 'disc' .. discN .. '.png'
  os.remove(out)
  SKIN:Bang('["' .. SKIN:GetVariable('@') .. 'PulseTemps\\PulseAct.exe" disc "' .. (cover ~= '' and cover or '-') .. '" "' .. out .. '" ' .. D .. ']')
  waiting = out
end

-- The progress ring and its dot, at the shown progress.
local function drawRing()
  local path, dx, dy = progressArc(prog)
  set('ProgPath', path); set('DotX', string.format('%.1f', dx)); set('DotY', string.format('%.1f', dy))
end

-- The plugin reports progress about once a second; between readings it's projected from the song's
-- length, and each reading eases it back on course (a seek or new track jumps straight there).
local function advanceProgress(now)
  local est = progRead
  if playing() and songLen > 0 then est = math.min(1, progRead + (now - progAt) / songLen) end
  if math.abs(est - prog) > 0.03 then prog = est else prog = prog + (est - prog) * 0.3 end
end

local function draw()
  set('SpinT', string.format('%.4f', (angle % 360) / 360))
  drawRing()
  set('ArmDeg', string.format('%.2f', arm))
  SKIN:Bang('!UpdateMeasure', 'Spin')
  SKIN:Bang('!UpdateMeter', 'Disc'); SKIN:Bang('!UpdateMeter', 'Arm'); SKIN:Bang('!UpdateMeter', 'ProgRing')
  SKIN:Bang('!Redraw')
end

local function startAnim()
  if running then return end
  running, last = true, os.clock()
  SKIN:Bang('!CommandMeasure', 'Anim', 'Execute 1')
end

-- One animation frame: speed eases toward 1 (playing) or 0, the angle advances by real elapsed time,
-- and the arm eases toward its target. Stops itself once everything is still.
function Frame()
  local now = os.clock()
  local dt = math.min(now - last, 0.1)
  last = now
  local on = playing()
  advanceProgress(now)
  if on then speed = math.min(1, speed + dt / SPIN_UP) else speed = math.max(0, speed - dt / SPIN_DOWN) end
  angle = (angle + speed * RPM * 6 * dt) % 360        -- rpm * 360 / 60 degrees per second
  local goal = armTarget()
  local step = (ARM_END - ARM_REST) * dt / ARM_TIME
  if math.abs(goal - arm) <= step then arm = goal else arm = arm + (goal > arm and step or -step) end
  draw()
  if not on and speed == 0 and arm == goal then
    running = false
    SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 1'); SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 2')
  end
end

function Initialize()
  S = tonumber(SKIN:GetVariable('S'))
  D = math.floor(168 * tonumber(SKIN:GetVariable('S')) + 0.5)   -- = DiscPx in Media.ini: 2 x 84 logical px
end

function Update()
  local title, artist = str('Title'), str('Artist')
  local cover = str('Cover')
  local now = os.clock()

  -- a session stuck at "playing" (see STALE): a track with a length whose position froze, or a
  -- length-less one with no sound coming out (see QUIET)
  local raw, len = num('Progress'), seconds(str('Duration'))
  if raw ~= rawProg or num('State') ~= 1 then rawProg, rawAt = raw, now end
  local live = num('State') == 1 and len == 0
  if live ~= levelOn then
    levelOn, soundAt = live, now
    SKIN:Bang(live and '!EnableMeasure' or '!DisableMeasure', 'Level')
  elseif live and num('Level') > QUIET then soundAt = now end
  stale = num('State') == 1 and ((len > 0 and now - rawAt > STALE) or (live and now - soundAt > STALE))

  -- logo + player name (the plugin gives the icon, not the name: Spotify when it's running)
  local dir = cover:match('^(.*[\\/])')
  local icon = dir and (dir .. 'playerIcon.png')
  if title ~= '' and icon and exists(icon) then set('Icon', icon); set('IconA', 255) else set('IconA', 0) end
  set('Player', title == '' and 'Media' or (num('SpotifyRunning') > 0 and 'Spotify' or 'Now Playing'))

  -- the track, written up the right edge, and play/pause
  set('TitleText', title ~= '' and title or 'Nothing playing')
  set('ArtistText', artist)
  set('PlayGlyph', playing() and '[\\xE769]' or '[\\xE768]')

  -- progress: a fresh reading (the ring itself is drawn every frame while playing, see Frame)
  local reading = title ~= '' and progress() or 0
  if reading ~= progRead or not playing() then progRead, progAt = reading, now end
  songLen = seconds(str('Duration'))
  set('ProgA', title ~= '' and 235 or 0)
  if not running then advanceProgress(now); drawRing() end

  -- a new track: re-make the disc after the plugin has had time to save its cover
  local key = title .. '\0' .. artist
  if key ~= track then
    track = key
    renders = {}
    for _, d in ipairs(COVER_DELAYS) do renders[#renders + 1] = now + d end
    if title == '' then renders = { now } end
  end
  if #renders > 0 and now >= renders[1] then
    table.remove(renders, 1)
    makeDisc(title ~= '' and cover or '')
  end
  if waiting and exists(waiting) then
    SKIN:Bang('!SetOption', 'Disc', 'ImageName', waiting)
    SKIN:Bang('!SetOption', 'Thumb', 'ImageName', waiting)
    SKIN:Bang('!UpdateMeter', 'Disc'); SKIN:Bang('!UpdateMeter', 'Thumb'); SKIN:Bang('!Redraw')
    waiting = nil
  end

  -- stack B: turntable while music plays, calendar once it's been quiet for GRACE seconds
  if playing() then lastPlayed = now end
  if onStage == nil then
    if playing() then showDeck() else SKIN:Bang('!Hide'); SKIN:Bang('!Show', SKIN:GetVariable('Here', 'Pulse\\') .. CALENDAR); photos('!Show'); onStage = false end
  elseif playing() and not onStage then showDeck()
  elseif onStage and now - lastPlayed > GRACE then showCalendar() end

  if playing() or speed > 0 or arm ~= armTarget() then startAnim() end
  return 0
end
