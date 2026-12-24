; =====================================================================
; Clavis - Windows Installer Setup Script (Inno Setup 6)
; Fast, minimal, and secure desktop SSH, SFTP, and Tunnel manager
; =====================================================================

#define MyAppName "Clavis"
#ifndef MyAppVersion
  #define MyAppVersion "1.2.2"
#endif
#define MyAppPublisher "Clavis Project"
#define MyAppURL "https://github.com/vaxxron/Clavis"
#define MyAppExeName "clavis.exe"

#ifndef MyAppBuildDir
  #define MyAppBuildDir "..\build\windows\x64\runner\Release"
#endif

#ifndef MyAppIcon
  #define MyAppIcon "..\windows\runner\resources\app_icon.ico"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "..\dist"
#endif

[Setup]
; App Identity
AppId={{C1A71501-5248-4C2E-824A-94B6E88E53A1}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}

; Destination Directories
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
OutputDir={#MyOutputDir}
OutputBaseFilename=ClavisSetup_v{#MyAppVersion}

; Architecture & Platform (64-bit Windows)
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

; Compression
Compression=lzma2/ultra64
SolidCompression=yes

; Visual & Experience
WizardStyle=modern
SetupIconFile={#MyAppIcon}
UninstallIconFile={#MyAppIcon}
UninstallDisplayIcon={app}\{#MyAppExeName}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog

; Process handling during install/uninstall
CloseApplications=yes
RestartIfNeededByRun=no

; Version Information embedded in setup binary
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Setup
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
; Desktop shortcut task - checked by default (Flags: unchecked omitted)
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; Main release bundle (binaries, dynamic libraries, flutter engine, and data assets)
Source: "{#MyAppBuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; Start Menu Shortcut
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
; Desktop Shortcut
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; Launch Clavis immediately after install (optional checkbox, skipped during silent install, runs as standard non-elevated user)
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[UninstallDelete]
; Clean uninstall: ensure generated app data subdirectory is removed (Inno Setup automatically removes {app} if empty)
Type: filesandordirs; Name: "{app}\data"
