; Runs PurgeDownloads on the folder given with /ROOT=. See purge_downloads_test.ps1.
Unicode true
Name "purge_downloads_test"
OutFile "${OUT}"
RequestExecutionLevel user
SilentInstall silent
!include "FileFunc.nsh"
!include "..\PurgeDownloads.nsh"
Section
    ${GetParameters} $0
    ${GetOptions} $0 "/ROOT=" $1
    IfErrors 0 +3
    SetErrorLevel 3
    Quit
    ; Registers the macro uses must come back unchanged.
    StrCpy $R1 "keep"
    !insertmacro PurgeDownloads "$1"
    StrCmp $R1 "keep" +2
    SetErrorLevel 4
SectionEnd
