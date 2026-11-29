[Variables]
ChainA=ALPHA
OverrideVar=FROM_LEVEL_A
@Include=#@#Sub/LevelB.inc

[MeterFromA]
Meter=String
X=12
Y=36
FontFace=#FontFace#
FontSize=12
FontColor=#PrimaryColor#
Text=A:#ChainA#
