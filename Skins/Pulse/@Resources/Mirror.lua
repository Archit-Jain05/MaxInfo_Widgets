-- A widget's copy on another monitor (Pulse\MonitorN\X; its values come from Mirror.inc, written by Pulse settings).
-- Each load it places itself on monitor @Screen where its original sits on the main monitor, everything scaled by
-- Shrink (the copy draws at S x Shrink too): x from the left edge, or from the right edge for windows right of the
-- middle; y from the top of the work area; percentages as they are. So moving a widget moves its copies at their
-- next load. While that monitor isn't connected the copy stays hidden (Rainmeter would put it on the main one),
-- and reloads when it comes back.

-- Text: Rainmeter sizes text by each screen's own Windows scaling but the cards in pixels, so on a TV scaled 150%
-- the text outgrew its cards. [TextProbe] (Mirror.inc) is a fixed string; its width here against its width on the
-- laptop gives T, which every FontSize multiplies by (Theme.inc), written to this monitor's Mirror.inc.
local REF = 75   -- [TextProbe]'s width at 125%, the scaling the widgets are drawn for

local placed, gone, fitted = false, false, false
local function v(s) return SKIN:ReplaceVariables(s) end
local function num(s) return tonumber(v(s)) or 0 end

local function sections()
  local f = io.open(SKIN:GetVariable('SETTINGSPATH') .. 'Rainmeter.ini', 'rb')
  if not f then return {} end
  local text = f:read('*a'):gsub('%z', ''); f:close()   -- UTF-16: drop the zero bytes to read it as text
  local out, cur = {}, nil
  for line in text:gmatch('[^\r\n]+') do
    local name = line:match('^%[(.-)%]')
    if name then cur = {}; out[name] = cur
    elseif cur then local k, val = line:match('^([^=]+)=(.*)$'); if k then cur[k] = val end end
  end
  return out
end

local function place(n)
  local me = SKIN:GetVariable('CURRENTCONFIG')
  local all = sections()
  local src, mine = all['Pulse\\' .. me:match('([^\\]+)$')] or {}, all[me] or {}
  local f = tonumber(SKIN:GetVariable('Shrink')) or 1
  local W = num('#PSCREENAREAWIDTH#')
  local top1 = num('#PWORKAREAY#') - num('#PSCREENAREAY#')
  local top2 = num('#WORKAREAY@' .. n .. '#') - num('#SCREENAREAY@' .. n .. '#')
  local function at(val, horizontal)
    val = (val or '0'):gsub('@%d+$', '')
    local x = tonumber(val)
    if not x then return val .. '@' .. n end   -- a percentage
    if horizontal and x > W / 2 then return string.format('%dR@%d', math.floor((W - x) * f + 0.5), n) end
    if horizontal then return string.format('%d@%d', math.floor(x * f + 0.5), n) end
    return string.format('%d@%d', math.floor(top2 + (x - top1) * f + 0.5), n)
  end
  local x, y = at(src.WindowX, true), at(src.WindowY, false)
  local ax, ay = src.AnchorX or '0', src.AnchorY or '0'
  if mine.WindowX ~= x or mine.WindowY ~= y or (mine.AnchorX or '0') ~= ax or (mine.AnchorY or '0') ~= ay then
    SKIN:Bang('!SetWindowPosition', x, y, ax, ay)
  end
end

local function fitText()
  local m = SKIN:GetMeter('TextProbe')
  local w = m and m:GetW() or 0
  if w <= 0 then return end
  local t = math.floor(REF / w * 100 + 0.5) / 100
  if math.abs(t - (tonumber(SKIN:GetVariable('T')) or 1)) < 0.03 then return end
  SKIN:Bang('!WriteKeyValue', 'Variables', 'T', string.format('%.2f', t), v('#SKINSPATH#Pulse\\Monitor#Mirror#\\Mirror.inc'))
  SKIN:Bang('!Refresh')
end

function Update()
  local n = tonumber(SKIN:GetVariable('Screen')) or 0
  if n < 1 then return 0 end
  -- a monitor Rainmeter doesn't have reads as the main one, or comes back unresolved (with its #s)
  local x, y = v('#SCREENAREAX@' .. n .. '#'), v('#SCREENAREAY@' .. n .. '#')
  local here = tonumber(x) ~= nil and tonumber(y) ~= nil and (x ~= v('#PSCREENAREAX#') or y ~= v('#PSCREENAREAY#'))
  if not here then
    gone = true
    SKIN:Bang('!Hide')   -- every update: a copy that shows itself (the turntable) stays hidden too
  elseif gone then
    SKIN:Bang('!Refresh')
  elseif not placed then
    placed = true
    place(n)
  elseif not fitted then   -- the update after placing, so it measures on this monitor
    fitted = true
    fitText()
  end
  return 0
end