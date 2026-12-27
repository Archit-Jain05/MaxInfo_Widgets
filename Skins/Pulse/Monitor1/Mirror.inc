; Read after each copy's original (the second @Include in every Pulse\Monitor1 widget): an include read later
; wins, so these override the original's own values. Mirror/Here/At: see Theme.inc.
[Variables]
Mirror=1
Here=Pulse\Monitor1\
; Written by Pulse settings when this set of copies is turned on for a monitor: Rainmeter's number for it
; (from Windows' display slots: a spacedesk screen can be @9), how much smaller the copies are to fit its
; height (Shrink), the size knob that gives (S = Theme S x Shrink) and the corner radius that keeps the drawn
; corners the size PulseTemps clips to (Radius = Theme Radius / Shrink).
Screen=0
At=@2
Shrink=1
S=1.25
Radius=17
; text size factor, measured on this monitor by Mirror.lua (see Theme.inc)
T=1

; places the copy on its monitor each load, and hides it while that monitor isn't connected (Mirror.lua)
[MirrorPlace]
Measure=Script
ScriptFile=#SKINSPATH#Pulse\@Resources\Mirror.lua

; measures how big this monitor draws text, for T (Mirror.lua); left of and above the widget, so it isn't drawn and doesn't
; change the widget's size (a hidden meter isn't measured)
[TextProbe]
Meter=String
FontFace=Arial
FontSize=10
Text=0000000000
X=-400
Y=-100
