; The installer, made by tools\build.ps1 with Inno Setup. It installs for one person and needs no administrator, and the
; game can keep its mods and settings next to itself.
#ifndef Version
  #define Version "0.0.0"
#endif
#ifndef Stage
  #define Stage "..\export\stage\PolyBlock Shooter"
#endif

[Setup]
AppId={{7E1B0C52-6C0E-4D0B-9B7E-3A5C8F2D4A61}
AppName=PolyBlock Shooter
AppVersion={#Version}
AppVerName=PolyBlock Shooter {#Version}
AppPublisher=PolyBlock Shooter
AppPublisherURL=https://github.com/thewhale21/PolyBlock_Shooter
AppUpdatesURL=https://github.com/thewhale21/PolyBlock_Shooter/releases/latest
DefaultDirName={autopf}\PolyBlock Shooter
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputBaseFilename=PolyBlock-Shooter-Setup
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\icon.ico
UninstallDisplayName=PolyBlock Shooter
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"

[Files]
Source: "{#Stage}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\PolyBlock Shooter"; Filename: "{app}\PolyBlock Shooter.exe"; IconFilename: "{app}\icon.ico"
Name: "{autodesktop}\PolyBlock Shooter"; Filename: "{app}\PolyBlock Shooter.exe"; IconFilename: "{app}\icon.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\PolyBlock Shooter.exe"; Description: "{cm:LaunchProgram,PolyBlock Shooter}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Written by the game when the lighter renderer is switched on.
Type: files; Name: "{app}\override.cfg"
