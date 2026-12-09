; Windows installer for Easy MAM (Inno Setup 6 or later). Built by scripts\build_windows.ps1, which passes:
;   /DAppVersion=0.1.0  /DAppDir=<built app folder>  /DOutputDir=<dist\windows>  /DOutputName=<file name>
; Installs for the current user without admin rights (all users can be chosen in the first page),
; adds a Start menu entry, and uninstalls cleanly, including the Easy MAM folder in File Explorer.
; The app's data (library, models, settings) is kept on uninstall.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef AppDir
  #error Pass /DAppDir=<folder with easy_mam.exe>
#endif
#ifndef OutputDir
  #define OutputDir "."
#endif
#ifndef OutputName
  #define OutputName "easy_mam-" + AppVersion + "-windows-x64-setup"
#endif

#define AppName "Easy MAM"
#define AppExe "easy_mam.exe"

[Setup]
; Never change AppId: Windows uses it to find the installed app for upgrades and uninstall.
AppId={{DD295520-D08B-4434-B01A-7FDAC069CDE4}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Easy MAM
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Windows 10 1809 or later (Cloud Files API).
MinVersion=10.0.17763
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
; Offers to close a running Easy MAM (also the one in the tray) before files are replaced or removed.
CloseApplications=yes
RestartApplications=no
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#AppDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; An upgrade replaces the bundled assets completely (no stale files from older versions).
Type: filesandordirs; Name: "{app}\data"

[Registry]
; easymam://, where the browser returns a sign-in (the app also registers it for the current
; user whenever it starts; --uninstall-cleanup removes that copy).
Root: HKA; Subkey: "Software\Classes\easymam"; ValueType: string; ValueName: ""; ValueData: "URL:Easy MAM"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\easymam"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\easymam\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#AppExe},0"
Root: HKA; Subkey: "Software\Classes\easymam\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Removes the Easy MAM folder and its entry in File Explorer's sidebar, and the app's own
; easymam:// registration.
Filename: "{app}\{#AppExe}"; Parameters: "--uninstall-cleanup"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveCloudFolder"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"
