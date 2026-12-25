; Inno Setup 6 script for REDLINE DAILY.
; Build the app first:  flutter build windows --release
; Then compile:          ISCC windows\installer\redline_daily.iss
; Output:                build\installer\RedlineDaily-Setup-<version>.exe

#define AppName "Redline Daily"
#define AppVersion "2.0.1"
#define AppExe "redline_daily.exe"
#define SrcDir "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6F1C2B9E-3D4A-4E8B-9A7F-2C5D8E1B4A60}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Redline
DefaultDirName={autopf}\Redline Daily
DefaultGroupName=Redline Daily
DisableProgramGroupPage=yes
; Per-user install by default: no admin prompt, data stays in the profile.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\build\installer
OutputBaseFilename=RedlineDaily-Setup-{#AppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SrcDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
