; Shared look for every Pulse widget: size, frame rate, colours, fonts and the glass.

[Variables]
; Which copy this is: 0 = the widget itself; N = its copy on monitor @N (Pulse\MonitorN, made by Pulse settings ->
; Monitors). Here is the folder its sibling widgets are in, At the monitor suffix for positions on its screen.
Mirror=0
Here=Pulse\
At=
; Size knob. 1.25 matches 125% display scaling; change it and refresh to resize.
S=1.18
; text size factor: 1 here. A copy on a screen whose Windows scaling draws text bigger or smaller sets its own
; (Mirror.lua measures it), so the text keeps fitting the card
T=1
; Grid: a small card is Unit square; a large one spans 2 units + the gap between them.
Unit=120
Gap=12
; Card corner radius in logical px (x S = screen px): 17 x 1.25 = 21.25 px. Drawn as Apple-style continuous
; corners by Squircle.lua; PulseTemps clips each card window to the same shape.
Radius=17
CardPath=0,0 | LineTo 1,1
; Frames per data sample: 30 x 33 ms = ~1 s.
Tick=30
; Card background tint: lower the last number for clearer glass, raise it for more solid. 255 (with Opacity 225)
; is as dark as the old FrostedGlass layer + tint 150 looked.
Ground=0,0,0,255
; Card border: grey all the time, thicker on hover (the width in px; the border sits half a pixel inside the
; card edge, so a 3 px stroke shows about 2 px).
EdgeIdle=70,72,78,255
EdgeHover=70,72,78,255
Edge=#EdgeIdle#
EdgeWIdle=1
EdgeWHover=3
EdgeW=#EdgeWIdle#
; Whole-widget opacity, 0-255 (text included).
Opacity=225
Ink=237,238,240
Muted=150,155,164
; SF Pro Display. Name the face, not family + weight: with this install (upright Regular, Medium,
; Bold; italics for the rest) Rainmeter renders FontWeight on the family as italic.
Font=SF Pro Display Regular
FontSemi=SF Pro Display Medium
FontNumber=SF Pro Display Bold

; Windows' blur layer behind the card, turned OFF (2026-12-06): on this Windows build it didn't blur (backdrop
; detail showed through sharp), Windows rounds it to its own 8 px corner and ignores the card's shape, so it
; showed as a dark box past the 22 pt corners. Remove Disabled=1 to bring it back.
[Glass]
Measure=Plugin
Plugin=FrostedGlass
Disabled=1
Type=Blur
Border=None
Corner=Round
; No Windows frame line around the blurred window (it showed as a second border).
BorderVisible=0
