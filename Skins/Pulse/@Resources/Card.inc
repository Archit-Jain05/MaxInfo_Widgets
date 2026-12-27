; Shared square card for every Pulse widget.
; Each skin defines #Label# and three measures: [Pct] (0-100), [DetailText] and [TopText] (strings).
; The card updates once a second (data and the history graph). When the reading changes, [Ease] redraws
; just the ring, number and graph dot at ~30 fps for ~0.4 s while they glide to it, then stops: a
; settled card costs nothing between updates (it used to redraw at 30 fps all the time: ~12% of a core each).

[Rainmeter]
Update=1000
AccurateText=1
MouseOverAction=[!SetVariable Edge "#EdgeHover#"][!SetVariable EdgeW "#EdgeWHover#"][!HideMeter Detail][!ShowMeter Top][!UpdateMeter *][!Redraw]
MouseLeaveAction=[!SetVariable Edge "#EdgeIdle#"][!SetVariable EdgeW "#EdgeWIdle#"][!ShowMeter Detail][!HideMeter Top][!UpdateMeter *][!Redraw]
LeftMouseDoubleClickAction=["taskmgr.exe"]
ContextTitle=Open Task Manager
ContextAction=["taskmgr.exe"]
OnRefreshAction=[!SetTransparency #Opacity#]
ContextTitle2=Pulse settings...
ContextAction2=[!WriteKeyValue Variables OpenAt "#At#" "#SKINSPATH#PulseSettings\Settings.ini"][!ActivateConfig "PulseSettings" "Settings.ini"]

[Variables]
@Include=#@#Theme.inc
; data every update (Theme.inc's Tick=30 is frames per sample at 30 fps)
Tick=1

; Eased value: closes 27% of the gap each [Ease] frame (12 frames leave ~2%).
[Shown]
Measure=Calc
Group=Ease
Formula=Shown + (Pct - Shown) * 0.27
MinValue=0
MaxValue=100

; Ring sweep in radians, kept off 0/100 so the arc never collapses to a point.
[Sweep]
Measure=Calc
Group=Ease
Formula=Clamp(Shown, 0.5, 99.9) * PI / 50

; Usage colour: blue 10,132,255 below 60%, yellow 255,204,0 from 60%, yellow -> red 255,69,58 over 85-100%.
; (A blue -> yellow blend passes through a washed-out beige, so that step is a hard switch.)
[Warm]
Measure=Calc
Group=Ease
Formula=(Shown >= 60) ? 1 : 0

[Hot]
Measure=Calc
Group=Ease
Formula=Clamp((Shown - 85) / 15, 0, 1)

[ToneR]
Measure=Calc
Group=Ease
Formula=Round(10 + 245 * Warm)

[ToneG]
Measure=Calc
Group=Ease
Formula=Round(132 + 72 * Warm - 135 * Hot)

[ToneB]
Measure=Calc
Group=Ease
Formula=Round(255 - 255 * Warm + 58 * Hot)

; The glide after a visible change (started by [Pct]'s IfCondition): 12 frames, 20 ms waits = one 31 ms
; timer tick each (~32 fps), so ~0.4 s.
[Ease]
Measure=Plugin
Plugin=ActionTimer
ActionList1=Repeat Step,20,12
Step=[!UpdateMeasureGroup Ease][!UpdateMeter Ring][!UpdateMeter Num][!UpdateMeter Head][!Redraw]

; Apple-style corner outline for the card background (sets #CardPath# once).
[Squircle]
Measure=Script
ScriptFile=#@#Squircle.lua
Width=(#Unit#*#S#)
Radius=(#Radius#*#S#)
UpdateDivider=-1

[Bg]
Meter=Shape
Shape=Path CardShape | Fill Color #Ground# | StrokeWidth #EdgeW# | Stroke Color #Edge#
CardShape=#CardPath#
DynamicVariables=1

[Label]
Meter=String
Text=#Label#
FontFace=#FontSemi#
FontSize=(8*#S#*#T#)
FontColor=#Muted#
X=(14*#S#)
Y=(12*#S#)
AntiAlias=1
DynamicVariables=1

[Ring]
Meter=Shape
Shape=Ellipse (93*#S#),(27*#S#),(12*#S#) | Fill Color 0,0,0,0 | StrokeWidth (3.5*#S#) | Stroke Color 255,255,255,26
Shape2=Path RingPath | Fill Color 0,0,0,0 | StrokeWidth (3.5*#S#) | Stroke Color [ToneR],[ToneG],[ToneB] | StrokeStartCap Round | StrokeEndCap Round
; Clockwise from 12 o'clock, as two halves (a single ~360 degree arc draws nothing).
RingPath=(93*#S#),(15*#S#) | ArcTo ((93+12*Sin([Sweep]/2))*#S#),((27-12*Cos([Sweep]/2))*#S#),(12*#S#),(12*#S#),0,0,0 | ArcTo ((93+12*Sin([Sweep]))*#S#),((27-12*Cos([Sweep]))*#S#),(12*#S#),(12*#S#),0,0,0
DynamicVariables=1

[Num]
Meter=String
MeasureName=Shown
NumOfDecimals=0
Text=%1%
FontFace=#FontNumber#
FontSize=(22*#S#*#T#)
FontColor=#Ink#
X=(11*#S#)
Y=(26.9*#S#)
InlineSetting=CharacterSpacing | 0 | -2
InlineSetting2=Size | 14
InlinePattern2=%
InlineSetting3=Color | #Muted#
InlinePattern3=%
AntiAlias=1

[Detail]
Meter=String
MeasureName=DetailText
FontFace=#Font#
FontSize=(7.5*#S#*#T#)
FontColor=#Muted#
X=(14*#S#)
Y=(66*#S#)
W=(92*#S#)
ClipString=1
AntiAlias=1

[Top]
Meter=String
MeasureName=TopText
FontFace=#Font#
FontSize=(7.5*#S#*#T#)
FontColor=#Ink#
X=(14*#S#)
Y=(66*#S#)
W=(92*#S#)
ClipString=1
AntiAlias=1
Hidden=1

; History graphs sample once a second, not every frame.
[Fill]
Meter=Histogram
MeasureName=Pct
X=(14*#S#)
Y=(88*#S#)
W=(92*#S#)
H=(18*#S#)
PrimaryColor=[ToneR],[ToneG],[ToneB],34
SolidColor=0,0,0,0
AntiAlias=1
UpdateDivider=#Tick#
DynamicVariables=1

[Line]
Meter=Line
MeasureName=Pct
X=(14*#S#)
Y=(88*#S#)
W=(92*#S#)
H=(18*#S#)
LineCount=1
LineColor=[ToneR],[ToneG],[ToneB]
LineWidth=(1.5*#S#)
AntiAlias=1
UpdateDivider=#Tick#
DynamicVariables=1

[Head]
Meter=Shape
Shape=Ellipse (106*#S#-1),((106-18*[Shown]/100)*#S#),(4.5*#S#) | Fill Color [ToneR],[ToneG],[ToneB],40 | StrokeWidth 0
Shape2=Ellipse (106*#S#-1),((106-18*[Shown]/100)*#S#),(2.5*#S#) | Fill Color [ToneR],[ToneG],[ToneB] | StrokeWidth 0
DynamicVariables=1
