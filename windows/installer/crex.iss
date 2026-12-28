; Inno Setup script. Build with: iscc /DVersion=1.0.0 /DSource=<Release folder> crex.iss
[Setup]
AppId={{7C1E6A3B-52F4-4D0B-9A2E-C5E1B7D4F9A1}
AppName=Crex
AppVersion={#Version}
AppPublisher=Crex
DefaultDirName={autopf}\Crex
DisableProgramGroupPage=yes
; Installs for one person, so no administrator password is needed.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=Output
OutputBaseFilename=crex-{#Version}-windows-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\crex.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Put Crex on the desktop"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Crex"; Filename: "{app}\crex.exe"
Name: "{autodesktop}\Crex"; Filename: "{app}\crex.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\crex.exe"; Description: "Open Crex"; Flags: nowait postinstall skipifsilent
