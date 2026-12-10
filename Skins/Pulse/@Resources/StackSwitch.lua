-- Switches a card to the other card of its stack (Stacks.lua) with a cross-fade, one switch per swipe gesture.
-- Used by To Do (stack C, with Homelab): swiping left or right on the card calls Switch().
-- Option: Stack (default C).
local Stacks, stack
local last = -1e9
local checked = false

function Initialize()
  Stacks = dofile(SKIN:GetVariable('@') .. 'Stacks.lua')
  stack = SELF:GetOption('Stack', 'C')
end

function Switch()
  if os.clock() - last < 0.6 then return end   -- a touchpad swipe sends many events: one switch per gesture
  last = os.clock()
  Stacks.next(stack)
end

-- (hiding waits for the first update: Rainmeter shows the window after Initialize, undoing a hide there)
function Update()
  if not checked then checked = true; Stacks.hideIfNotShown(stack) end
  return 0
end
