; The server's own installer, made by tools\build.ps1 with Inno Setup. It installs for one person, needs no administrator
; and keeps its settings file when a newer version goes on top.
#ifndef Version
  #define Version "0.0.0"
#endif
#ifndef Stage
  #define Stage "..\export\stage\PolyBlock Server"
#endif

[Setup]
AppId={{B2F4A6D1-93C7-4E58-A1D0-5C7E2F8B6A33}
AppName=PolyBlock Server
AppVersion={#Version}
AppVerName=PolyBlock Server {#Version}
AppPublisher=PolyBlock Shooter
AppPublisherURL=https://github.com/thewhale21/PolyBlock_Shooter
AppUpdatesURL=https://github.com/thewhale21/PolyBlock_Shooter/releases/latest
DefaultDirName={autopf}\PolyBlock Server
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputBaseFilename=PolyBlock-Server-Setup
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\icon.ico
UninstallDisplayName=PolyBlock Server
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"
Name: "atstart"; Description: "Start the server whenever I sign in to Windows"; Flags: unchecked

[Files]
Source: "{#Stage}\*"; DestDir: "{app}"; Excludes: "server.cfg"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Stage}\server.cfg"; DestDir: "{app}"; Flags: onlyifdoesntexist uninsneveruninstall

[Icons]
Name: "{autoprograms}\PolyBlock Server\Start the server"; Filename: "{app}\Start server.bat"; WorkingDir: "{app}"; IconFilename: "{app}\icon.ico"
Name: "{autoprograms}\PolyBlock Server\Server settings (while it runs)"; Filename: "http://127.0.0.1:24551/"
Name: "{autoprograms}\PolyBlock Server\Settings file"; Filename: "{sys}\notepad.exe"; Parameters: """{app}\server.cfg"""
Name: "{autoprograms}\PolyBlock Server\Read me"; Filename: "{app}\Read me.txt"
Name: "{autodesktop}\PolyBlock Server"; Filename: "{app}\Start server.bat"; WorkingDir: "{app}"; IconFilename: "{app}\icon.ico"; Tasks: desktopicon
Name: "{userstartup}\PolyBlock Server"; Filename: "{app}\Start server.bat"; Parameters: "quiet"; WorkingDir: "{app}"; IconFilename: "{app}\icon.ico"; Tasks: atstart

[Run]
Filename: "{app}\Start server.bat"; WorkingDir: "{app}"; Description: "Start the server and open its settings"; Flags: nowait postinstall skipifsilent shellexec
