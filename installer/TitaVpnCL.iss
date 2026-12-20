; TitaVpnCL installer script (Inno Setup 7)
; Build: "C:\Program Files\Inno Setup 7\ISCC.exe" installer\TitaVpnCL.iss

#define AppName "TitaVpnCL"
#define AppVersion "1.0.7"
#define AppExe "TitaVpnCL.exe"
#define SourceDir "..\dist\TitaVpnCL-1.0.7-windows-x64"

[Setup]
AppId={{A7F3E2B1-9C4D-4E8A-B6F2-1D5C8E7A3B90}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName}
AppPublisher={#AppName}
AppComments=VPN-клиент для Windows
AppCopyright=© 2026 {#AppName}
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableWelcomePage=no
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=TitaVpnCL-Setup
SetupIconFile=assets\penguin.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern dark polar includetitlebar
WizardImageFile=assets\wizard-100.bmp,assets\wizard-125.bmp,assets\wizard-150.bmp,assets\wizard-175.bmp,assets\wizard-200.bmp
WizardSmallImageFile=assets\small-100.bmp,assets\small-125.bmp,assets\small-150.bmp,assets\small-175.bmp,assets\small-200.bmp
WizardImageStretch=no
WizardImageBackColor=$0020120A
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
AllowNoIcons=yes
SetupLogging=yes
VersionInfoVersion=1.0.7.0
VersionInfoCompany={#AppName}
VersionInfoDescription={#AppName} Setup
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppVersion}
VersionInfoCopyright=© 2026 {#AppName}

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]
russian.WelcomeLabel1=Добро пожаловать в TitaVpnCL
russian.WelcomeLabel2=TitaVpnCL — VPN-клиент для ваших собственных серверов.%n%nВнутри Xray-core и sing-box: VLESS, Reality, Hysteria2, TUIC, WireGuard и подписки. На Windows приложение поднимает локальный прокси и автоматически включает системный прокси.
russian.FinishedHeadingLabel=Готово — TitaVpnCL установлен
russian.FinishedLabel=TitaVpnCL установлен на компьютер.%n%nНажмите «+» на главной и добавьте ссылку или подписку. Для TUN-режима запускайте приложение от имени администратора.
russian.SelectDirDesc=Куда установить TitaVpnCL?
russian.SelectDirLabel3=Программа будет установлена в следующую папку. Чтобы выбрать другую, нажмите «Обзор».
russian.SelectTasksDesc=Какие ярлыки создать?
russian.ReadyLabel2a=Нажмите «Установить», чтобы начать установку, или «Назад», чтобы проверить настройки.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Res: Integer;
begin
  if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    Res := MsgBox(
      'Удалить также профили, подписки и настройки TitaVpnCL?',
      mbConfirmation, MB_YESNO);
    if Res = IDYES then
    begin
      DelTree(ExpandConstant('{userappdata}\com.titavpncl'), True, True, True);
      DelTree(ExpandConstant('{userappdata}\TitaVpnCL'), True, True, True);
    end;
  end;
end;
