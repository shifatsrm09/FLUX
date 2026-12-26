!include "WinMessages.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"

!define /file VERSION "..\VERSION.txt"

!ifndef APPDIR
  !define APPDIR "..\dist\FLUX-${VERSION}"
!endif
!ifndef OUTDIR
  !define OUTDIR "..\dist\Release-v${VERSION}"
!endif
!ifndef BINDIR
  !define BINDIR "..\build\Release"
!endif

; General — Discord-style per-user zero-click setup:
; - CRCCheck off: eliminates the classic Windows "Verifying installer: XX%" dialog
; - SilentInstall silent: suppresses NSIS's default #32770 extracting dialog completely
; - FluxSetupSplash.exe renders the exact 300x350 rounded dark Discord-style card at 60 FPS
Name "FLUX"
Caption "FLUX Setup"
OutFile "${OUTDIR}\FLUX-${VERSION}-Setup.exe"
Unicode True
CRCCheck off
SilentInstall silent
InstallDir "$LOCALAPPDATA\FLUX"
InstallDirRegKey HKCU "Software\FLUX" "Install_Dir"
RequestExecutionLevel user
AutoCloseWindow true
ShowInstDetails nevershow
XPStyle on
BrandingText " "

; Branding and icons
Icon "..\resources\flux.ico"
UninstallIcon "..\resources\flux.ico"

; Uninstaller Pages
UninstPage uninstConfirm
UninstPage instfiles

; Language
LoadLanguageFile "${NSISDIR}\Contrib\Language files\English.nlf"

; Version Info
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1033 "ProductName" "FLUX"
VIAddVersionKey /LANG=1033 "Comments" "Internal Media Streaming Client"
VIAddVersionKey /LANG=1033 "CompanyName" "FLUX"
VIAddVersionKey /LANG=1033 "LegalCopyright" "FLUX"
VIAddVersionKey /LANG=1033 "FileDescription" "FLUX Setup"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}.0"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}.0"

Var NoGuiMode
Var ProgressFile

Function WriteProgress
    Exch $R8
    StrCmp $NoGuiMode "1" wp_done
    ClearErrors
    FileOpen $9 "$ProgressFile" w
    IfErrors wp_done
    FileWrite $9 "$R8$\r$\n"
    FileClose $9
    wp_done:
    Pop $R8
FunctionEnd

!macro WriteProgress TEXT
    Push "${TEXT}"
    Call WriteProgress
!macroend

Function .onInit
    StrCpy $NoGuiMode "0"
    ${GetParameters} $R0

    ClearErrors
    ${GetOptions} $R0 "/NOGUI" $R1
    IfErrors +2
    StrCpy $NoGuiMode "1"

    ClearErrors
    ${GetOptions} $R0 "/S" $R1
    IfErrors +2
    StrCpy $NoGuiMode "1"

    StrCmp $NoGuiMode "1" skip_splash

    ; Interactive install: preserve existing per-user install location if set
    ReadRegStr $0 HKCU "Software\FLUX" "Install_Dir"
    StrCmp $0 "" +2
    StrCpy $INSTDIR $0

    ; Extract and launch the 60 FPS Discord-style setup splash popup
    InitPluginsDir
    StrCpy $ProgressFile "$PLUGINSDIR\progress.txt"
    !insertmacro WriteProgress "5|CHECKING FOR UPDATES..."

    SetOutPath "$PLUGINSDIR"
    File "${BINDIR}\FluxSetupSplash.exe"
    Exec '"$PLUGINSDIR\FluxSetupSplash.exe" "$ProgressFile" "${VERSION}"'

    skip_splash:
FunctionEnd

Section "FLUX" SecMain
    SectionIn RO

    ; /NOGUI is used by the updater and by the verified child installer.
    ; Ordinary installs (including /S) select their package before writing any files.
    ${GetParameters} $R0
    ClearErrors
    ${GetOptions} $R0 "/NOGUI" $R1
    IfErrors check_latest bundled
    check_latest:
    InitPluginsDir
    SetOutPath "$PLUGINSDIR"
    File "check-latest.ps1"
    nsExec::ExecToStack '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\check-latest.ps1" -BundledVersion "${VERSION}"'
    Pop $0
    Pop $1
    StrCmp $0 "20" verification_failed
    StrCmp $0 "10" 0 bundled
    !insertmacro WriteProgress "35|INSTALLING LATEST VERSION..."
    ClearErrors
    ExecWait '"$PLUGINSDIR\latest.exe" /S /NOGUI /D=$INSTDIR' $0
    IfErrors install_failed
    StrCmp $0 "0" launch install_failed

    verification_failed:
    MessageBox MB_OK|MB_ICONSTOP "The latest FLUX installer could not be verified. Please download it again from the official release page." /SD IDOK
    SetErrorLevel 1
    Quit
    install_failed:
    MessageBox MB_OK|MB_ICONSTOP "The latest FLUX installer could not complete installation." /SD IDOK
    SetErrorLevel 1
    Quit

    bundled:

    !insertmacro WriteProgress "20|INSTALLING UPDATE 1 OF 1"

    ; Close any running FLUX instance so files are unlocked
    nsExec::ExecToStack 'taskkill /F /IM FLUX.exe'

    !insertmacro WriteProgress "35|INSTALLING UPDATE 1 OF 1"
    SetOutPath "$INSTDIR"
    File /r /x "flux_test_*.exe" /x "FLUX.exe.639286171945295406" /x "FLUX.exe.running" /x "*.lib" /x "*.exp" "${APPDIR}\*.*"

    ; Write uninstaller
    !insertmacro WriteProgress "88|INSTALLING UPDATE 1 OF 1"
    WriteUninstaller "$INSTDIR\Uninstall.exe"

    ; Per-user Registry keys (no admin elevation required)
    WriteRegStr HKCU "Software\FLUX" "Install_Dir" "$INSTDIR"

    ; Windows Installed Apps / Add or Remove Programs (per-user)
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "DisplayName" "FLUX"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "DisplayVersion" "${VERSION}"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "Publisher" "FLUX"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "DisplayIcon" "$INSTDIR\resources\flux.ico"
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "UninstallString" '"$INSTDIR\Uninstall.exe"'
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "InstallLocation" "$INSTDIR"
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "NoModify" 1
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX" "NoRepair" 1
    ; Zero Windows startup delay policy for instant boot
    WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" "StartupDelayInMSec" 0

    ; Shortcuts
    !insertmacro WriteProgress "94|INSTALLING UPDATE 1 OF 1"
    CreateDirectory "$SMPROGRAMS\FLUX"
    CreateShortcut "$SMPROGRAMS\FLUX\FLUX.lnk" "$INSTDIR\FLUX.exe" "" "$INSTDIR\resources\flux.ico" 0
    CreateShortcut "$SMPROGRAMS\FLUX\Uninstall FLUX.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\Uninstall.exe" 0
    CreateShortcut "$DESKTOP\FLUX.lnk" "$INSTDIR\FLUX.exe" "" "$INSTDIR\resources\flux.ico" 0

    launch:
    StrCmp $NoGuiMode "1" skip_launch
    !insertmacro WriteProgress "100|STARTING..."
    SetOutPath "$INSTDIR"
    System::Call 'kernel32::GetCurrentProcessId() i.r0'
    System::Call 'kernel32::CreateEventW(p 0, i 1, i 0, w "Local\FLUX.Ready.$0") p.r1'
    ClearErrors
    Exec '"$INSTDIR\FLUX.exe" --setup-pid=$0'
    IfErrors launch_failed
    ; Keep the native splash until the new main window has rendered its first frame.
    System::Call 'kernel32::WaitForSingleObject(p r1, i 60000) i.r2'
    System::Call 'kernel32::CloseHandle(p r1)'
    !insertmacro WriteProgress "DONE|STARTING..."
    Sleep 550
    Goto skip_launch
    launch_failed:
    System::Call 'kernel32::CloseHandle(p r1)'
    MessageBox MB_OK|MB_ICONSTOP "FLUX was installed but could not be launched." /SD IDOK
    SetErrorLevel 1
    skip_launch:
SectionEnd

Section "Uninstall"
    nsExec::ExecToStack 'taskkill /F /IM FLUX.exe'

    ; Remove Shortcuts
    Delete "$DESKTOP\FLUX.lnk"
    Delete "$SMSTARTUP\FLUX.lnk"
    Delete "$SMPROGRAMS\FLUX\FLUX.lnk"
    Delete "$SMPROGRAMS\FLUX\Uninstall FLUX.lnk"
    RMDir "$SMPROGRAMS\FLUX"

    ; Remove Registry keys
    DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\FLUX"
    DeleteRegKey HKCU "Software\FLUX"

    ; Remove Files and Directories
    RMDir /r "$INSTDIR"
SectionEnd
