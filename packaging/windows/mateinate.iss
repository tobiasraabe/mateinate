; Inno Setup 6 script for the Mateinate per-user Windows installer (unsigned).
;
; Build from the repository root (normally via packaging/windows/package.ps1):
;   iscc /DAppVersion=0.1.0 /DRepoRoot=<repo> /DBuildDir=<dir with mateinate.exe> /DDistDir=<dist> packaging\windows\mateinate.iss
;
; Design notes:
;   - Per-user only: PrivilegesRequired=lowest, no admin, no UAC, installs to
;     %LOCALAPPDATA%\Programs\Mateinate and registers an uninstall entry under HKCU.
;   - CloseApplications uses Restart Manager so an upgrade can close a running Mateinate
;     before replacing files.
;   - The autostart task writes a HKCU Run value; the desktop shortcut is opt-in.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef RepoRoot
  #define RepoRoot "..\.."
#endif
#ifndef BuildDir
  #define BuildDir "..\..\out\windows"
#endif
#ifndef DistDir
  #define DistDir "..\..\dist"
#endif

#define AppName "Mateinate"
#define AppExeName "mateinate.exe"
#define AppPublisher "Tobias Raabe"
#define AppURL "https://github.com/tobiasraabe/mateinate"

[Setup]
; Stable AppId: changing it would break upgrades and leave orphaned uninstall entries.
; scripts/install.ps1 locates the uninstaller through this same id ({GUID}_is1).
AppId={{89DFB33A-39D9-4AD6-9273-97C04BC87C25}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
VersionInfoVersion={#AppVersion}.0
VersionInfoProductVersion={#AppVersion}
VersionInfoCompany={#AppPublisher}
VersionInfoDescription={#AppName} Setup
VersionInfoProductName={#AppName}
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableWelcomePage=yes
; Per-user install only: never elevates and never shows a UAC prompt.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#DistDir}
OutputBaseFilename={#AppName}-{#AppVersion}-windows-x64-setup
SetupIconFile={#RepoRoot}\assets\mateinate.ico
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
LicenseFile={#RepoRoot}\LICENSE
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
; Restart Manager closes a running Mateinate (started from {app}) during upgrades.
CloseApplications=yes
RestartApplications=no
ShowLanguageDialog=no
SetupLogging=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "autostart"; Description: "Start {#AppName} when I sign in"; GroupDescription: "Startup options:"
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
Source: "{#BuildDir}\mateinate.exe"; DestDir: "{app}"; DestName: "{#AppExeName}"; Flags: ignoreversion
Source: "{#RepoRoot}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoRoot}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Registry]
; HKCU Run entry: starts Mateinate at sign-in for this user only. Removed by task toggle or uninstall.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "{#AppName}"; ValueData: """{app}\{#AppExeName}"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\{#AppExeName}"; Description: "Launch {#AppName}"; Flags: nowait postinstall skipifsilent
