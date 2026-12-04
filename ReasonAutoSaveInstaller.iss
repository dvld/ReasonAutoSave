[Setup]
AppName=Reason Auto-Save & Backup
AppVersion=1.0
DefaultDirName={autopf}\ReasonAutoSave
DefaultGroupName=Reason Auto-Save
OutputBaseFilename=ReasonAutoSave_Setup
Compression=lzma2
SolidCompression=yes
PrivilegesRequired=admin
; Uncomment the line below once you convert your logo PNG to ReasonAutoSave.ico
; SetupIconFile=ReasonAutoSave.ico

[Files]
Source: "ReasonAutoSave.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Reason Auto-Save"; Filename: "{app}\ReasonAutoSave.exe"
Name: "{group}\Edit Settings (settings.ini)"; Filename: "notepad.exe"; Parameters: """{app}\settings.ini"""
Name: "{group}\Uninstall Reason Auto-Save"; Filename: "{uninstallexe}"

[INI]
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "ProjectRootFolder"; String: "{code:GetProjectsDir}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "BackupSubfolderName"; String: "{code:GetBackupSubfolder}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "SaveIntervalSeconds"; String: "{code:GetSaveInterval}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "MaxBackupsPerSong"; String: "{code:GetMaxBackups}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "ShowTooltip"; String: "{code:GetShowTooltip}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "TooltipType"; String: "{code:GetTooltipType}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "BannerPosition"; String: "{code:GetBannerPosition}"
Filename: "{app}\settings.ini"; Section: "Settings"; Key: "BannerDurationMs"; String: "{code:GetBannerDuration}"

[Run]
Filename: "{app}\ReasonAutoSave.exe"; Description: "Launch Reason Auto-Save now"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/F /IM ReasonAutoSave.exe"; Flags: runhidden; RunOnceId: "KillApp"
Filename: "schtasks.exe"; Parameters: "/Delete /TN ""ReasonAutoSave"" /F"; Flags: runhidden; RunOnceId: "DelTask"

[UninstallDelete]
Type: files; Name: "{app}\settings.ini"
Type: dirifempty; Name: "{app}"

[Code]
var
  ProjectsDirPage: TInputDirWizardPage;
  BackupSettingsPage: TInputQueryWizardPage;
  NotifStylePage: TInputOptionWizardPage;
  BannerPosPage: TInputOptionWizardPage;

procedure InitializeWizard;
begin
  ProjectsDirPage := CreateInputDirPage(wpSelectDir,
    'Select Reason Projects Folder',
    'Where are your .reason project files stored?',
    'Select the root folder where you save your Reason songs, then click Next.',
    False, '');
  ProjectsDirPage.Add('');
  ProjectsDirPage.Values[0] := ExpandConstant('{userdocs}\..\Music\Reason Studios\Projects');

  BackupSettingsPage := CreateInputQueryPage(ProjectsDirPage.ID,
    'Auto-Save & Backup Settings',
    'Customize save timing, backup retention, and folder naming.',
    'Enter your preferred values below, then click Next.');
  BackupSettingsPage.Add('Auto-Save Interval (in seconds):', False);
  BackupSettingsPage.Add('Maximum Rolling Backups per Song:', False);
  BackupSettingsPage.Add('Backup Subfolder Name:', False);
  BackupSettingsPage.Add('Notification Duration (in milliseconds):', False);
  BackupSettingsPage.Values[0] := '180';
  BackupSettingsPage.Values[1] := '20';
  BackupSettingsPage.Values[2] := '_Reason_AutoBackups';
  BackupSettingsPage.Values[3] := '3000';

  NotifStylePage := CreateInputOptionPage(BackupSettingsPage.ID,
    'Notification Style',
    'Choose how status alerts appear when Reason saves or pauses.',
    'Select one notification style below, then click Next.',
    True, False);
  NotifStylePage.Add('Color-Coded Banner (Gui - Recommended)');
  NotifStylePage.Add('Windows Toast Notification (TrayTip)');
  NotifStylePage.Add('Classic Small Tooltip (ToolTip)');
  NotifStylePage.Add('Disable All Notifications');
  NotifStylePage.SelectedValueIndex := 0;

  BannerPosPage := CreateInputOptionPage(NotifStylePage.ID,
    'Notification Screen Position',
    'Choose where on-screen banners appear.',
    'Select your preferred screen position, then click Next.',
    True, False);
  BannerPosPage.Add('Bottom Right');
  BannerPosPage.Add('Bottom Left');
  BannerPosPage.Add('Top Right');
  BannerPosPage.Add('Top Left');
  BannerPosPage.Add('Top Center');
  BannerPosPage.Add('Center');
  BannerPosPage.SelectedValueIndex := 0;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if (PageID = BannerPosPage.ID) and (NotifStylePage.SelectedValueIndex <> 0) then
    Result := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ActualExePath, PsCmd: String;
  ResultCode: Integer;
begin
  if CurStep = ssPostInstall then
  begin
    ActualExePath := ExpandConstant('{app}\ReasonAutoSave.exe');

    PsCmd :=
      '-NoProfile -ExecutionPolicy Bypass -Command "' +
      '$action = New-ScheduledTaskAction -Execute ''' + ActualExePath + '''; ' +
      '$trigger = New-ScheduledTaskTrigger -AtLogOn; ' +
      '$principal = New-ScheduledTaskPrincipal -GroupId ''BUILTIN\Administrators'' -RunLevel Highest; ' +
      '$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -DontStopOnIdleEnd -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Seconds 0); ' +
      'Register-ScheduledTask -TaskName ''ReasonAutoSave'' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force"';

    if not Exec('powershell.exe', PsCmd, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) or (ResultCode <> 0) then
      MsgBox('Failed to create scheduled task. Exit code: ' + IntToStr(ResultCode), mbError, MB_OK);
  end;
end;

function GetProjectsDir(Param: String): String;
begin
  Result := ProjectsDirPage.Values[0];
end;

function GetSaveInterval(Param: String): String;
begin
  Result := BackupSettingsPage.Values[0];
end;

function GetMaxBackups(Param: String): String;
begin
  Result := BackupSettingsPage.Values[1];
end;

function GetBackupSubfolder(Param: String): String;
begin
  Result := BackupSettingsPage.Values[2];
end;

function GetBannerDuration(Param: String): String;
begin
  Result := BackupSettingsPage.Values[3];
end;

function GetShowTooltip(Param: String): String;
begin
  if NotifStylePage.SelectedValueIndex = 3 then
    Result := '0'
  else
    Result := '1';
end;

function GetTooltipType(Param: String): String;
begin
  case NotifStylePage.SelectedValueIndex of
    0: Result := 'Gui';
    1: Result := 'TrayTip';
    2: Result := 'ToolTip';
  else
    Result := 'Gui';
  end;
end;

function GetBannerPosition(Param: String): String;
begin
  case BannerPosPage.SelectedValueIndex of
    0: Result := 'BottomRight';
    1: Result := 'BottomLeft';
    2: Result := 'TopRight';
    3: Result := 'TopLeft';
    4: Result := 'TopCenter';
    5: Result := 'Center';
  else
    Result := 'BottomRight';
  end;
end;
