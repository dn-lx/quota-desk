Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "nsDialogs.nsh"
!include "x64.nsh"

!ifndef PRODUCT
  !define PRODUCT "Quota Desk"
!endif
!define APPICON "$INSTDIR\icons\QuotaDesk-${VERSION}.ico"
!define PRIVACY "https://github.com/dn-lx/quota-desk/blob/main/docs/PRIVACY.md"
!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT}"
Name "${PRODUCT}"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\${PRODUCT}"
InstallDirRegKey HKCU "${UNINSTALL}" "InstallLocation"
RequestExecutionLevel user
SetCompressor zlib
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${PRODUCT}"
VIAddVersionKey "FileDescription" "${PRODUCT} setup"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"

!define MUI_ICON "${STAGE}\widget\tauri\src-tauri\icons\icon.ico"
!define MUI_UNICON "${STAGE}\widget\tauri\src-tauri\icons\icon.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${ART}\side.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${ART}\side.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${ART}\header.bmp"
!define MUI_HEADERIMAGE_UNBITMAP "${ART}\header.bmp"
!define MUI_FINISHPAGE_RUN "$INSTDIR\Quota Desk.exe"
!insertmacro MUI_PAGE_WELCOME
Page custom PrivacyPage PrivacyPageLeave
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "Quota Desk requires 64-bit Windows 11." /SD IDOK
    Abort
  ${EndIf}
  SetRegView 64
  ReadRegStr $0 HKLM "SOFTWARE\Microsoft\Windows NT\CurrentVersion" "CurrentBuildNumber"
  ${If} $0 < 22000
    MessageBox MB_ICONSTOP "Quota Desk requires 64-bit Windows 11." /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

; Empty until the privacy page is shown, so a silent installation or update leaves the choices alone.
Var Updates
Var Incidents
Var UpdatesBox
Var IncidentsBox

!macro SetupChoices ARGUMENTS
  InitPluginsDir
  File "/oname=$PLUGINSDIR\Setup-Choices.ps1" "${__FILEDIR__}\Setup-Choices.ps1"
  nsExec::Exec '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PLUGINSDIR\Setup-Choices.ps1" ${ARGUMENTS}'
  Pop $0
!macroend

Function PrivacyPage
  ${If} $Updates == ""
    !insertmacro SetupChoices ""
    StrCpy $Updates 1
    StrCpy $Incidents 1
    ${If} $0 == 10
    ${OrIf} $0 == 12
      StrCpy $Updates 0
    ${EndIf}
    ${If} $0 == 10
    ${OrIf} $0 == 11
      StrCpy $Incidents 0
    ${EndIf}
  ${EndIf}
  !insertmacro MUI_HEADER_TEXT "Privacy" "What Quota Desk reads and sends."
  nsDialogs::Create 1018
  Pop $0
  ${NSD_CreateLabel} 0 0 100% 50u "Quota Desk has no account, server or tracking of its own. To show your usage, it asks your AI providers' own programs on this computer and never opens their saved sign-ins. Codex, Claude, Antigravity and GitHub Copilot are on at first. You can change this in Settings, under Providers.$\r$\n$\r$\nOpening a provider's details also downloads public price lists."
  Pop $0
  ${NSD_CreateLink} 0 54u 100% 10u "Read the privacy policy"
  Pop $0
  ${NSD_OnClick} $0 OpenPrivacyPolicy
  ${NSD_CreateCheckbox} 0 74u 100% 10u "Install &updates automatically"
  Pop $UpdatesBox
  ${NSD_CreateLabel} 12u 85u 95% 10u "Asks GitHub for a new version every hour."
  Pop $0
  ${NSD_CreateCheckbox} 0 100u 100% 10u "Show provider &incidents"
  Pop $IncidentsBox
  ${NSD_CreateLabel} 12u 111u 95% 10u "Reads the public status pages of Claude, OpenAI and GitHub."
  Pop $0
  ${NSD_SetState} $UpdatesBox $Updates
  ${NSD_SetState} $IncidentsBox $Incidents
  nsDialogs::Show
FunctionEnd

Function PrivacyPageLeave
  ${NSD_GetState} $UpdatesBox $Updates
  ${NSD_GetState} $IncidentsBox $Incidents
FunctionEnd

Function OpenPrivacyPolicy
  ExecShell "open" "${PRIVACY}"
FunctionEnd

!macro StopQuotaDesk
  InitPluginsDir
  ClearErrors
  SetOutPath "$PLUGINSDIR"
  File "${__FILEDIR__}\Stop-QuotaDesk.ps1"
  IfErrors stop_quota_desk_failed
  System::Call 'kernel32::SetEnvironmentVariableW(w "QUOTA_DESK_DIR", w "$INSTDIR") i.r0'
  StrCmp $0 "0" stop_quota_desk_failed
  ; Sysnative lets the 32-bit installer launch 64-bit Windows PowerShell.
  nsExec::Exec '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "$PLUGINSDIR\Stop-QuotaDesk.ps1"'
  Pop $0
  StrCmp $0 "0" stop_quota_desk_done
stop_quota_desk_failed:
  MessageBox MB_ICONSTOP "Close Quota Desk and run setup again." /SD IDOK
  SetErrorLevel 2
  Abort
stop_quota_desk_done:
!macroend

Section "Quota Desk" MainFiles
  SectionIn RO
  SetShellVarContext current
  ; Edge Update registers Evergreen WebView2 under the 32-bit view on x64.
  SetRegView 32
  ReadRegStr $0 HKLM "SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" "pv"
  ${If} $0 == ""
  ${OrIf} $0 == "0.0.0.0"
    ReadRegStr $0 HKCU "SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}" "pv"
  ${EndIf}
  ${If} $0 == ""
  ${OrIf} $0 == "0.0.0.0"
    InitPluginsDir
    SetOutPath "$PLUGINSDIR"
    File /oname=WebView2Setup.exe "${WEBVIEW}"
    ExecWait '"$PLUGINSDIR\WebView2Setup.exe" /silent /install' $1
    ${If} $1 != 0
      SetErrorLevel $1
      MessageBox MB_ICONSTOP "WebView2 setup could not finish (error $1). Connect to the internet and run setup again." /SD IDOK
      Abort
    ${EndIf}
  ${EndIf}
  !insertmacro StopQuotaDesk
  SetOutPath "$INSTDIR"
  RMDir /r "$INSTDIR\editions\winui"
  RMDir /r "$INSTDIR\widget\wpf"
  Delete "$INSTDIR\widget\Start-Wpf.ps1"
  RMDir /r "$INSTDIR\runtime\node_modules"
  RMDir /r "$INSTDIR\widget\logos"
  RMDir /r "$INSTDIR\icons"
  SetOverwrite on
  ; NSIS flags a skipped write, including the default Ignore response in silent mode.
  AllowSkipFiles on
  ClearErrors
  File /r "${STAGE}\*"
  IfErrors 0 files_copied
  MessageBox MB_ICONSTOP "Setup could not write all Quota Desk files. Close Quota Desk and run setup again." /SD IDOK
  SetErrorLevel 2
  Abort
files_copied:
  ${If} $Updates != ""
    !insertmacro SetupChoices "-Updates $Updates -Incidents $Incidents"
    ${If} $0 != 0
      MessageBox MB_ICONEXCLAMATION "Setup could not save your privacy choices. Set them in Quota Desk, in Settings under Desktop." /SD IDOK
    ${EndIf}
  ${EndIf}
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayName" "${PRODUCT}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayIcon" "${APPICON}"
  WriteRegStr HKCU "${UNINSTALL}" "Publisher" "dn-lx"
  WriteRegStr HKCU "${UNINSTALL}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL}" "NoRepair" 1
  Delete "$SMPROGRAMS\${PRODUCT}.lnk"
  CreateShortcut "$SMPROGRAMS\${PRODUCT}.lnk" "$INSTDIR\Quota Desk.exe" "" "${APPICON}"
  ; Shortcuts the user already has are rewritten so they drop the previous icon.
  IfFileExists "$DESKTOP\${PRODUCT}.lnk" 0 +2
  CreateShortcut "$DESKTOP\${PRODUCT}.lnk" "$INSTDIR\Quota Desk.exe" "" "${APPICON}"
  IfFileExists "$QUICKLAUNCH\User Pinned\TaskBar\${PRODUCT}.lnk" 0 +2
  CreateShortcut "$QUICKLAUNCH\User Pinned\TaskBar\${PRODUCT}.lnk" "$INSTDIR\Quota Desk.exe" "" "${APPICON}"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'
SectionEnd

Section /o "Desktop shortcut"
  CreateShortcut "$DESKTOP\${PRODUCT}.lnk" "$INSTDIR\Quota Desk.exe" "" "${APPICON}"
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  SetRegView 32
  !insertmacro StopQuotaDesk
  Delete "$DESKTOP\${PRODUCT}.lnk"
  Delete "$SMPROGRAMS\${PRODUCT}.lnk"
  DeleteRegKey HKCU "${UNINSTALL}"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${PRODUCT}"
  ; Windows can keep the file of a program that just closed locked for a moment, so try for up to 10 seconds.
  ${For} $0 1 20
    ClearErrors
    RMDir /r "$INSTDIR\icons"
    RMDir /r "$INSTDIR\widget"
    RMDir /r "$INSTDIR\editions"
    RMDir /r "$INSTDIR\scripts"
    RMDir /r "$INSTDIR\runtime"
    Delete "$INSTDIR\Quota Desk.exe"
    Delete "$INSTDIR\LICENSE"
    Delete "$INSTDIR\Uninstall.exe"
    ${IfNot} ${Errors}
      ${Break}
    ${EndIf}
    Sleep 500
  ${Next}
  RMDir "$INSTDIR"
SectionEnd
