; Inno Setup 6 script for the Mateinate per-user Windows installer (unsigned).
;
; Build from the repository root (normally via packaging/windows/package.ps1):
;   iscc /DAppVersion=0.1.0 /DRepoRoot=<repo> /DBuildDir=<dir with mateinate.exe> /DDistDir=<dist> packaging\windows\mateinate.iss
;
; Design notes:
;   - Per-user only: PrivilegesRequired=lowest, no admin, no UAC, installs to
;     %LOCALAPPDATA%\Programs\Mateinate and registers an uninstall entry under HKCU.
;   - CloseApplications uses Restart Manager, but the tray app hides on WM_CLOSE, so [Code] first
;     asks the running app to quit via a private window message (clean tray/icon/hold cleanup and
;     a key single-instance release), with a taskkill fallback for hung or older builds.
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

[Code]
const
  WM_APP = $8000;
  // Keep in sync with MATEINATE_MSG_QUIT_FOR_UPDATE in win_tray.c. Posted (not sent) with no
  // pointer payloads, so it is safe across processes.
  MATEINATE_MSG_QUIT_FOR_UPDATE = WM_APP + $52;

// FindWindowByWindowName only needs a substring, so it would also match a browser tab or editor
// title that merely mentions Mateinate. Use Win32 FindWindowW for an exact class + title match.
function FindWindowW(lpClassName, lpWindowName: String): HWND;
  external 'FindWindowW@user32.dll stdcall';

function MateinateWindow(): HWND;
begin
  // The tray app's hidden main window keeps the exact title "Mateinate" and Blood's UI class.
  Result := FindWindowW('BloodUiWindowClass', 'Mateinate');
end;

function ShutdownMateinate(): Boolean;
var
  Wnd: HWND;
  I: Integer;
  ResultCode: Integer;
begin
  Result := True;
  Wnd := MateinateWindow();
  if Wnd = 0 then Exit;

  // Ask the tray app to exit cleanly: it removes its icon, lets the normal close path finish and
  // releases its single-instance lock. Repost while waiting so an instance that is still starting
  // up (and has not installed its tray subclass yet) also receives a later copy.
  for I := 1 to 50 do
  begin
    Wnd := MateinateWindow();
    if Wnd = 0 then Exit;
    PostMessage(Wnd, MATEINATE_MSG_QUIT_FOR_UPDATE, 0, 0);
    Sleep(100);
  end;

  // A hung process, or a pre-tray build that ignores the private message, still locks
  // mateinate.exe. Force it closed so upgrade/uninstall can replace the files.
  Exec('taskkill.exe', '/IM mateinate.exe /F', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  for I := 1 to 50 do
  begin
    if MateinateWindow() = 0 then Exit;
    Sleep(100);
  end;
  Result := MateinateWindow() = 0;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  // Runs before Setup's Restart Manager file-in-use check, for both interactive and silent
  // installs. Returning a message aborts with a clear error if the app cannot be closed.
  if not ShutdownMateinate() then
    Result := 'Mateinate is still running. Exit it from the notification area and run Setup again.'
  else
    Result := '';
end;

function InitializeUninstall(): Boolean;
begin
  // Called before the uninstaller starts its own file-in-use handling.
  ShutdownMateinate();
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  // Cover an instance started after the uninstaller opened but before files are removed.
  if CurUninstallStep = usUninstall then
    ShutdownMateinate();
end;
