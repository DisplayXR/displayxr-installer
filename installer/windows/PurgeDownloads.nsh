; PurgeDownloads: on uninstall, delete the component installers that dxr-get
; downloaded to %ProgramData%\DisplayXR\Downloads (about 1 GB).
;
; A file there is named <sha256>-<file>, plus ".part" while it is incomplete.
; Only such names are deleted: 64 lower-case hex characters, then "-". Nothing is
; deleted recursively, and nothing at all when a folder on the way is a junction
; or link: ordinary users may write under ProgramData and this runs elevated.
;
; The record of accepted licenses (Catalog\AcceptedTerms and its registry keys)
; is evidence and stays.
;
; ROOT is the DisplayXR folder. Expand once per section or function (labels).
; Test: installer/windows/tests/purge_downloads_test.ps1

; Jumps to purge_dl_done unless PATH is a real folder (not a junction or link).
!macro _PurgeDownloadsNeedDir PATH
    System::Call 'kernel32::GetFileAttributes(t "${PATH}") i .s'
    Pop $R2
    IntCmp $R2 -1 purge_dl_done
    IntOp $R2 $R2 & 0x410 ; FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY
    IntCmp $R2 0x10 0 purge_dl_done purge_dl_done
!macroend

!macro PurgeDownloads ROOT
    Push $R0 ; find handle
    Push $R1 ; file name
    Push $R2 ; one character of it
    Push $R3 ; position in the name
    Push $R4 ; position in the hex digits
    Push $R5 ; one hex digit
    !insertmacro _PurgeDownloadsNeedDir "${ROOT}"
    !insertmacro _PurgeDownloadsNeedDir "${ROOT}\Downloads"
    FindFirst $R0 $R1 "${ROOT}\Downloads\*-*"
  purge_dl_file:
    StrCmp $R1 "" purge_dl_close
    StrCpy $R2 $R1 1 64
    StrCmp $R2 "-" 0 purge_dl_next
    StrCpy $R3 0
  purge_dl_char:
    StrCpy $R2 $R1 1 $R3
    StrCpy $R4 0
  purge_dl_digit:
    StrCpy $R5 "0123456789abcdef" 1 $R4
    StrCmp $R5 "" purge_dl_next ; not a hex digit: not ours
    StrCmpS $R2 $R5 purge_dl_isdigit
    IntOp $R4 $R4 + 1
    Goto purge_dl_digit
  purge_dl_isdigit:
    IntOp $R3 $R3 + 1
    IntCmp $R3 64 0 purge_dl_char 0
    Delete "${ROOT}\Downloads\$R1"
  purge_dl_next:
    FindNext $R0 $R1
    Goto purge_dl_file
  purge_dl_close:
    FindClose $R0
    RMDir "${ROOT}\Downloads" ; only when empty
  purge_dl_done:
    Pop $R5
    Pop $R4
    Pop $R3
    Pop $R2
    Pop $R1
    Pop $R0
!macroend
