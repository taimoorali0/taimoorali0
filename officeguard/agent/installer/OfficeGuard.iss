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

{ value of "key" in our simple config.json (used to pre-fill the page on re-install) }
function JsonValue(const Json, Key: String): String;
var
  P: Integer;
  S: String;
begin
  Result := '';
  P := Pos('"' + Key + '"', Json);
  if P = 0 then Exit;
  S := Copy(Json, P + Length(Key) + 2, Length(Json));
  P := Pos('"', S);
  if P = 0 then Exit;
  S := Copy(S, P + 1, Length(S));
  P := Pos('"', S);
  if P > 0 then Result := Copy(S, 1, P - 1);
  StringChangeEx(Result, '\\', '\', True);
end;

{ people paste the browser address: "192.168.100.21:8090/#overview" -> "http://192.168.100.21:8090" }
function CleanServer(S: String): String;
var
  P: Integer;
begin
  S := Trim(S);
  P := Pos('#', S); if P > 0 then S := Copy(S, 1, P - 1);
  P := Pos('?', S); if P > 0 then S := Copy(S, 1, P - 1);
  S := Trim(S);
  if (S <> '') and (Pos('://', S) = 0) then S := 'http://' + S;
  StringChangeEx(S, '/download/OfficeGuard-Setup.exe', '', True);
  StringChangeEx(S, '/index.html', '', True);
  while (Length(S) > 0) and (S[Length(S)] = '/') do S := Copy(S, 1, Length(S) - 1);
  Result := S;
end;

function Http(const Method, Url, Body: String; var Status: Integer; var Text: String): Boolean;
var
  Req: Variant;
begin
  Result := False;
  Status := 0;
  try
    Req := CreateOleObject('WinHttp.WinHttpRequest.5.1');
    Req.SetTimeouts(5000, 5000, 10000, 10000);
    Req.Open(Method, Url, False);
    Req.SetRequestHeader('Content-Type', 'application/json');
    Req.Send(Body);
    Status := Req.Status;
    Text := Req.ResponseText;
    Result := True;
  except
    Text := GetExceptionMessage;
  end;
end;

{ checks the address and token before installing, with a clear message for each problem }
function TestConnection(const Server, Token: String): Boolean;
var
  Status: Integer;
  Text, Company: String;
begin
  Result := False;
  WizardForm.NextButton.Enabled := False;
  try
    if not Http('GET', Server + '/api/health', '', Status, Text) then begin
      MsgBox('Cannot reach ' + Server + #13#10#13#10 +
        'Check that:' + #13#10 +
        '  - this laptop is on the office network (or the server is reachable from the internet)' + #13#10 +
        '  - the address is exactly the one you open the dashboard with, including the port' + #13#10 +
        '    (for example http://192.168.100.21:8090)' + #13#10 +
        '  - you can open that address in a browser on THIS laptop' + #13#10#13#10 +
        'Details: ' + Text, mbError, MB_OK);
      Exit;
    end;
    if (Status <> 200) or (Pos('"status"', Text) = 0) then begin
      MsgBox('The address ' + Server + ' answered, but it is not the OfficeGuard server ' +
        '(another website, or the wrong port answered: HTTP ' + IntToStr(Status) + ').' + #13#10#13#10 +
        'Use the exact address shown in the dashboard under Settings > Add a Windows device, ' +
        'including the port (for example http://192.168.100.21:8090).', mbError, MB_OK);
      Exit;
    end;
    Http('POST', Server + '/api/agent/check-token', '{"enroll_token": "' + JsonEscape(Token) + '"}', Status, Text);
    if Status = 401 then begin
      MsgBox('The server is OK, but the enrollment token is wrong.' + #13#10#13#10 +
        'Copy it again from the dashboard: Settings > Add a Windows device > Copy token. ' +
        '(If someone clicked "Generate new token", the old one stops working.)', mbError, MB_OK);
      Exit;
    end;
    if Status <> 200 then begin
      MsgBox('The server could not check the token (HTTP ' + IntToStr(Status) + '). ' +
        'Update the OfficeGuard server, or try again in a minute.' + #13#10#13#10 + Text, mbError, MB_OK);
      Exit;
    end;
    Company := JsonValue(Text, 'company');
    Result := True;
    MsgBox('Connected to ' + Company + '.' + #13#10 + 'Click Install - the laptop appears in the dashboard within a minute.',
      mbInformation, MB_OK);
  finally
    WizardForm.NextButton.Enabled := True;
  end;
end;

procedure InitializeWizard;
var
  Old: AnsiString;
begin
  ServerPage := CreateInputQueryPage(wpWelcome, 'Connect to your OfficeGuard server',
    'Copy these from the dashboard: Settings > Add a Windows device.',
    'This computer will be monitored according to your company IT policy. The employee is shown a notice.');
  ServerPage.Add('Server address, exactly as you open the dashboard (e.g. http://192.168.100.21:8090):', False);
  ServerPage.Add('Enrollment token:', False);
  ServerPage.Add('Employee name (optional):', False);
  ServerPage.Values[0] := ExpandConstant('{param:SERVER|}');
  ServerPage.Values[1] := ExpandConstant('{param:TOKEN|}');
  ServerPage.Values[2] := ExpandConstant('{param:EMPLOYEE|}');
  { re-install: show what is saved now so a wrong address can be fixed }
  if (ServerPage.Values[0] = '') and LoadStringFromFile(ConfigPath, Old) then begin
    ServerPage.Values[0] := JsonValue(String(Old), 'server');
    ServerPage.Values[1] := JsonValue(String(Old), 'enroll_token');
    ServerPage.Values[2] := JsonValue(String(Old), 'employee_name');
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = ServerPage.ID then begin
    ServerPage.Values[0] := CleanServer(ServerPage.Values[0]);
    ServerPage.Values[1] := Trim(ServerPage.Values[1]);
    if (Pos('http://', Lowercase(ServerPage.Values[0])) <> 1) and (Pos('https://', Lowercase(ServerPage.Values[0])) <> 1) then begin
      MsgBox('Please enter the server address, for example http://192.168.100.21:8090', mbError, MB_OK);
      Result := False;
    end else if Length(ServerPage.Values[1]) < 10 then begin
      MsgBox('Please paste the enrollment token from the dashboard.', mbError, MB_OK);
      Result := False;
    end else if not WizardSilent then
      { silent installs (GPO/Intune) never stop here: the agent keeps retrying until the server is reachable }
      Result := TestConnection(ServerPage.Values[0], ServerPage.Values[1]);
  end;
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
