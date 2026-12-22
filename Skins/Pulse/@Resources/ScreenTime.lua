-- Screen time card (wide), after a reference design: today's time as hours : minutes, a curved bar split into the
-- top apps, and a two-column legend (the last entry is everything else).
-- The bar is one path shaped like the bottom of the top panel: down the card's left edge, round a corner, along the
-- bottom, round the other corner and up the right edge. Each app gets a piece of it in proportion to its time, with
-- a gap between pieces; a wider faint stroke under each piece is its glow.
-- The arms ARE the card's border there: their outer edge lies on the card's edge. The card's grey border stops at the
-- arms' tops ([Rim] in ScreenTime.ini, ArmTop), so below them the bar is the top section's edge, as in the reference.
-- Over the top TAPER px of each arm the stroke narrows to the border's width and its colour turns into the border's
-- grey (short pieces on the [Taper] meter), so the coloured bar becomes the border instead of running beside it.
-- Data comes from PulseTemps (HKCU\Software\Pulse ScreenTotal / ScreenApps = "name|seconds;name|seconds...").

local TOP = 5                         -- apps with their own colour; the sixth entry is the rest
-- the bar (logical px; the card is 252 x 120): arms from ARM_TOP, corners of radius R, the bottom line at BOTTOM
local W, ARM_TOP, R, BOTTOM = 252, 28, 22, 66
local WIDTH, GLOW, GAP, STEP = 3, 7, 3, 2      -- stroke, glow stroke, gap between pieces, px between path points
local TAPER, STEPS = 14, 7                     -- length of the narrowing at each arm's top, and how many steps
local EDGE = WIDTH / 2                         -- the arms' centre line: the stroke's outer edge on the card's edge
local BORDER = '70,72,78'                      -- the card's border colour (Theme.inc EdgeIdle)
-- red, blue, cyan, purple, green, and a grey for everything else
local COLORS = { '255,69,58', '10,132,255', '100,210,255', '191,90,242', '48,209,88', '99,108,128' }

local sent = {}
local function set(name, value)
  if sent[name] ~= value then sent[name] = value; SKIN:Bang('!SetVariable', name, value) end
end

local function str(m) return SKIN:GetMeasure(m):GetStringValue() end

-- the bar's centre line as segments in order: arm down, corner, bottom, corner, arm up
local L, Rt = EDGE, W - EDGE
local segs = {
  { 'L', L, ARM_TOP, L, BOTTOM - R },
  { 'A', L + R, BOTTOM - R, 180, -90 },      -- centre, start angle, sweep (degrees, y down)
  { 'L', L + R, BOTTOM, Rt - R, BOTTOM },
  { 'A', Rt - R, BOTTOM - R, 90, -90 },
  { 'L', Rt, BOTTOM - R, Rt, ARM_TOP },
}
local TOTAL = 0
for _, s in ipairs(segs) do
  s.len = s[1] == 'L' and math.sqrt((s[4] - s[2]) ^ 2 + (s[5] - s[3]) ^ 2) or math.pi * R / 2
  s.at = TOTAL
  TOTAL = TOTAL + s.len
end

local function pointAt(d)
  d = math.max(0, math.min(TOTAL, d))
  for _, s in ipairs(segs) do
    if d <= s.at + s.len then
      local f = (d - s.at) / s.len
      if s[1] == 'L' then return s[2] + (s[4] - s[2]) * f, s[3] + (s[5] - s[3]) * f end
      local a = math.rad(s[4] + s[5] * f)
      return s[2] + R * math.cos(a), s[3] + R * math.sin(a)
    end
  end
  return segs[#segs][4], segs[#segs][5]
end

-- a piece of the bar from d0 to d1 (px) as a Rainmeter path
local function piece(d0, d1, S, color)
  local n = math.max(1, math.ceil((d1 - d0) / STEP))
  local parts = {}
  for i = 0, n do
    local x, y = pointAt(d0 + (d1 - d0) * i / n)
    parts[#parts + 1] = (i == 0 and '' or 'LineTo ') .. string.format('%.1f,%.1f', x * S, y * S)
  end
  return { path = table.concat(parts, ' | '), color = color }
end

-- The panel above the bar: from the top of the card down the arms and round the corners (clipped to the card).
local function panel(S)
  local function p(x, y) return string.format('%.1f,%.1f', x * S, y * S) end
  local r = string.format('%.1f,%.1f', R * S, R * S)
  return table.concat({ p(L, -1), 'LineTo ' .. p(Rt, -1), 'LineTo ' .. p(Rt, BOTTOM - R),
    'ArcTo ' .. p(Rt - R, BOTTOM) .. ',' .. r .. ',0,0,0', 'LineTo ' .. p(L + R, BOTTOM),
    'ArcTo ' .. p(L, BOTTOM - R) .. ',' .. r .. ',0,0,0', 'ClosePath 1' }, ' | ')
end

-- sets a Shape meter's shapes from a list of shape strings (and path options), the rest of max emptied
local function shapes(meter, list, max)
  local sig = {}
  for _, it in ipairs(list) do sig[#sig + 1] = it.shape .. (it.path or '') end
  sig = table.concat(sig, ';')
  if sent[meter] == sig then return end
  sent[meter] = sig
  for i = 1, max do
    local key = i == 1 and 'Shape' or ('Shape' .. i)
    local it = list[i]
    if it then
      if it.path then SKIN:Bang('!SetOption', meter, 'P' .. i, it.path) end
      SKIN:Bang('!SetOption', meter, key, it.shape)
    else
      SKIN:Bang('!SetOption', meter, key, 'Rectangle 0,0,0,0 | StrokeWidth 0')
    end
  end
  SKIN:Bang('!UpdateMeter', meter)
end

local function bar(pieces, width, alpha)
  local list = {}
  for i, p in ipairs(pieces) do
    list[i] = { path = p.path, shape = string.format('Path P%d | Fill Color 0,0,0,0 | StrokeWidth %.2f | Stroke Color %s,%d', i, width, p.color, alpha) }
  end
  return list
end

local function mix(a, b, t)
  local ca, cb, out = {}, {}, {}
  for v in a:gmatch('%d+') do ca[#ca + 1] = tonumber(v) end
  for v in b:gmatch('%d+') do cb[#cb + 1] = tonumber(v) end
  for i = 1, 3 do out[i] = math.floor(ca[i] + (cb[i] - ca[i]) * t + 0.5) end
  return table.concat(out, ',')
end

-- The narrowing at the top of an arm (x of the card's edge, +1 for the left arm, -1 for the right), len px long:
-- from the border's width and grey at the top to the bar's width and colour, the outer edge staying on the card edge.
local function taper(list, side, len, color, S)
  local edgeX = side > 0 and 0 or W
  local thin = 1 / S                          -- the border is 1 px wide
  for j = 0, STEPS - 1 do
    local t = (j + 0.5) / STEPS
    local e = t * t * (3 - 2 * t)
    local w = thin + (WIDTH - thin) * e
    local x = edgeX + side * w / 2
    local y0, y1 = ARM_TOP + len * j / STEPS, ARM_TOP + len * (j + 1) / STEPS + 0.3
    list[#list + 1] = { shape = string.format('Line %.2f,%.2f,%.2f,%.2f | StrokeWidth %.2f | Stroke Color %s,255',
      x * S, y0 * S, x * S, y1 * S, w * S, mix(BORDER, color, e)) }
  end
end

function Update()
  local S = tonumber(SKIN:GetVariable('S'))
  local total = tonumber(str('Total')) or 0
  local mins = math.floor(total / 60)
  set('HH', string.format('%02d', math.floor(mins / 60)))
  set('MM', string.format('%02d', mins % 60))
  if sent.panel ~= S then sent.panel = S; set('PanelPath', panel(S)); SKIN:Bang('!UpdateMeter', 'Panel') end

  -- the top apps, then "Other apps" for the rest of today
  local entries, used = {}, 0
  for name, secs in str('Apps'):gmatch('([^;|]+)|(%d+)') do
    if #entries >= TOP then break end
    secs = tonumber(secs)
    entries[#entries + 1] = { name = name, secs = secs }
    used = used + secs
  end
  if total - used > 0 or #entries > 0 then entries[#entries + 1] = { name = 'Other apps', secs = math.max(0, total - used) } end

  -- the bar: a stretch per entry in proportion to its time (each at least a stroke long), a gap between them
  local shown = {}
  for i, e in ipairs(entries) do if e.secs > 0 then shown[#shown + 1] = { secs = e.secs, color = COLORS[i] } end end
  local spans = {}
  if #shown == 0 then
    spans[1] = { d0 = 0, d1 = TOTAL, color = BORDER }
  else
    local room = TOTAL - GAP * (#shown - 1)
    local sum = 0
    for _, e in ipairs(shown) do sum = sum + e.secs end
    local d = 0
    for k, e in ipairs(shown) do
      local len = math.max(room * e.secs / sum, WIDTH)
      spans[#spans + 1] = { d0 = d, d1 = k == #shown and TOTAL or math.min(TOTAL, d + len), color = e.color }
      d = d + len + GAP
    end
  end
  -- the arms' top TAPER px become the narrowing pieces; the bar starts and ends below them
  local first, last = spans[1], spans[#spans]
  local lenL = math.min(TAPER, first.d1 - first.d0)
  first.d0 = first.d0 + lenL
  local lenR = math.min(TAPER, last.d1 - last.d0)
  last.d1 = last.d1 - lenR
  local pieces = {}
  for _, sp in ipairs(spans) do
    if sp.d1 - sp.d0 > 0.3 then pieces[#pieces + 1] = piece(sp.d0, sp.d1, S, sp.color) end
  end
  local tapers = {}
  taper(tapers, 1, lenL, first.color, S)
  taper(tapers, -1, lenR, last.color, S)
  shapes('Glow', bar(pieces, GLOW * S, #shown == 0 and 0 or 30), 6)
  shapes('Bar', bar(pieces, WIDTH * S, 255), 6)
  shapes('Taper', tapers, STEPS * 2)

  -- the legend: a colour chip and the name for each entry
  for i = 1, 6 do
    local e = entries[i]
    set('LN' .. i, e and e.name or '')
    set('LC' .. i, e and COLORS[i] or '0,0,0,0')
  end
  SKIN:Bang('!Redraw')
  return total
end
