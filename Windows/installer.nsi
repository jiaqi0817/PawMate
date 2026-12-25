Unicode True
ManifestDPIAware true
ManifestSupportedOS all
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 16
SetDatablockOptimize on
SetOverwrite on
!include "MUI2.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "LogicLib.nsh"
!define APPKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Uolaland.PawMate"
!define TITLE "爪印伙伴 PawMate"
!define VERSION "0.18.0"
Name "PawMate"
Caption "$(SetupTitle)"
BrandingText "PawMate   /   Uolaland"
OutFile "release/PawMate-0.18.0-Windows-x64-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\PawMate"
VIProductVersion "0.18.0.0"
VIAddVersionKey "CompanyName" "Uolaland"
VIAddVersionKey "FileDescription" "爪印伙伴 PawMate Setup"
VIAddVersionKey "ProductName" "爪印伙伴 PawMate"
VIAddVersionKey "ProductVersion" "0.18.0"
VIAddVersionKey "FileVersion" "0.18.0"
VIAddVersionKey "LegalCopyright" "Uolaland"
!define MUI_ICON "assets/PawMate.ico"
!define MUI_UNICON "assets/PawMate.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "assets/setup.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP_STRETCH FitControl
!define MUI_BGCOLOR "FFFCF6"
!define MUI_TEXTCOLOR "382822"
!define MUI_WELCOMEPAGE_TITLE "$(WelcomeTitle)"
!define MUI_WELCOMEPAGE_TEXT "$(WelcomeText)"
!define MUI_PAGE_CUSTOMFUNCTION_SHOW Ready
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"

LangString SetupTitle 1033 "PawMate  ·  Windows"
LangString SetupTitle 2052 "爪印伙伴  ·  Windows"
LangString WelcomeTitle 1033 "Meet your new desktop companion"
LangString WelcomeTitle 2052 "把爪印伙伴带回桌面"
LangString WelcomeText 1033 "Choose from 14 companions. Move the mouse to play, double-click to pounce and scroll to roll.$\r$\n$\r$\nInstalls for your Windows account with a desktop shortcut. Open the paw in the notification area to choose a pet or pause.$\r$\n$\r$\nThe installer closes a running copy before updating. Your preferences stay with you."
LangString WelcomeText 2052 "14 个小伙伴，挑一只陪你工作。$\r$\n$\r$\n慢移跟走，快移追跑。双击看它扑拍，滚动鼠标还能打个滚。$\r$\n$\r$\n仅为当前账户安装，并创建桌面快捷方式。安装后，点击任务栏通知区域的爪印就能换伙伴。$\r$\n$\r$\n如已安装，会先退出旧版并保留偏好。"
LangString InstallButton 1033 "Install"
LangString InstallButton 2052 "立即安装"
LangString NotSupported 1033 "PawMate requires 64-bit Windows 10 or 11."
LangString NotSupported 2052 "需要 64 位 Windows 10 或 Windows 11。"
LangString StillOpen 1033 "Please quit PawMate in the notification area and try again."
LangString StillOpen 2052 "请从任务栏通知区域的爪印菜单退出爪印伙伴，再重试。"
LangString Cancelled 1033 "PawMate could not be installed. Check permissions and available space, then try again."
LangString Cancelled 2052 "未能完成安装，请检查个人目录权限和剩余空间后再试。"
LangString AppLabel 1033 "PawMate"
LangString AppLabel 2052 "爪印伙伴"

Function Ready
    GetDlgItem $0 $HWNDPARENT 1
    SendMessage $0 0x000C 0 "STR:$(InstallButton)"
FunctionEnd

Function .onInit
    SetShellVarContext current
    ${IfNot} ${RunningX64}
    ${OrIfNot} ${AtLeastWin10}
        MessageBox MB_OK|MB_ICONSTOP "$(NotSupported)" /SD IDOK
        SetErrorLevel 10
        Abort
    ${EndIf}
    SetRegView 64
    StrCpy $INSTDIR "$LOCALAPPDATA\Programs\PawMate"
FunctionEnd
Function un.onInit
    SetShellVarContext current
    SetRegView 64
    StrCpy $INSTDIR "$LOCALAPPDATA\Programs\PawMate"
FunctionEnd

!macro StopPawMate
    FindWindow $0 "Uolaland.PawMate.Controller"
    ${If} $0 != 0
        SendMessage $0 0x0010 0 0 /TIMEOUT=2500
    ${EndIf}
    StrCpy $1 70
    wait_for_exit:
        System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\Uolaland.PawMate.Instance")p.r0'
        IntCmp $0 0 closed
        System::Call 'kernel32::CloseHandle(p r0)'
        Sleep 100
        IntOp $1 $1 - 1
        IntCmp $1 0 in_use wait_for_exit wait_for_exit
    in_use:
        MessageBox MB_OK|MB_ICONEXCLAMATION "$(StillOpen)" /SD IDOK
        SetErrorLevel 11
        Abort
    closed:
    StrCpy $1 45
    await_image:
        IfFileExists "$INSTDIR\PawMate.exe" 0 image_ready
        System::Call 'kernel32::CreateFileW(w "$INSTDIR\PawMate.exe", i 0x40000000, i 7, p 0, i 3, i 128, p 0)p.r0'
        IntCmp $0 -1 retry_image
        System::Call 'kernel32::CloseHandle(p r0)'
        Goto image_ready
    retry_image:
        Sleep 100
        IntOp $1 $1 - 1
        IntCmp $1 0 in_use await_image await_image
    image_ready:
!macroend

Section "PawMate"
    !insertmacro StopPawMate
    SetOutPath "$INSTDIR"
    ClearErrors
    File ".build/stage/PawMate.exe"
    SetOutPath "$INSTDIR\assets"
    File ".build/stage/assets/paw.wav"
    File ".build/stage/assets/mew.wav"
    File ".build/stage/assets/libwebp.txt"
    File ".build/stage/assets/llvm.txt"
    SetOutPath "$INSTDIR\assets\pets"
    File ".build/stage/assets/pets/*.png"
    SetOutPath "$INSTDIR\assets\atlas"
    File ".build/stage/assets/atlas/*.webp"
    SetOutPath "$INSTDIR"
    WriteUninstaller "$INSTDIR\Uninstall.exe"
    IfErrors failed
    CreateShortcut "$DESKTOP\$(AppLabel).lnk" "$INSTDIR\PawMate.exe"
    CreateShortcut "$SMPROGRAMS\$(AppLabel).lnk" "$INSTDIR\PawMate.exe"
    WriteRegStr HKCU "${APPKEY}" "DisplayName" "$(AppLabel) 0.18.0"
    WriteRegStr HKCU "${APPKEY}" "DisplayIcon" "$INSTDIR\PawMate.exe,0"
    WriteRegStr HKCU "${APPKEY}" "Publisher" "Uolaland"
    WriteRegStr HKCU "${APPKEY}" "DisplayVersion" "0.18.0"
    WriteRegStr HKCU "${APPKEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${APPKEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
    WriteRegStr HKCU "${APPKEY}" "QuietUninstallString" '$\"$INSTDIR\Uninstall.exe$\" /S'
    WriteRegDWORD HKCU "${APPKEY}" "NoModify" 1
    WriteRegDWORD HKCU "${APPKEY}" "NoRepair" 1
    WriteRegDWORD HKCU "${APPKEY}" "EstimatedSize" 17500
    SetAutoClose true
    IfSilent finish
    Exec '"$INSTDIR\PawMate.exe" --welcome'
    Goto finish
    failed:
        MessageBox MB_OK|MB_ICONSTOP "$(Cancelled)" /SD IDOK
        SetErrorLevel 12
        Abort
    finish:
SectionEnd
Section "Uninstall"
    !insertmacro StopPawMate
    Delete "$INSTDIR\PawMate.exe"
    IfFileExists "$INSTDIR\PawMate.exe" 0 cleared
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(StillOpen)" /SD IDOK
    SetErrorLevel 11
    Abort
    cleared:
    Delete "$DESKTOP\$(AppLabel).lnk"
    Delete "$SMPROGRAMS\$(AppLabel).lnk"
    Delete "$INSTDIR\assets\paw.wav"
    Delete "$INSTDIR\assets\mew.wav"
    Delete "$INSTDIR\assets\libwebp.txt"
    Delete "$INSTDIR\assets\llvm.txt"
    StrCpy $1 0
    remove_one:
        Delete "$INSTDIR\assets\pets\$1.png"
        Delete "$INSTDIR\assets\atlas\$1.webp"
        IntOp $1 $1 + 1
        IntCmp $1 14 removed remove_one removed
    removed:
    RMDir "$INSTDIR\assets\pets"
    RMDir "$INSTDIR\assets\atlas"
    RMDir "$INSTDIR\assets"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"
    DeleteRegKey HKCU "${APPKEY}"
    DeleteRegKey HKCU "Software\Uolaland\PawMate"
    DeleteRegKey /ifempty HKCU "Software\Uolaland"
    SetAutoClose true
SectionEnd
