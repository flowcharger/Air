#define AppName "Air"
#define AppVersion "2.0.0"
[Setup]
AppId={{6F1D2A77-3B64-4C0E-9F2A-A1B2C3D4E5F6}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Air
DefaultDirName={autopf}\Air
DefaultGroupName=Air
DisableProgramGroupPage=yes
OutputDir=out
OutputBaseFilename=Air-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
SetupIconFile=Air\air.ico
UninstallDisplayIcon={app}\Air.exe
WizardStyle=modern
[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked
[Files]
Source: "publish\Air.exe"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autoprograms}\Air"; Filename: "{app}\Air.exe"
Name: "{autodesktop}\Air"; Filename: "{app}\Air.exe"; Tasks: desktopicon
[Run]
Filename: "{app}\Air.exe"; Description: "Start Air"; Flags: nowait postinstall skipifsilent
