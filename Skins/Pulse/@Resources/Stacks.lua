-- Widget stacks: several cards that share one spot on the desktop, one shown at a time. Loaded with
-- dofile by the cards' scripts. Which member is showing is saved in Stacks.inc (StackA = config).
--   A: AI limits <-> GitHub (2x2), switched by scrolling over the card (the next one slides into the
--      frame) or triple-clicking it (StackCard.lua)
--   B: Calendar <-> Media (2x2), switched by Media.lua: the turntable takes the calendar's spot while
--      music plays; see Media.lua.
--   C: To Do <-> Homelab (2x2), switched by swiping left or right on either card (a cross-fade)

local Stacks = {}

Stacks.members = {
  A = { 'Pulse\\AI', 'Pulse\\GitHub' },
  C = { 'Pulse\\ToDo', 'Pulse\\Homelab' },
}

local function file() return SKIN:GetVariable('@') .. 'Stacks.inc' end

-- At load: hide this card if another member of its stack is the one showing.
function Stacks.hideIfNotShown(stack)
  local shown, me = SKIN:GetVariable('Stack' .. stack), SKIN:GetVariable('CURRENTCONFIG')
  if shown and shown ~= '' and shown ~= me then SKIN:Bang('!Hide') end
end

-- The member n places after this card (n = 1 next, -1 previous), wrapping around.
function Stacks.neighbor(stack, n)
  local list, me = Stacks.members[stack], SKIN:GetVariable('CURRENTCONFIG')
  local i = 1
  for k, v in ipairs(list) do if v == me then i = k end end
  return list[(i - 1 + n) % #list + 1]
end

-- Saves which member is showing (for the next load) and tells both cards.
function Stacks.remember(stack, shown)
  SKIN:Bang('!WriteKeyValue', 'Variables', 'Stack' .. stack, shown, file())
  SKIN:Bang('!SetVariable', 'Stack' .. stack, shown)
  SKIN:Bang('!SetVariable', 'Stack' .. stack, shown, shown)
end

-- Shows the next member of the stack in exactly this card's spot, fading across (triple-click).
function Stacks.next(stack)
  local nxt = Stacks.neighbor(stack, 1)
  SKIN:Bang('!Move', SKIN:GetX(), SKIN:GetY(), nxt)
  SKIN:Bang('!ShowFade', nxt)
  SKIN:Bang('!HideFade')
  Stacks.remember(stack, nxt)
end

return Stacks
