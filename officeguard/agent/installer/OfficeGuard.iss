; OfficeGuard Windows agent installer (Inno Setup 6)
; Interactive:  OfficeGuard-Setup.exe   (asks for server address and enrollment token)
; Silent / mass deployment (GPO, Intune, RMM):
;   OfficeGuard-Setup.exe /VERYSILENT /SERVER=https://og.company.com /TOKEN=xxxx [/EMPLOYEE="Sara Khan"]

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{8A3C6D7E-4B1F-4E52-9F0A-0FF1CE6A4D01}
AppName=OfficeGuard Agent
AppVersion={#AppVersion}
AppPublisher=OfficeGuard
DefaultDirName={autopf}\OfficeGuard
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=OfficeGuard-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName=OfficeGuard Agent
CloseApplications=no

[Files]
Source: "..\dist\officeguard\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "register-task.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Dirs]
Name: "{commonappdata}\OfficeGuard"

[Run]
; lock the data folder: only SYSTEM and Administrators (holds the device key)
Filename: "icacls.exe"; Parameters: """{commonappdata}\OfficeGuard"" /inheritance:r /grant:r *S-1-5-18:(OI)(CI)F *S-1-5-32-544:(OI)(CI)F"; Flags: runhidden waituntilterminated
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\register-task.ps1"" -Exe ""{app}\officeguard.exe"""; Flags: runhidden waituntilterminated; StatusMsg: "Starting OfficeGuard..."

[UninstallRun]
Filename: "schtasks.exe"; Parameters: "/End /TN OfficeGuard"; Flags: runhidden; RunOnceId: "EndTask"
Filename: "schtasks.exe"; Parameters: "/Delete /F /TN OfficeGuard"; Flags: runhidden; RunOnceId: "DelTask"
Filename: "taskkill.exe"; Parameters: "/F /IM officeguard.exe"; Flags: runhidden; RunOnceId: "Kill"
Filename: "{app}\officeguard.exe"; Parameters: "cleanup"; Flags: runhidden; RunOnceId: "CleanHosts"

[UninstallDelete]
Type: filesandordirs; Name: "{commonappdata}\OfficeGuard"

[Code]
var
  ServerPage: TInputQueryWizardPage;

function JsonEscape(S: String): String;
begin
  StringChangeEx(S, '\', '\\', True);
  StringChangeEx(S, '"', '\"', True);
  Result := S;
end;

function ConfigPath: String;
begin
  Result := ExpandConstant('{commonappdata}\OfficeGuard\config.json');
end;

procedure InitializeWizard;
begin
  ServerPage := CreateInputQueryPage(wpWelcome, 'Connect to your OfficeGuard server',
    'Copy these from the dashboard: Settings > Add a Windows device.',
    'This computer will be monitored according to your company IT policy. The employee is shown a notice.');
  ServerPage.Add('Server address (e.g. https://officeguard.company.com):', False);
  ServerPage.Add('Enrollment token:', False);
  ServerPage.Add('Employee name (optional):', False);
  ServerPage.Values[0] := ExpandConstant('{param:SERVER|}');
  ServerPage.Values[1] := ExpandConstant('{param:TOKEN|}');
  ServerPage.Values[2] := ExpandConstant('{param:EMPLOYEE|}');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = ServerPage.ID then begin
    if (Pos('http://', Lowercase(ServerPage.Values[0])) <> 1) and (Pos('https://', Lowercase(ServerPage.Values[0])) <> 1) then begin
      MsgBox('Server address must start with http:// or https://', mbError, MB_OK);
      Result := False;
    end else if Length(Trim(ServerPage.Values[1])) < 10 then begin
      MsgBox('Please paste the enrollment token from the dashboard.', mbError, MB_OK);
      Result := False;
    end;
  end;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  { upgrades keep the existing config }
  Result := (PageID = ServerPage.ID) and FileExists(ConfigPath) and (ExpandConstant('{param:SERVER|}') = '');
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Json: String;
begin
  if (CurStep = ssPostInstall) and (ServerPage.Values[0] <> '') then begin
    Json := '{' + #13#10 +
      '  "server": "' + JsonEscape(Trim(ServerPage.Values[0])) + '",' + #13#10 +
      '  "enroll_token": "' + JsonEscape(Trim(ServerPage.Values[1])) + '",' + #13#10 +
      '  "employee_name": "' + JsonEscape(Trim(ServerPage.Values[2])) + '",' + #13#10 +
      '  "interval_seconds": 5,' + #13#10 +
      '  "sync_seconds": 30' + #13#10 + '}';
    ForceDirectories(ExpandConstant('{commonappdata}\OfficeGuard'));
    SaveStringToFile(ConfigPath, Json, False);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  { the [Run] ordering above writes config before the task starts, so nothing else needed here }
end;
