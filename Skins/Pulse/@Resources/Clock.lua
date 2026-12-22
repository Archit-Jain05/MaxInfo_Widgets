-- Desktop clock animations (Clock.ini). The time is normal text ([TimeText]) between animations, exactly as before.
-- When the clock first appears every character animates; after that, at each minute change, ONLY the characters that
-- changed animate (11:58 -> 11:59 redraws just the 9). While a character animates it's hidden in [TimeText] (an
-- InlinePattern turns it transparent) and an overlay draws it from the font's outline instead:
--   ClockAnim = none | flip | draw, and for draw a DrawPattern:
--   flip      the old top half folds down over the hinge, darkening, then the new bottom half unfolds (0.6 s)
--   trace     a pen traces every changing digit's outline at once, then the digit fills in as the pen fades
--   write     the same, digit after digit, left to right, like handwriting
--   neon      trace with a glowing pen, then the glow settles into the solid digit
--   liquid    the outline appears, then the digit fills up from the bottom with a moving wavy surface
--   brush     a soft-edged brush sweeps across each digit, left to right, slightly diagonal
--   dissolve  the digit appears grain by grain (2x2 blocks; Glyphs\m*.png masks over Glyphs\g*.png)
-- The outlines (Glyphs\glyphs.lua) come from PulseAct clockglyphs for the clock's font and size; they're loaded only
-- for an animation and dropped afterwards, and the animation timer runs only while something moves, so between
-- plays the clock costs what it did before.
-- ASCII only: code run by !CommandMeasure gets text in the ANSI code page.

local SLOTS = 5                     -- overlay meters A1..A5 / D1..D5 (the time has at most 5 characters)
local DX, DY = 0, 0                 -- the outline's offset from the text's layout (calibrated)
local FLIP, DRAW_ALL, DRAW_ONE = 0.6, 1.4, 1.1   -- durations (s)

local S, EM, FACE, MODE, PATTERN, DIR
local G                             -- the glyph table while an animation runs
local shown                         -- the time string on screen
local anim                          -- { t0, dur, slots = { { i, old, new, x, y }, ... } }
local used = {}                     -- shapes set on each overlay meter last frame

local function clamp(x) return x < 0 and 0 or (x > 1 and 1 or x) end
local function smooth(x) x = clamp(x); return x * x * (3 - 2 * x) end
local function fmt(v) return string.format('%.1f', v) end

local function loadGlyphs()
  local ok, g = pcall(dofile, DIR .. 'glyphs.lua')
  if ok and type(g) == 'table' and math.abs((g.em or 0) - EM) < 0.5 then return g end
  -- missing or made for another size: make them (ready for the next change) and skip this animation
  SKIN:Bang('["' .. SKIN:GetVariable('@') .. 'PulseTemps\\PulseAct.exe" clockglyphs "' .. SKIN:GetVariable('TimeFont') ..
    '" ' .. string.format('%.4f', EM) .. ' "' .. DIR:gsub('\\$', '') .. '"]')
  return nil
end

-- left edge of character i (1-based) of s, and the line's top, in px (from the text's own layout)
local function measure(s)
  local function width(t)
    if t == '' then return 0 end
    SKIN:Bang('!SetOption', 'Measurer', 'Text', t); SKIN:Bang('!UpdateMeter', 'Measurer')
    return SKIN:GetMeter('Measurer'):GetW()
  end
  local full = width(s)
  local left = SKIN:GetMeter('Span'):GetW() / 2 - full / 2
  local top = SKIN:GetMeter('TimeText'):GetY()
  local xs = {}
  for i = 1, #s do xs[i] = left + width(s:sub(1, i - 1)) end
  return xs, top
end

local function hide(indices)
  for k = 1, SLOTS do
    local i = indices[k]
    SKIN:Bang('!SetVariable', 'Hide' .. k, i and ('^.{' .. (i - 1) .. '}(.)') or '(?!)')
  end
  SKIN:Bang('!UpdateMeter', 'TimeText')
end

-- a glyph's figures as Rainmeter paths at (x, y), optionally squashed vertically by sy towards the line y = hinge
local function paths(g, x, y, hinge, sy)
  local out = {}
  for f, fig in ipairs(g.figs) do
    local parts = {}
    for j = 1, #fig, 2 do
      local py = fig[j + 1] + y
      if sy then py = hinge + (py - hinge) * sy end
      parts[#parts + 1] = (j == 1 and '' or 'LineTo ') .. fmt(fig[j] + x) .. ',' .. fmt(py)
    end
    out[f] = table.concat(parts, ' | ') .. ' | ClosePath 1'
  end
  return out
end

-- ---- shape building for one overlay meter ----
local list
local function add(s) list[#list + 1] = s; return #list end
local function ref(n) return n == 1 and 'Shape' or ('Shape' .. n) end
local function color(a, dark)
  local k = 1 - (dark or 0)
  return string.format('%d,%d,%d,%d', FACE[1] * k, FACE[2] * k, FACE[3] * k, math.floor(FACE[4] * clamp(a) + 0.5))
end
-- the filled glyph (prefix P of its path options), optionally cut by a clip shape and with extra modifiers
-- (a combined shape takes its fill and transforms from its FIRST shape: Rainmeter ignores them on the Combine line)
local function fill(P, n, col, clipShape, mods)
  local first = add('Path ' .. P .. '1 | Fill Color ' .. col .. ' | StrokeWidth 0' .. (mods or ''))
  if n == 1 and not clipShape then return end
  local combine = 'Combine ' .. ref(first)
  for f = 2, n do combine = combine .. ' | XOR ' .. ref(add('Path ' .. P .. f .. ' | StrokeWidth 0')) end
  if clipShape then combine = combine .. ' | Intersect ' .. ref(add(clipShape)) end
  add(combine)
end
local function strokes(P, g, width, col, drawn)
  for f, fig in ipairs(g.figs) do
    local s = 'Path ' .. P .. f .. ' | Fill Color 0,0,0,0 | StrokeWidth ' .. fmt(width) .. ' | Stroke Color ' .. col .. ' | StrokeLineJoin Round'
    if drawn and drawn < 1 then
      local d = fig.len / width + 1   -- in stroke widths
      s = s .. string.format(' | StrokeDashes %.2f,%.2f | StrokeDashOffset %.2f', d, d, d * (1 - drawn))
    end
    add(s)
  end
end

local function rect(l, t, r, b)
  return string.format('Rectangle %s,%s,%s,%s | StrokeWidth 0', fmt(l), fmt(t), fmt(r - l), fmt(b - t))
end

-- one character's frame at local progress q
local function frame(sl, q)
  local g, x, y = sl.g, sl.x, sl.y
  local l, t, r, b = g.box[1] + x, g.box[2] + y, g.box[3] + x, g.box[4] + y
  local n = #g.figs
  local W = 2.4 * S
  if MODE == 'flip' then
    local hinge = y + (G['0'].box[2] + G['0'].box[4]) / 2
    local top, bottom = rect(x - 20, y - 20, x + 200, hinge), rect(x - 20, hinge, x + 200, y + 300)
    local og = sl.og
    -- the moving half: its outline squashed towards the hinge (path options S1.., rewritten each frame)
    local function moving(gl, sy)
      for f, p in ipairs(paths(gl, x, y, hinge, math.max(0.002, sy))) do SKIN:Bang('!SetOption', sl.meter, 'S' .. f, p) end
    end
    fill('F', n, color(1), top)                                   -- the new top, behind
    if q < 0.5 then
      if og then
        local e = (q / 0.5) ^ 2                                     -- ease in: falling
        fill('O', #og.figs, color(1), bottom)                       -- the old bottom stays
        moving(og, 1 - e)
        fill('S', #og.figs, color(1, 0.6 * e), top)                 -- the old top folds down, darkening
      end
    else
      local e = 1 - (1 - (q - 0.5) / 0.5) ^ 2                       -- ease out: settling
      if og then fill('O', #og.figs, color(1 - e), bottom) end     -- (fades, as digits don't cover each other)
      moving(g, e)
      fill('S', n, color(1, 0.6 * (1 - e)), bottom)                 -- the new bottom unfolds over it
    end
    return
  end
  if PATTERN == 'trace' or PATTERN == 'write' or PATTERN == 'neon' then
    local drawn = smooth(q / 0.7)
    local fa = smooth((q - 0.55) / 0.45)
    if PATTERN == 'neon' then
      local ga = 1 - fa
      strokes('F', g, W * 5, '255,255,255,' .. math.floor(40 * ga), drawn)
      strokes('F', g, W * 2.4, '255,255,255,' .. math.floor(90 * ga), drawn)
      strokes('F', g, W, '255,255,255,' .. math.floor(255 * ga), drawn)
    else
      strokes('F', g, W, color(1 - fa), drawn)
    end
    if fa > 0 then fill('F', n, color(fa)) end
  elseif PATTERN == 'liquid' then
    local oa = smooth(q / 0.12) * (1 - smooth((q - 0.8) / 0.2))
    local f = smooth((q - 0.1) / 0.8)
    if f > 0 then
      local level = b - (b - t + 6) * f
      local amp = (3.5 - 3 * f) * S
      local pts = { fmt(r + 4) .. ',' .. fmt(b + 4), 'LineTo ' .. fmt(l - 4) .. ',' .. fmt(b + 4) }
      for xx = l - 4, r + 4, 3 do
        pts[#pts + 1] = 'LineTo ' .. fmt(xx) .. ',' .. fmt(level + amp * math.sin(xx * 0.09 + q * 14))
      end
      fill('F', n, color(1), 'Path Wave | StrokeWidth 0')
      SKIN:Bang('!SetOption', sl.meter, 'Wave', table.concat(pts, ' | ') .. ' | ClosePath 1')
    end
    if oa > 0 then strokes('F', g, W * 0.8, color(oa)) end
  elseif PATTERN == 'brush' then
    local h, slant, soft = b - t, (b - t) * 0.18, 10 * S
    local e = (l - slant - soft) + (r - l + 2 * slant + 2 * soft) * smooth(q)
    local function band(edge)
      return string.format('Path Brush%d | StrokeWidth 0', edge)
    end
    local function poly(name, edge)
      SKIN:Bang('!SetOption', sl.meter, name, string.format('%s,%s | LineTo %s,%s | LineTo %s,%s | LineTo %s,%s | ClosePath 1',
        fmt(l - 40), fmt(t - 10), fmt(edge + slant), fmt(t - 10), fmt(edge - slant), fmt(b + 10), fmt(l - 40), fmt(b + 10)))
    end
    poly('Brush1', e - soft); poly('Brush2', e)
    fill('F', n, color(0.45), band(2))
    fill('F', n, color(1), band(1))
  end
end

local function apply(meter, shapes)
  for k, s in ipairs(shapes) do SKIN:Bang('!SetOption', meter, ref(k), s) end
  for k = #shapes + 1, used[meter] or 0 do SKIN:Bang('!SetOption', meter, ref(k), 'Rectangle 0,0,0,0 | StrokeWidth 0') end
  used[meter] = #shapes
  SKIN:Bang('!UpdateMeter', meter)
end

local function finish()
  for k = 1, SLOTS do
    apply('A' .. k, {})
    SKIN:Bang('!HideMeter', 'D' .. k); SKIN:Bang('!SetOption', 'D' .. k, 'ImageName', ''); SKIN:Bang('!SetOption', 'D' .. k, 'MaskImageName', '')
  end
  hide({})
  SKIN:Bang('!CommandMeasure', 'Anim', 'Stop 1')
  anim, G = nil, nil
  collectgarbage()
  SKIN:Bang('!Redraw')
end

function Frame()
  if not anim then return end
  local p = (os.clock() - anim.t0) / anim.dur
  local nslots = #anim.slots
  for k, sl in ipairs(anim.slots) do
    local q = clamp(p)
    if MODE == 'draw' and PATTERN == 'write' and nslots > 1 then   -- each starts 0.5/N of the time after the previous
      local d = 1 - 0.5 * (nslots - 1) / nslots
      q = clamp((p - (k - 1) * 0.5 / nslots) / d)
    end
    if MODE == 'draw' and PATTERN == 'dissolve' then
      local m = math.max(1, math.min(G.masks, math.ceil(q * G.masks)))
      SKIN:Bang('!SetOption', 'D' .. k, 'MaskImageName', DIR .. 'm' .. m .. '.png')
      SKIN:Bang('!UpdateMeter', 'D' .. k)
    else
      list = {}
      frame(sl, q)
      apply(sl.meter, list)
    end
  end
  SKIN:Bang('!Redraw')
  if p >= 1 then finish() end
end

local function start(s, indices)
  if MODE == 'none' then return end
  G = loadGlyphs()
  if not G then return end
  local xs, top = measure(s)
  anim = { t0 = os.clock(), slots = {} }
  local whole = #indices > 1 and #indices == #s
  anim.dur = MODE == 'flip' and FLIP or (whole and DRAW_ALL or DRAW_ONE)
  for k, i in ipairs(indices) do
    if k > SLOTS then break end
    local c = s:sub(i, i)
    -- (between digits the font raises its colon, a contextual alternate the outline maker doesn't apply)
    local sl = { i = i, g = G[c], x = xs[i] + DX, y = top + DY + (c == ':' and -0.1 * EM or 0), meter = 'A' .. k }
    if sl.g then
      for f, pth in ipairs(paths(sl.g, sl.x, sl.y)) do SKIN:Bang('!SetOption', sl.meter, 'F' .. f, pth) end
      local oc = shown and #shown == #s and shown:sub(i, i)
      sl.og = oc and G[oc] or nil
      if sl.og then for f, pth in ipairs(paths(sl.og, sl.x, sl.y)) do SKIN:Bang('!SetOption', sl.meter, 'O' .. f, pth) end end
      if MODE == 'draw' and PATTERN == 'dissolve' then
        local d = 'D' .. k
        SKIN:Bang('!SetOption', d, 'ImageName', DIR .. 'g' .. (c == ':' and 'colon' or c) .. '.png')
        SKIN:Bang('!SetOption', d, 'MaskImageName', DIR .. 'm1.png')
        SKIN:Bang('!SetOption', d, 'X', fmt(sl.x + G.cellX)); SKIN:Bang('!SetOption', d, 'Y', fmt(sl.y + G.cellY))
        SKIN:Bang('!SetOption', d, 'ImageAlpha', tostring(FACE[4]))
        SKIN:Bang('!ShowMeter', d); SKIN:Bang('!UpdateMeter', d)
      end
      anim.slots[#anim.slots + 1] = sl
    end
  end
  hide(indices)
  SKIN:Bang('!CommandMeasure', 'Anim', 'Execute 1')
  Frame()
end

function Initialize()
  S = tonumber(SKIN:GetVariable('S'))
  EM = tonumber(SKIN:GetVariable('TimeSize')) * S * 96 / 72
  MODE = (SKIN:GetVariable('ClockAnim') or 'draw'):lower()
  PATTERN = (SKIN:GetVariable('DrawPattern') or 'trace'):lower()
  DIR = SKIN:GetVariable('CURRENTPATH') .. 'Glyphs\\'   -- (a copy on another monitor makes its own: it can be a different size)
  FACE = {}
  for v in SKIN:GetVariable('Face'):gmatch('%d+') do FACE[#FACE + 1] = tonumber(v) end
  DX, DY = tonumber(SKIN:GetVariable('GlyphDX')) or 0, tonumber(SKIN:GetVariable('GlyphDY')) or 0
end

function Update()
  local s = SKIN:GetMeasure('Time'):GetStringValue()
  if s ~= shown and not anim then
    local indices = {}
    if not shown or #shown ~= #s then
      for i = 1, #s do indices[#indices + 1] = i end      -- first appearance, or the length changed: all of it
    else
      for i = 1, #s do if s:sub(i, i) ~= shown:sub(i, i) then indices[#indices + 1] = i end end
    end
    start(s, indices)
    shown = s
  end
  return 0
end

-- right-click -> Replay animation
function Replay()
  if anim then return end
  local s = SKIN:GetMeasure('Time'):GetStringValue()
  local indices = {}
  for i = 1, #s do indices[#indices + 1] = i end
  shown = nil
  start(s, indices)
  shown = s
end
