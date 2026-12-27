; Photo card, shared by Photo\Photo.ini (left) and Photo2\Photo2.ini (right): small (1x1) cards in the right
; column, under the control bar. Each shows the square photos in its own folder, always in greyscale: the next image by name at
; the top of every hour, wrapping round (the hour picks it, so a reload keeps the same one). Right-click:
; Next image (moves this card on by one; remembered as Offset in its .ini), Choose folder... (PowerShell 7's
; modern picker, @Resources\PickFolder.ps1), Open folder. Each card's .ini sets Folder and Offset before
; including this file. Logic in Photo.lua.

[Rainmeter]
Update=1000
; nothing changes between photos: meters redraw only when Photo.lua or a hover asks; only [Show] runs each second
DefaultUpdateDivider=-1
AccurateText=1
; a photo, so fully opaque (the other cards use #Opacity#)
OnRefreshAction=[!SetTransparency 255]
MouseOverAction=[!SetVariable Edge "#EdgeHover#"][!SetVariable EdgeW "#EdgeWHover#"][!UpdateMeter Frame][!Redraw]
MouseLeaveAction=[!SetVariable Edge "#EdgeIdle#"][!SetVariable EdgeW "#EdgeWIdle#"][!UpdateMeter Frame][!Redraw]
; scroll: slide the photo away to a blank card, or back (one switch per scroll gesture; remembered as Blank)
MouseScrollUpAction=[!CommandMeasure Show "Scroll(-1)"]
MouseScrollDownAction=[!CommandMeasure Show "Scroll(1)"]
ContextTitle=Next image
ContextAction=[!CommandMeasure Show "Next()"]
ContextTitle2=Choose folder...
ContextAction2=[!CommandMeasure Pick "Run"]
ContextTitle3=Open folder
ContextAction3=["#Folder#"]
ContextTitle4=Pulse settings...
ContextAction4=[!WriteKeyValue Variables OpenAt "#At#" "#SKINSPATH#PulseSettings\Settings.ini"][!ActivateConfig "PulseSettings" "Settings.ini"]

[Variables]
@Include=#@#Theme.inc
; set by Photo.lua: the picture shown, and the text when there's none
Photo=
Note=
; the photo's vertical offset while it slides (px), set by Photo.lua
PicY=0

; the folder picker (prints the chosen folder; Photo.lua saves it and reloads)
[Pick]
Measure=Plugin
Plugin=RunCommand
Program=pwsh
Parameter=-NoProfile -STA -ExecutionPolicy Bypass -File "#@#PickFolder.ps1" "#Folder#"
State=Hide
OutputType=UTF8
Timeout=600000
FinishAction=[!CommandMeasure Show "Picked()"]

; the folder's files by name ("dir" in Unicode mode so any file name survives), run hidden by Photo.lua
[List]
Measure=Plugin
Plugin=RunCommand
Program=cmd
Parameter=/u /c dir /b /a-d /on "#Folder#"
State=Hide
OutputType=UTF16
Timeout=10000
FinishAction=[!CommandMeasure Show "Listed()"]

[Show]
Measure=Script
ScriptFile=#@#Photo.lua
UpdateDivider=1

; the slide to and from the blank card (~60 fps while it moves; Photo.lua stops it)
[Slide]
Measure=Plugin
Plugin=ActionTimer
ActionList1=Repeat Frame,10,60
Frame=[!CommandMeasure Show "Frame()"]
; Apple-style corner outline for the card (sets #CardPath# once).
[Squircle]
Measure=Script
ScriptFile=#@#Squircle.lua
Width=(#Unit#*#S#)
Radius=(#Radius#*#S#)
UpdateDivider=-1

[Bg]
Meter=Shape
Shape=Path CardShape | Fill Color #Ground# | StrokeWidth 0
CardShape=#CardPath#
DynamicVariables=1

[Label]
Meter=String
Group=Words
Text=Photos
FontFace=#FontSemi#
FontSize=(8*#S#*#T#)
FontColor=#Muted#
X=(14*#S#)
Y=(12*#S#)
AntiAlias=1

[Note]
Meter=String
Group=Words
Text=#Note#
FontFace=#Font#
FontSize=(7.5*#S#*#T#)
FontColor=#Muted#
StringAlign=Center
X=(60*#S#)
Y=(52*#S#)
W=(100*#S#)
ClipString=2
AntiAlias=1
DynamicVariables=1

; the card shape as a mask for the photo (a container meter isn't drawn itself)
[Clip]
Meter=Shape
Shape=Path CardShape | Fill Color 255,255,255,255 | StrokeWidth 0
CardShape=#CardPath#
DynamicVariables=1

[Pic]
Meter=Image
Container=Clip
ImageName=#Photo#
Y=#PicY#
W=(#Unit#*#S#)
H=(#Unit#*#S#)
PreserveAspectRatio=2
Greyscale=1
DynamicVariables=1

; the card's border, over the photo
[Frame]
Meter=Shape
Shape=Path CardShape | Fill Color 0,0,0,0 | StrokeWidth #EdgeW# | Stroke Color #Edge#
CardShape=#CardPath#
DynamicVariables=1
