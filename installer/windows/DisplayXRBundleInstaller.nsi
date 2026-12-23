; DisplayXR end-user meta-installer (issue DisplayXR/displayxr-runtime#284)
; Chains the Runtime + Shell + Leia plug-in + MCP Tools + Open Conversion
; provider + Gaussian Splat,
; 3D Model Viewer, and Stereo Media Player demo installers in one guided
; flow. Each child is invoked silently
; (/S); the bundle itself takes the single UAC prompt + SmartScreen
; warning at launch.
;
; Component-selection UI (PR #2): MUI Components page lets the user
; pick which optional components to install or remove. Runtime is
; required (SectionIn RO); the others are individually toggleable with
; smart defaults. Re-running the bundle from Add/Remove Programs'
; Modify button re-shows the page with current install state
; pre-checked — checking a new box installs it, un-checking an
; installed box uninstalls it.
;
; Build inputs (passed by scripts/build-bundle.bat via /D):
;   BUNDLE_VERSION   e.g. 0.2.0
;   RUNTIME_EXE      filename of staged runtime installer
;   SHELL_EXE        filename of staged shell installer
;   LEIA_EXE         filename of staged leia plug-in installer
;   MCP_EXE          filename of staged mcp tools installer
;   OPENCONV_EXE     filename of staged open-conversion provider installer
;   LEIACONV_EXE     OPTIONAL: filename of staged Leia conversion installer.
;                    Passed (with LEIACONV_VER) only when the pinned Leia SR
;                    plug-in no longer carries the conversion provider itself;
;                    without it every Leia conversion line below compiles out.
;   GAUSS_EXE        filename of staged gaussian splat demo installer
;   MODELVIEWER_EXE  filename of staged 3D model viewer demo installer
;   MEDIAPLAYER_EXE  filename of staged stereo media player demo installer
;   (DXR Avatar, DXR EarthView, DXR Marble, DXR Model Builder and DXR Browser are NOT
;   staged: they are downloaded through the runtime's dxr-get when ticked -
;   CatalogInstall. Avatar, EarthView and Marble are unticked by default; the Model
;   Builder and the Browser are ticked by default and skipped quietly when the
;   PC is offline. Only their pinned versions, AVATAR_VER / EARTHVIEW_VER / MARBLE_VER /
;   MODELBUILDER_VER / BROWSER_VER, are passed.)
;   PLAY_VER         OPTIONAL: pinned version of DXR Play, downloaded when ticked
;                    like Avatar. Passed only when versions.json has a `play` pin
;                    (the first release adds it); without it the row compiles out.
;   BUNDLE_STAGE     absolute path to dir containing the staged .exe files + LICENSE
;   OUTPUT_DIR       absolute path for OutFile

!ifndef BUNDLE_VERSION
    !error "BUNDLE_VERSION not defined"
!endif
!ifndef RUNTIME_EXE
    !error "RUNTIME_EXE not defined"
!endif
!ifndef SHELL_EXE
    !error "SHELL_EXE not defined"
!endif
!ifndef LEIA_EXE
    !error "LEIA_EXE not defined"
!endif
!ifndef MCP_EXE
    !error "MCP_EXE not defined"
!endif
!ifndef OPENCONV_EXE
    !error "OPENCONV_EXE not defined"
!endif
!ifndef GAUSS_EXE
    !error "GAUSS_EXE not defined"
!endif
!ifndef MODELVIEWER_EXE
    !error "MODELVIEWER_EXE not defined"
!endif
!ifndef MEDIAPLAYER_EXE
    !error "MEDIAPLAYER_EXE not defined"
!endif
!ifdef AVATAR_EXE
    !error "AVATAR_EXE is defined: DXR Avatar is downloaded from the catalog when ticked, never embedded"
!endif
!ifdef EARTHVIEW_EXE
    !error "EARTHVIEW_EXE is defined: DXR EarthView is downloaded from the catalog when ticked, never embedded"
!endif
!ifdef MARBLE_EXE
    !error "MARBLE_EXE is defined: DXR Marble is downloaded from the catalog when ticked, never embedded"
!endif
!ifdef PLAY_EXE
    !error "PLAY_EXE is defined: DXR Play is downloaded from the catalog when ticked, never embedded"
!endif
!ifdef MODELBUILDER_EXE
    !error "MODELBUILDER_EXE is defined: DXR Model Builder is downloaded from the catalog when ticked, never embedded"
!endif
!ifdef BROWSER_EXE
    !error "BROWSER_EXE is defined: DXR Browser is downloaded from the catalog when ticked, never embedded"
!endif
; Bare (no leading 'v') target versions for the version-compare gate (#346),
; passed by build-bundle.bat alongside the *_EXE filenames.
!ifndef RUNTIME_VER
    !error "RUNTIME_VER not defined"
!endif
!ifndef SHELL_VER
    !error "SHELL_VER not defined"
!endif
!ifndef LEIA_VER
    !error "LEIA_VER not defined"
!endif
!ifndef MCP_VER
    !error "MCP_VER not defined"
!endif
!ifndef OPENCONV_VER
    !error "OPENCONV_VER not defined"
!endif
!ifndef GAUSS_VER
    !error "GAUSS_VER not defined"
!endif
!ifndef MODELVIEWER_VER
    !error "MODELVIEWER_VER not defined"
!endif
!ifndef MEDIAPLAYER_VER
    !error "MEDIAPLAYER_VER not defined"
!endif
!ifndef AVATAR_VER
    !error "AVATAR_VER not defined"
!endif
!ifndef EARTHVIEW_VER
    !error "EARTHVIEW_VER not defined"
!endif
!ifndef MARBLE_VER
    !error "MARBLE_VER not defined"
!endif
!ifndef MODELBUILDER_VER
    !error "MODELBUILDER_VER not defined"
!endif
!ifndef BROWSER_VER
    !error "BROWSER_VER not defined"
!endif
;--------------------------------
; Leia conversion gate (compile time).
;
; The Leia SR plug-in carried the conversion provider up to its 2.23.x line;
; from LEIACONV_MIN_LEIA_VER on it does not, and the provider ships only as
; the separate component chained here. The two switch in the SAME bundle:
;   - the component must run AFTER the plug-in installer (the new plug-in
;     removes its leftover copy and drops the registration only while it still
;     points at that copy; the component then writes its own), and
;   - it must never ride next to an OLDER plug-in: that installer writes the
;     registration itself and would take it back, leaving the component
;     installed but not the registered provider.
; scripts\build-bundle.bat decides (scripts\leia_conversion_gate.ps1) and
; passes LEIACONV_EXE only for a new enough plug-in. This block is the
; backstop: a build that passes it next to an older plug-in does not compile.
; Keep LEIACONV_MIN_LEIA_VER equal to the value in the two gate scripts
; (scripts\check_bundle_coverage.ps1 compares them).
;--------------------------------
!define LEIACONV_MIN_LEIA_VER "2.24.0"
!ifdef LEIACONV_EXE
    !ifndef LEIACONV_VER
        !error "LEIACONV_EXE is defined but LEIACONV_VER is not"
    !endif
    !searchparse /noerrors "${LEIA_VER}" "" _LC_HAVE_MAJ "." _LC_HAVE_MIN "." _LC_HAVE_PAT
    !searchparse /noerrors "${LEIACONV_MIN_LEIA_VER}" "" _LC_MIN_MAJ "." _LC_MIN_MIN "." _LC_MIN_PAT
    !ifndef _LC_HAVE_PAT
        !error "Leia conversion is chained but LEIA_VER '${LEIA_VER}' is not X.Y.Z, so the plug-in cannot be checked against ${LEIACONV_MIN_LEIA_VER}"
    !endif
    !define /math _LC_HAVE_A ${_LC_HAVE_MAJ} * 1000
    !define /math _LC_HAVE_B ${_LC_HAVE_A} + ${_LC_HAVE_MIN}
    !define /math _LC_HAVE_C ${_LC_HAVE_B} * 1000
    !define /math _LC_HAVE_N ${_LC_HAVE_C} + ${_LC_HAVE_PAT}
    !define /math _LC_MIN_A ${_LC_MIN_MAJ} * 1000
    !define /math _LC_MIN_B ${_LC_MIN_A} + ${_LC_MIN_MIN}
    !define /math _LC_MIN_C ${_LC_MIN_B} * 1000
    !define /math _LC_MIN_N ${_LC_MIN_C} + ${_LC_MIN_PAT}
    !if ${_LC_HAVE_N} < ${_LC_MIN_N}
        !error "Leia conversion is chained while the Leia SR plug-in is ${LEIA_VER} (< ${LEIACONV_MIN_LEIA_VER}). That plug-in still carries the conversion provider and its installer would take the registration back. Chain the component only together with leia_plugin >= ${LEIACONV_MIN_LEIA_VER}."
    !endif
!endif
!ifndef BUNDLE_STAGE
    !error "BUNDLE_STAGE not defined"
!endif
!ifndef OUTPUT_DIR
    !error "OUTPUT_DIR not defined"
!endif

Name        "DisplayXR ${BUNDLE_VERSION}"
OutFile     "${OUTPUT_DIR}\DisplayXRBundle-${BUNDLE_VERSION}.exe"
RequestExecutionLevel admin
; DPI-aware wizard (runtime#284). Without this Windows draws the wizard at
; 96 DPI and bitmap-stretches the whole window, which is blurry at 250 % (a
; 3840x2160 laptop panel). PerMonitorV2 where Windows 10 1703+ has it,
; system-aware elsewhere. Every bitmap the wizard shows is then fitted to its
; control's real pixel size: see "High-DPI artwork".
ManifestDPIAware true
ManifestDPIAwareness "PerMonitorV2,System"
; $INSTDIR is PURE SCRATCH: each section extracts its staged child .exe
; here, runs it, and deletes it again immediately — child installers put
; their real payload in their own Program Files locations. $TEMP is the
; right home for that transient churn.
;
; Nothing that must outlive the install may live here: $TEMP is wiped by
; Storage Sense / Disk Cleanup. Both survivors go to ${BUNDLE_CACHE_DIR}
; (a stable ProgramData path) instead — the cached bundle .exe behind the
; ARP Modify button, and the uninstaller itself. Parking the uninstaller
; in $TEMP orphaned the ARP entry as soon as Windows swept the dir: the
; "DisplayXR <ver>" row survived pointing at a deleted .exe, leaving the
; stack un-uninstallable and blocking clean upgrades.
InstallDir  "$TEMP\DisplayXRBundle-${BUNDLE_VERSION}"
ShowInstDetails show
ShowUninstDetails show

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "Sections.nsh"
!include "WordFunc.nsh"
!include "nsDialogs.nsh"
!include "PurgeDownloads.nsh"
!insertmacro VersionCompare

!define MUI_ABORTWARNING

; Installer / wizard icon — the DisplayXR platform tile; uninstaller — its
; uninstall variant (both bundled alongside this .nsi; __FILEDIR__ resolves at
; makensis time). Without these the bundle .exe + its uninstaller show the
; generic NSIS icon.
!define MUI_ICON   "${__FILEDIR__}\assets\displayxr_app.ico"
!define MUI_UNICON "${__FILEDIR__}\assets\displayxr_app_uninstall.ico"
; Brand v3 wizard artwork: header strip + welcome/finish side panel.
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${__FILEDIR__}\assets\nsis_header.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP   "${__FILEDIR__}\assets\nsis_welcome.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${__FILEDIR__}\assets\nsis_welcome.bmp"

; High-DPI artwork: refit the header (both wizards) and the welcome/finish
; side image to their controls' pixel size (see "High-DPI artwork").
!define MUI_CUSTOMFUNCTION_GUIINIT HiDpiHeader
!define MUI_CUSTOMFUNCTION_UNGUIINIT un.HiDpiHeader

; Components page: show per-section description on hover. SMALLDESC
; renders the description below the section list (compact layout).
!define MUI_COMPONENTSPAGE_SMALLDESC

!define MUI_PAGE_CUSTOMFUNCTION_SHOW WelcomeShowArt
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${BUNDLE_STAGE}\LICENSE"
!insertmacro MUI_PAGE_COMPONENTS
; Third-party licences (displayxr-runtime#2979): one page per display-maker
; runtime that THIS run would install and whose licence is not accepted on this
; PC yet, each with an unticked "I agree" box. Every other run skips them.
; See "Third-party licences" below.
Page custom LicPre1 LicLeave1
!ifdef LEIACONV_EXE
Page custom LicPre2 LicLeave2
!endif
; Install page: the logo band (InstFilesShowLogo, see "Component logos").
!define MUI_PAGE_CUSTOMFUNCTION_SHOW InstFilesShowLogo
!insertmacro MUI_PAGE_INSTFILES
!define MUI_PAGE_CUSTOMFUNCTION_SHOW FinishShowArt
; What was left out because a licence was not accepted, and how to add it
; later, on the finish page itself (as the runtime installer does), not only in
; the details list and the log. Set by the -FinalizeBundleArp section.
Var G_FinishExtra
!define MUI_FINISHPAGE_TEXT "$(MUI_TEXT_FINISH_INFO_TEXT)$G_FinishExtra"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

;--------------------------------
; Globals — track current install state per child, populated in
; .onInit, consumed in each component section. "Installed" = the child's
; ARP entry is present in the HKLM 64-bit view AND the files it points at
; still exist (#1233 — a marker alone is not evidence of an install; see
; ProbeComponent).
;--------------------------------

Var G_RuntimeInstalled
Var G_ShellInstalled
Var G_LeiaInstalled
Var G_McpInstalled
Var G_OpenConvInstalled
!ifdef LEIACONV_EXE
Var G_LeiaConvInstalled
!endif
Var G_GaussInstalled
Var G_ModelViewerInstalled
Var G_MediaPlayerInstalled
Var G_AvatarInstalled
Var G_EarthViewInstalled
Var G_MarbleInstalled
!ifdef PLAY_VER
Var G_PlayInstalled
!endif
Var G_ModelBuilderInstalled
Var G_BrowserInstalled

; Child-installer failures (install-order epic, runtime #1803 / installer #74).
; A failing child used to `Abort` its section, which also skipped
; -FinalizeBundleArp -- the only place the service is restarted after
; -StopDisplayXRProcesses killed it -- so one bad child left the box with no
; service until the next logon. Failures are now RECORDED and the chain
; continues; only a runtime failure stops the remaining children (they all
; need a runtime), and even then the finalize section runs.
;   G_ChildFailures  "<Human>=<exit code>; ..." -- written to the bundle's
;                    ARP key as LastChildFailure, and drives the exit code
;   (A prerequisite left out because its licence was not accepted is not a
;   failure: it goes to LicencesNotAccepted on the same key, exit code 0.)
;   G_RuntimeFailed  1 iff the runtime install/upgrade failed
Var G_ChildFailures
Var G_RuntimeFailed

; #1233: human-readable list of components whose registry marker survived
; but whose files did not (missing, or zero-filled — ProbeContent), built in .onInit and printed once at the top of
; the install so a repair run says WHY it is reinstalling.
Var G_RepairList

; Installed DisplayVersion per child (from its ARP key), read in .onInit
; and compared against the bundle's pinned target version (#346).
Var G_RuntimeVer
Var G_ShellVer
Var G_LeiaVer
Var G_McpVer
Var G_OpenConvVer
!ifdef LEIACONV_EXE
Var G_LeiaConvVer
!endif
Var G_GaussVer
Var G_ModelViewerVer
Var G_MediaPlayerVer
Var G_AvatarVer
Var G_EarthViewVer
Var G_MarbleVer
!ifdef PLAY_VER
Var G_PlayVer
!endif
Var G_ModelBuilderVer
Var G_BrowserVer

; Stable home for everything that must outlive the install. Under
; SetShellVarContext all (.onInit / un.onInit) $APPDATA is C:\ProgramData,
; which matches this installer's per-machine (HKLM) scope and is never
; swept the way $TEMP is.
!define BUNDLE_CACHE_DIR   "$APPDATA\DisplayXR\BundleInstaller"
; A copy of the bundle .exe, so ARP Modify can re-run it.
!define BUNDLE_CACHE_FILE  "${BUNDLE_CACHE_DIR}\DisplayXRBundle-${BUNDLE_VERSION}.exe"
; The bundle's own uninstaller. Must NOT live in $INSTDIR ($TEMP).
!define BUNDLE_UNINST_FILE "${BUNDLE_CACHE_DIR}\Uninstall-DisplayXRBundle.exe"

;--------------------------------
; PurgeBundleCaches — delete cached DisplayXRBundle-*.exe copies in
; ${BUNDLE_CACHE_DIR}, keeping the one named ${KEEP} (pass "" to purge
; all). Without this the cache dir grows one full installer (~55-95 MB)
; per version forever — only the current version's copy was ever
; removed on uninstall, so every prior bundle leaked (#25).
;
; KEEP must be a bare filename, not a path — FindFirst yields names.
; Runs AFTER the current version is cached (install) so ${KEEP} exists
; to be kept. On uninstall KEEP="" removes every copy, which also lets
; the following RMDir succeed instead of tripping on leftovers.
;
; UNIQ makes the loop labels unique per expansion. $R0/$R1 are saved
; and restored so the macro is safe to drop into any section.
;--------------------------------
!macro PurgeBundleCaches KEEP UNIQ
    Push $R0
    Push $R1
    FindFirst $R0 $R1 "${BUNDLE_CACHE_DIR}\DisplayXRBundle-*.exe"
  purge_loop_${UNIQ}:
    StrCmp $R1 "" purge_done_${UNIQ}
    StrCmp $R1 "${KEEP}" purge_next_${UNIQ} 0
    Delete "${BUNDLE_CACHE_DIR}\$R1"
  purge_next_${UNIQ}:
    FindNext $R0 $R1
    Goto purge_loop_${UNIQ}
  purge_done_${UNIQ}:
    FindClose $R0
    Pop $R1
    Pop $R0
!macroend

;--------------------------------
; install.log — what this run found and decided, written as it happens.
;
; The bundle used to leave nothing on disk: its DetailPrint lines lived only
; in the details list of the install window, so once the user closed it a
; "the install felt broken" report could only be reconstructed from source.
; Copying that list at the end (WriteInstallLog, the NSIS-wiki DumpLog
; technique) fixed the interactive case only: a silent (/S) run has no window
; and so no list, and its install.log said nothing but "completed". Testers
; then had to re-run the bundle's logic by hand to learn which components it
; installed, skipped or failed, and what it decided about the LeiaSR runtime.
;
; So every run now keeps a plain record, silent or not:
;   StartInstallLog (first section) - moves the previous run's log to
;     install.prev.log and starts a new file: version, time, parameters, and
;     for every component what was installed before this run, whether it is
;     ticked, and the bundle's pin. A stale log never describes an older run.
;   ${BLog} "<line>" - appends one line at each decision point: the LeiaSR
;     decision and why, each component installed / upgraded / skipped
;     (current) / removed / FAILED with the child installer's exit code, each
;     dxr-get command line and its exit code, the ActiveRuntime repair, the
;     service restart. FileWrite, not DetailPrint, so /S gets it too; each
;     line is flushed (file closed) before the step it describes runs on.
;   WriteInstallLog (end) - appends the result and exit code, and in an
;     interactive run the copied details list below it, as before.
;
; Child installers run /S, so their own details are not here; their exit
; codes are. Best-effort: any failure to write leaves the install unaffected.
; Lines are ASCII on purpose (FileWrite writes the ANSI code page).
;--------------------------------
!define BUNDLE_LOG_FILE      "${BUNDLE_CACHE_DIR}\install.log"
!define BUNDLE_LOG_PREV_FILE "${BUNDLE_CACHE_DIR}\install.prev.log"
; WinMessages.nsh (pulled in by MUI2) normally defines both; guard in case.
!ifndef LVM_GETITEMCOUNT
    !define LVM_GETITEMCOUNT 0x1004
!endif
!ifndef LVM_GETITEMTEXT
    !if ${NSIS_CHAR_SIZE} > 1
        !define LVM_GETITEMTEXT 0x1073   ; LVM_GETITEMTEXTW
    !else
        !define LVM_GETITEMTEXT 0x102D   ; LVM_GETITEMTEXTA
    !endif
!endif

Var G_LogStarted   ; 1 once StartInstallLog has started this run's file
Var G_ExitCode     ; the exit code SetErrorLevel was given (0 = none)

; BundleLogWrite / ${BLog} - append one line to this run's install.log.
; Opens, appends and closes per line, so a line is on disk before the step
; it announces runs (a bundle killed mid-chain still leaves its log). Does
; nothing until StartInstallLog has run, so it can never append to the
; previous run's file. Preserves every register.
Function BundleLogWrite
    Exch $R9                 ; in: the line
    Push $R8
    StrCmp $G_LogStarted 1 0 blw_done
    ClearErrors
    FileOpen $R8 "${BUNDLE_LOG_FILE}" a
    IfErrors blw_done
    FileSeek $R8 0 END
    FileWrite $R8 "$R9$\r$\n"
    FileClose $R8
  blw_done:
    Pop $R8
    Pop $R9
FunctionEnd

!macro BLog Text
    Push `${Text}`
    Call BundleLogWrite
!macroend
!define BLog "!insertmacro BLog"

Function WriteInstallLog
    Exch $R0                 ; in: outcome word ("completed" / "aborted")
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    Push $5
    Push $6
    Push $R1

    ; An Abort before the first section (none today) would find no file
    ; started for this run: start one, so the log still describes this run.
    ${If} $G_LogStarted != 1
        Call StartInstallLog
    ${EndIf}

    ClearErrors
    FileOpen $5 "${BUNDLE_LOG_FILE}" a
    IfErrors wil_exit
    FileSeek $5 0 END

    ${GetTime} "" "L" $0 $1 $2 $3 $4 $6 $R1
    ${If} $R0 == "aborted"
        FileWrite $5 "Result: aborted at $4:$6:$R1 (Abort was chosen); the components after that point were not installed.$\r$\n"
    ${Else}
        FileWrite $5 "Result: $R0 at $4:$6:$R1, exit code $G_ExitCode (0 = everything ticked is in place, 2 = the runtime failed, 3 = another component failed).$\r$\n"
    ${EndIf}
    ${If} $G_ChildFailures != ""
        FileWrite $5 "Components that did not install cleanly: $G_ChildFailures$\r$\n"
    ${EndIf}

    ; The details list, if there is a window to read it from. Check silence
    ; first: under /S $HWNDPARENT is 0, and FindWindow with a null parent
    ; would search every top-level dialog on the desktop. A silent run has
    ; no list; the lines above are its whole record.
    StrCpy $0 0
    ${IfNot} ${Silent}
    ${AndIf} $HWNDPARENT != 0
        FindWindow $0 "#32770" "" $HWNDPARENT
        GetDlgItem $0 $0 1016
    ${EndIf}
    ${If} $0 == 0
        Goto wil_close
    ${EndIf}
    FileWrite $5 "$\r$\nDetails window (copied at the end of the run):$\r$\n"

    SendMessage $0 ${LVM_GETITEMCOUNT} 0 0 $6
    System::Call '*(&t${NSIS_MAX_STRLEN})p.r3'
    System::Call '*(i, i, i, i, i, p, i, i, i) p (0, 0, 0, 0, 0, r3, ${NSIS_MAX_STRLEN}) .r1'
    StrCpy $2 0
  wil_loop:
    StrCmp $2 $6 wil_free
    System::Call 'User32::SendMessage(p, i, p, p) p ($0, ${LVM_GETITEMTEXT}, $2, r1)'
    System::Call '*$3(&t${NSIS_MAX_STRLEN} .r4)'
    FileWrite $5 "$4$\r$\n"
    IntOp $2 $2 + 1
    Goto wil_loop
  wil_free:
    System::Free $1
    System::Free $3

  wil_close:
    FileClose $5

  wil_exit:
    Pop $R1
    Pop $6
    Pop $5
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
    Pop $R0
FunctionEnd

;--------------------------------
; ChildFailed -- record a failed child installer and keep going.
;
; Never a bare modal: every MessageBox carries /SD so a silent (/S) bundle
; can never block on one. IsRuntime=1 stops the rest of the chain (every
; other component needs a runtime) without skipping -FinalizeBundleArp;
; IsRuntime=0 lets the chain continue past the failed component.
;
; Args: Human (literal)  Code (a $Var / literal)  IsRuntime (0|1)
;--------------------------------
!macro ChildFailed Human Code IsRuntime
    DetailPrint "ERROR: ${Human} installer exited with code ${Code}."
    ${BLog} "${Human}: FAILED, installer exit code ${Code}."
    StrCpy $G_ChildFailures "$G_ChildFailures${Human}=${Code}; "
    !if ${IsRuntime} == 1
        StrCpy $G_RuntimeFailed 1
        ; Exit code 6 = a program is holding the runtime; the runtime
        ; installer names it in its own registry value (under /S it has no
        ; window of its own).
        ReadRegStr $R9 HKLM "Software\DisplayXR\Runtime" "LastInstallBlockers"
        ${If} $R9 != ""
            DetailPrint "Programs using the runtime: $R9"
            ${BLog} "Programs using the runtime (LastInstallBlockers): $R9"
        ${EndIf}
        DetailPrint "The remaining components will not be installed; the DisplayXR Service is still restarted."
        ${BLog} "The remaining components will not be installed or removed: every one of them needs the runtime."
        MessageBox MB_OK|MB_ICONSTOP "${Human} installer exited with code ${Code}.$\n$\nThe remaining components were not installed. Close any program using DisplayXR and run this installer again." /SD IDOK
    !else
        MessageBox MB_OK|MB_ICONEXCLAMATION "${Human} installer exited with code ${Code}.$\n$\nThe other components are still being installed. Run this installer again to retry ${Human}." /SD IDOK
    !endif
!macroend

;--------------------------------
; SkipIfRuntimeFailed -- first statement of every optional section: after a
; failed runtime install nothing else is installed OR removed. `Return`
; leaves the section; later sections (incl. -FinalizeBundleArp) still run,
; which is the difference from the old `Abort`.
;--------------------------------
!macro SkipIfRuntimeFailed Human
    ${If} $G_RuntimeFailed == 1
        DetailPrint "Skipping ${Human}: the DisplayXR Runtime install failed."
        ${BLog} "${Human}: skipped, the DisplayXR Runtime install failed."
        Return
    ${EndIf}
!macroend

;--------------------------------
; High-DPI artwork (runtime#284) -- the wizard is DPI-aware (ManifestDPIAware
; at the top), so Windows lays it out at the real DPI and no longer stretches a
; 96-DPI bitmap of the whole window. Its controls grow with the dialog font
; (they are placed in dialog units); its bitmaps would not, so each one ships
; in three tiers and is fitted to its control's ACTUAL pixel size at run time:
;
;   art                      1x          @2x         @3x       control
;   assets\nsis_header       150x57      300x114     450x171   MUI header (1046)
;   assets\nsis_welcome      164x314     328x628     492x942   welcome / finish image
;   assets\logos\bmp\<key>   72x72       144x144     216x216   install-page logo band
;
; The smallest tier at least as large as the control is extracted and, when
; its size differs, drawn into a 24-bit DIB of the control's size with a
; HALFTONE StretchBlt (ScaledBitmap). So 100 % and 200 % (and 300 %) show a
; tier pixel for pixel, and every other scaling a mild, filtered downscale of
; the next tier up, never an upscale (above 300 % the 3x tier is upscaled).
; MUI still loads the 1x file first; the callbacks below replace it.
;
; Tiers: scripts/make_logo_bmps.py (logos; --check verifies the wizard tiers
; too). Under PerMonitorV2 a window dragged to a monitor of another scale is
; re-laid-out by Windows, but these bitmaps keep the first monitor's size.
; Nothing here can fail an install: on any GDI failure MUI's own bitmap (or
; the previous logo) stays up. Silent (/S) installs never reach it.
;--------------------------------
!define ART_DIR "${__FILEDIR__}\assets"
Var G_BmpPath    ; ScaledBitmap in: bitmap file
Var G_BmpW       ; ScaledBitmap in: target width, px
Var G_BmpH       ; ScaledBitmap in: target height, px
Var G_Bmp        ; ScaledBitmap out: HBITMAP the caller owns (0 = failed)
Var G_ArtTier    ; "", "@2x" or "@3x" (PickTier out)
Var G_ArtOld     ; previous HBITMAP of a control (STM_SETIMAGE out)

; CtlSize CTL -- G_BmpW / G_BmpH = client size of control CTL. Clobbers $7-$9.
!macro CtlSize CTL
    System::Call '*(i, i, i, i) p.r9'
    System::Call 'user32::GetClientRect(p ${CTL}, p r9)'
    System::Call '*$9(i, i, i .r7, i .r8)'
    System::Free $9
    StrCpy $G_BmpW $7
    StrCpy $G_BmpH $8
!macroend
; PickTier BASE PX -- G_ArtTier = smallest tier whose BASE*N >= PX. Clobbers $9.
!macro PickTier BASE PX
    StrCpy $G_ArtTier "@3x"
    IntOp $9 ${BASE} * 2
    ${If} ${PX} <= ${BASE}
        StrCpy $G_ArtTier ""
    ${ElseIf} ${PX} <= $9
        StrCpy $G_ArtTier "@2x"
    ${EndIf}
!macroend
; ArtFile SRC DEST -- extract tier G_ArtTier of SRC (path without .bmp) to DEST.
!macro ArtFile SRC DEST
    ${If} $G_ArtTier == "@3x"
        File "/oname=${DEST}" "${SRC}@3x.bmp"
    ${ElseIf} $G_ArtTier == "@2x"
        File "/oname=${DEST}" "${SRC}@2x.bmp"
    ${Else}
        File "/oname=${DEST}" "${SRC}.bmp"
    ${EndIf}
!macroend

; ScaledBitmap -- load G_BmpPath and fit it to G_BmpW x G_BmpH -> G_Bmp.
!macro SCALED_BITMAP_FN UN
Function ${UN}ScaledBitmap
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    Push $5
    Push $6
    Push $7
    Push $8
    Push $9
    StrCpy $G_Bmp 0
    ; IMAGE_BITMAP, LR_LOADFROMFILE | LR_CREATEDIBSECTION
    System::Call 'user32::LoadImage(p 0, t "$G_BmpPath", i 0, i 0, i 0, i 0x2010) p .r0'
    ${If} $0 != 0
        ; BITMAP: bmType, bmWidth, bmHeight, ... (32 bytes covers x86 and x64)
        System::Call '*(i, i, i, i, i, i, i, i) p .r9'
        System::Call 'gdi32::GetObject(p r0, i 32, p r9)'
        System::Call '*$9(i, i .r1, i .r2)'
        System::Free $9
        ${If} $1 == $G_BmpW
        ${AndIf} $2 == $G_BmpH
            StrCpy $G_Bmp $0
        ${Else}
            System::Call 'user32::GetDC(p 0) p .r3'
            System::Call 'gdi32::CreateCompatibleDC(p r3) p .r4'
            System::Call 'gdi32::CreateCompatibleDC(p r3) p .r5'
            ; BITMAPINFOHEADER: 40, w, h (bottom-up), planes 1 | 24 bpp << 16, BI_RGB
            System::Call '*(i 40, i $G_BmpW, i $G_BmpH, i 1572865, i 0, i 0, i 0, i 0, i 0, i 0) p .r9'
            System::Call 'gdi32::CreateDIBSection(p r3, p r9, i 0, *p .r8, p 0, i 0) p .r6'
            System::Free $9
            ${If} $6 != 0
            ${AndIf} $4 != 0
            ${AndIf} $5 != 0
                System::Call 'gdi32::SelectObject(p r4, p r0) p .r7'
                System::Call 'gdi32::SelectObject(p r5, p r6) p .r8'
                System::Call 'gdi32::SetStretchBltMode(p r5, i 4)'               ; HALFTONE
                System::Call 'gdi32::SetBrushOrgEx(p r5, i 0, i 0, p 0)'
                System::Call 'gdi32::StretchBlt(p r5, i 0, i 0, i $G_BmpW, i $G_BmpH, p r4, i 0, i 0, i r1, i r2, i 0x00CC0020) i .r9'  ; SRCCOPY
                System::Call 'gdi32::SelectObject(p r4, p r7)'
                System::Call 'gdi32::SelectObject(p r5, p r8)'
                System::Call 'gdi32::GdiFlush()'
                ${If} $9 != 0
                    StrCpy $G_Bmp $6
                ${Else}
                    System::Call 'gdi32::DeleteObject(p r6)'
                ${EndIf}
            ${ElseIf} $6 != 0
                System::Call 'gdi32::DeleteObject(p r6)'
            ${EndIf}
            System::Call 'gdi32::DeleteDC(p r4)'
            System::Call 'gdi32::DeleteDC(p r5)'
            System::Call 'user32::ReleaseDC(p 0, p r3)'
            ; Scaling failed: the unscaled tier beats nothing.
            ${If} $G_Bmp == 0
                StrCpy $G_Bmp $0
            ${Else}
                System::Call 'gdi32::DeleteObject(p r0)'
            ${EndIf}
        ${EndIf}
    ${EndIf}
    Pop $9
    Pop $8
    Pop $7
    Pop $6
    Pop $5
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
FunctionEnd

; HiDpiHeader -- .onGUIInit / un.onGUIInit: refit the MUI header image.
Function ${UN}HiDpiHeader
    Push $0
    Push $7
    Push $8
    Push $9
    GetDlgItem $0 $HWNDPARENT 1046
    ${If} $0 != 0
        InitPluginsDir
        !insertmacro CtlSize $0
        !insertmacro PickTier 150 $G_BmpW
        !insertmacro ArtFile "${ART_DIR}\nsis_header" "$PLUGINSDIR\hidpi-header.bmp"
        StrCpy $G_BmpPath "$PLUGINSDIR\hidpi-header.bmp"
        Call ${UN}ScaledBitmap
        ${If} $G_Bmp != 0
            SendMessage $0 0x172 0 $G_Bmp $G_ArtOld   ; STM_SETIMAGE
            ${If} $G_ArtOld != 0
            ${AndIf} $G_ArtOld != $G_Bmp
                System::Call 'gdi32::DeleteObject(p $G_ArtOld)'
            ${EndIf}
        ${EndIf}
    ${EndIf}
    Pop $9
    Pop $8
    Pop $7
    Pop $0
FunctionEnd
!macroend
!insertmacro SCALED_BITMAP_FN ""
!insertmacro SCALED_BITMAP_FN "un."

; WizardArt CTL BMPVAR -- refit the welcome/finish image in control CTL. MUI
; frees BMPVAR when the page closes, so it is pointed at the new bitmap.
!macro WizardArt CTL BMPVAR
    Push $7
    Push $8
    Push $9
    !insertmacro CtlSize ${CTL}
    !insertmacro PickTier 164 $G_BmpW
    !insertmacro ArtFile "${ART_DIR}\nsis_welcome" "$PLUGINSDIR\hidpi-wizard.bmp"
    StrCpy $G_BmpPath "$PLUGINSDIR\hidpi-wizard.bmp"
    Call ScaledBitmap
    ${If} $G_Bmp != 0
        SendMessage ${CTL} 0x172 0 $G_Bmp $G_ArtOld   ; STM_SETIMAGE
        ${If} $G_ArtOld != 0
        ${AndIf} $G_ArtOld != ${BMPVAR}
            System::Call 'gdi32::DeleteObject(p $G_ArtOld)'
        ${EndIf}
        ${If} ${BMPVAR} != 0
            System::Call 'gdi32::DeleteObject(p ${BMPVAR})'
        ${EndIf}
        StrCpy ${BMPVAR} $G_Bmp
    ${EndIf}
    Pop $9
    Pop $8
    Pop $7
!macroend
Function WelcomeShowArt
    !insertmacro WizardArt $mui.WelcomePage.Image $mui.WelcomePage.Image.Bitmap
FunctionEnd
Function FinishShowArt
    !insertmacro WizardArt $mui.FinishPage.Image $mui.FinishPage.Image.Bitmap
FunctionEnd

;--------------------------------
; Component logos (runtime#284, 2026-12-09) -- while a component installs, the
; install page shows its logo and name in a band above the progress bar:
;
;   +--------+  DXR Shell                      <- bold, 10 pt
;   |  logo  |  Execute: ...ShellSetup.exe /S  <- NSIS status line (moved)
;   +--------+  [=========progress=========]   <- NSIS progress bar (moved)
;   [ details list, full width, below the band                       ]
;
; The neutral DisplayXR logo shows before the first component and from
; -FinalizeBundleArp on. Each section switches the logo when it acts
; (installs, updates, checks, or removes); a section that does nothing leaves
; the previous one up, so skipped rows do not flicker.
;
; Why a control on the InstFiles page and not AddBrandingImage /
; SetBrandingImage: AddBrandingImage grows the OUTER MUI2 window by the image
; size on one side, on every page (welcome/finish included), and pushes the
; MUI2 header and buttons around; SetBrandingImage /IMGID can only reach
; controls of that outer window. A static control created on the InstFiles
; page itself, by the page's SHOW callback, keeps every other page untouched.
;
; Geometry is in dialog units (the page is 300x140 DLU, NSIS modern.exe
; dialog 106) and mapped with MapDialogRect, so it follows the dialog font.
; The bitmaps are LOGO_PX = 72 px squares (plus @2x / @3x tiers), pre-flattened
; onto the page colour (COLOR_BTNFACE, 240,240,240) by scripts/make_logo_bmps.py
; from the source PNGs in assets/logos/. The logo is fitted to the box's pixel
; width (G_LogoPx: 72 at 100 %, ~180 at 250 %; see "High-DPI artwork"); the
; static is SS_CENTERIMAGE, so a box a pixel taller or shorter centres it.
;
; Silent (/S) installs never show the page: G_LogoCtl stays "" and
; ShowLogo does nothing. Nothing here can fail an install: a missing bitmap
; just leaves the previous logo up.
;--------------------------------
!define LOGO_DIR "${__FILEDIR__}\assets\logos\bmp"
Var G_LogoCtl    ; HWND of the logo static ("" = no install page, e.g. /S)
Var G_LogoName   ; HWND of the bold name static
Var G_LogoKey    ; key of the logo on screen (no reload when unchanged)
Var G_LogoPx     ; side of the logo bitmap, px (the logo box's width)

; DlgRect: map a dialog-unit rect (left top right bottom) on dialog $0 to
; pixels: $5 x, $6 y, $7 width, $8 height. Clobbers $9.
!macro DlgRect L T R B
    System::Call '*(i ${L}, i ${T}, i ${R}, i ${B}) p.r9'
    System::Call 'user32::MapDialogRect(p r0, p r9)'
    System::Call '*$9(i .r5, i .r6, i .r7, i .r8)'
    System::Free $9
    IntOp $7 $7 - $5
    IntOp $8 $8 - $6
!macroend
!macro DlgPlace CTL L T R B
    !insertmacro DlgRect ${L} ${T} ${R} ${B}
    System::Call 'user32::SetWindowPos(p ${CTL}, p 0, i r5, i r6, i r7, i r8, i 0x14)'  ; SWP_NOZORDER|SWP_NOACTIVATE
!macroend
; LogoFile Key -- extract tier G_ArtTier of logo <Key> (PickTier first).
!macro LogoFile Key
    !insertmacro ArtFile "${LOGO_DIR}\${Key}" "$PLUGINSDIR\logo_${Key}.bmp"
!macroend

; ShowLogo Key Label -- put logo <Key> (assets/logos/bmp/<Key>.bmp) and Label up.
!macro ShowLogo Key Label
    Push "${Label}"
    Push "${Key}"
    Call SetComponentLogo
!macroend
; ComponentLogo -- a section's logo, shown only when the section will act:
; ticked (install / update / version check) or installed (removal).
!macro ComponentLogo SecIdx InstalledVar Key Label
    ${If} ${SectionIsSelected} ${SecIdx}
    ${OrIf} ${InstalledVar} == 1
        !insertmacro ShowLogo "${Key}" "${Label}"
    ${EndIf}
!macroend

Function InstFilesShowLogo
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    Push $5
    Push $6
    Push $7
    Push $8
    Push $9
    FindWindow $0 "#32770" "" $HWNDPARENT
    ${If} $0 == 0
        Goto logo_show_done
    ${EndIf}
    InitPluginsDir
    ; Logo side in px: the 48x44 DLU box's width (its height when that is
    ; clearly smaller), then the tier to extract for it.
    !insertmacro DlgRect 0 0 48 44
    StrCpy $G_LogoPx $7
    IntOp $9 $8 + 2
    ${If} $7 > $9
        StrCpy $G_LogoPx $8
    ${EndIf}
    !insertmacro PickTier 72 $G_LogoPx
    !insertmacro LogoFile "displayxr"
    !insertmacro LogoFile "displayxr-shell"
    !insertmacro LogoFile "mcp-tools"
    !insertmacro LogoFile "leia-sr"
    !insertmacro LogoFile "leia-conversion"
    !insertmacro LogoFile "open-conversion"
    !insertmacro LogoFile "open-conversion-model-builder"
    !insertmacro LogoFile "splat-viewer"
    !insertmacro LogoFile "model-viewer"
    !insertmacro LogoFile "media-player"
    !insertmacro LogoFile "avatar"
    !insertmacro LogoFile "earthview"
    !insertmacro LogoFile "marble"
!ifdef PLAY_VER
    !insertmacro LogoFile "dxr-play"
!endif
    !insertmacro LogoFile "browser"

    ; Move NSIS's own controls (status 1006, progress 1004, details list
    ; 1016, "Show details" 1027) to make room for the band.
    GetDlgItem $1 $0 1006
    GetDlgItem $2 $0 1004
    GetDlgItem $3 $0 1016
    GetDlgItem $4 $0 1027
    !insertmacro DlgPlace $1 56 20 300 30
    !insertmacro DlgPlace $2 56 31 300 42
    !insertmacro DlgPlace $3 0 52 300 140
    !insertmacro DlgPlace $4 1 52 61 66
    ; The list's one column was sized for the old rect; refit it the way
    ; NSIS sizes it (client width less a vertical scroll bar).
    System::Call '*(i, i, i, i) p.r9'
    System::Call 'user32::GetClientRect(p r3, p r9)'
    System::Call '*$9(i, i, i .r7, i)'
    System::Free $9
    System::Call 'user32::GetSystemMetrics(i 2) i .r8'   ; SM_CXVSCROLL
    IntOp $7 $7 - $8
    SendMessage $3 0x101E 0 $7   ; LVM_SETCOLUMNWIDTH

    ; Logo: WS_CHILD|WS_VISIBLE|SS_BITMAP|SS_CENTERIMAGE.
    !insertmacro DlgRect 0 0 48 44
    System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "", i 0x5000020E, i r5, i r6, i r7, i r8, p r0, p 0, p 0, p 0) p .r1'
    StrCpy $G_LogoCtl $1
    ; Name: WS_CHILD|WS_VISIBLE|SS_LEFTNOWORDWRAP|SS_NOPREFIX, bold 10 pt.
    !insertmacro DlgRect 56 2 300 15
    System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "", i 0x5000008C, i r5, i r6, i r7, i r8, p r0, p 0, p 0, p 0) p .r1'
    StrCpy $G_LogoName $1
    CreateFont $2 "$(^Font)" 10 700
    SendMessage $G_LogoName ${WM_SETFONT} $2 0
    StrCpy $G_LogoKey ""
    !insertmacro ShowLogo "displayxr" "DisplayXR"
  logo_show_done:
    Pop $9
    Pop $8
    Pop $7
    Pop $6
    Pop $5
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
FunctionEnd

; Stack in: key (top), label. Called from sections (the install thread);
; SendMessage to the page's controls is synchronous across threads.
Function SetComponentLogo
    Exch $R0        ; key
    Exch
    Exch $R1        ; label
    Push $R2
    Push $R3
    ${If} $G_LogoCtl != ""
    ${AndIf} $G_LogoCtl != 0
    ${AndIf} $G_LogoKey != $R0
        StrCpy $G_BmpPath "$PLUGINSDIR\logo_$R0.bmp"
        StrCpy $G_BmpW $G_LogoPx
        StrCpy $G_BmpH $G_LogoPx
        Call ScaledBitmap
        StrCpy $R2 $G_Bmp
        ${If} $R2 != 0
            StrCpy $G_LogoKey $R0
            SendMessage $G_LogoCtl 0x172 0 $R2 $R3   ; STM_SETIMAGE -> previous bitmap
            ${If} $R3 != 0
                System::Call 'gdi32::DeleteObject(p R3)'
            ${EndIf}
            SendMessage $G_LogoName ${WM_SETTEXT} 0 "STR:$R1"
        ${EndIf}
    ${EndIf}
    Pop $R3
    Pop $R2
    Pop $R1
    Pop $R0
FunctionEnd

;--------------------------------
; ChildRemoved -- log the exit code of a Modify-remove uninstall. Recorded
; as a failure but never fatal. NOTE: an NSIS uninstaller run without
; `_?=<dir>` re-launches itself from %TEMP% and returns at once, so this
; code is usually the launcher's (0); it is logged for the cases where the
; launch itself fails.
;--------------------------------
!macro ChildRemoved Human Code
    DetailPrint "  ${Human} uninstaller exit code: ${Code}"
    ${BLog} "${Human}: removed (installed but not ticked), uninstaller exit code ${Code}."
    ${If} ${Code} != 0
        StrCpy $G_ChildFailures "$G_ChildFailures${Human} (remove)=${Code}; "
    ${EndIf}
!macroend

;--------------------------------
; ExecChild -- ExecWait a child installer/uninstaller and leave its exit code
; in $0, or "could-not-start" when Windows could not launch it at all
; (missing file, blocked by AV, bad UninstallString).
;
; ExecWait with an output variable reports a failed launch ONLY through the
; error flag and leaves the variable untouched, so $0 kept whatever it held
; before -- usually "0" from an earlier nsExec Pop -- and a child that never
; ran read as a clean exit (#103). Every caller tests `$0 != 0` (a LogicLib
; string compare), which treats "could-not-start" as a failure.
;
; Args: CmdLine (the full quoted command line)
;--------------------------------
!macro ExecChild CmdLine
    StrCpy $0 ""
    ClearErrors
    ExecWait '${CmdLine}' $0
    ${If} ${Errors}
        StrCpy $0 "could-not-start"
    ${EndIf}
!macroend

;--------------------------------
; UpgradeOrSkip — for an ALREADY-installed component, re-run its staged
; sub-installer /S only when the bundle's pinned target version is strictly
; newer than what's installed (#346). Never downgrades.
;
; ${VersionCompare} A B $R0 → $R0: 0 = equal, 1 = A(first) newer,
; 2 = B(second) newer  (NSIS WordFunc.nsh convention). We pass
; installed-first, target-second, so "target newer" ⇒ $R0 == 2 ⇒ upgrade.
; Inverting the argument order silently disables all upgrades.
;
; ExtraArgs: extra switches for the child's silent run — "/NOSTART" for
; children that would otherwise launch displayxr-service mid-chain
; (runtime, leia-plugin; #461 on the runtime repo), "" for the rest. Older child
; installers ignore unknown switches, so passing it is always safe.
;
; IsRuntime: 1 for the runtime (a failure stops the chain), else 0 -- see
; ChildFailed.
;
; Args: InstalledVer (a $Var)  TargetVer (literal)  ExeName  Human  ExtraArgs  IsRuntime
;--------------------------------
!macro UpgradeOrSkip InstalledVer TargetVer ExeName Human ExtraArgs IsRuntime
    ${VersionCompare} "${InstalledVer}" "${TargetVer}" $R0
    ${If} $R0 == 2
        DetailPrint "Upgrading ${Human} (${InstalledVer} -> ${TargetVer})..."
        ${BLog} "${Human}: upgrading ${InstalledVer} to ${TargetVer}."
        File "${BUNDLE_STAGE}\${ExeName}"
        StrCpy $G_ChildExe   "${ExeName}"
        StrCpy $G_ChildHuman "${Human}"
        StrCpy $G_ChildArgs  "${ExtraArgs}"
        Call RunChildInstaller
        ${If} $0 != 0
            !insertmacro ChildFailed "${Human}" $0 ${IsRuntime}
        ${EndIf}
        Delete "$INSTDIR\${ExeName}"
    ${Else}
        DetailPrint "${Human} ${InstalledVer} is current (target ${TargetVer}) - skipping."
        ${BLog} "${Human}: skipped, ${InstalledVer} is installed and current (bundle pin ${TargetVer})."
    ${EndIf}
!macroend

;--------------------------------
; RunChildInstaller — run one staged child installer silently, and turn the
; runtime installer's "DLL in use" exit into a choice instead of a dead end
; (displayxr-runtime#2075).
;
; Exit code 6 means "a program is using DisplayXRClient.dll; nothing was
; changed" (runtime #1733). It is distinct from a real failure (2), and the
; runtime installer writes the programs it could name to
; HKLM\Software\DisplayXR\Runtime\LastInstallBlockers for exactly this caller:
; under /S it has no window of its own. The bundle used to print a bare
; "exited with code 6", which tells the user nothing they can act on.
;
; On 6, show the named programs and offer:
;   Yes    = re-run with /CLOSEAPPS. The runtime installer then asks each
;            holder to close normally (Restart Manager, never a force kill).
;            We only pass it after the user says yes, because closing a
;            user's programs is their call.
;   No     = the user closed them; re-run as-is.
;   Cancel = stop. $0 stays 6 and the caller aborts the bundle as before.
; Only the runtime installer exits 6 today. Other children never trip this,
; and older runtime installers ignore /CLOSEAPPS, so it is safe for any child.
;
; In:  $G_ChildExe (staged filename in $INSTDIR), $G_ChildHuman, $G_ChildArgs
; Out: $0 = the child's final exit code, or "could-not-start" (see ExecChild)
;--------------------------------
Var G_ChildExe
Var G_ChildHuman
Var G_ChildArgs
Var G_ChildRan   ; 1 once any child installer/uninstaller has run (gates the volume flush)

Function RunChildInstaller
    Push $R6
    Push $R7
    StrCpy $R6 ""            ; extra switches for a retry run
  rci_run:
    StrCpy $G_ChildRan 1
    ${BLog} "$G_ChildHuman: running $G_ChildExe /S $G_ChildArgs$R6"
    !insertmacro ExecChild '"$INSTDIR\$G_ChildExe" /S $G_ChildArgs$R6'
    ${If} $0 == 0
        ${BLog} "$G_ChildHuman: installed (installer exit code 0)."
    ${EndIf}
    StrCmp $0 "6" 0 rci_done

    ReadRegStr $R7 HKLM "Software\DisplayXR\Runtime" "LastInstallBlockers"
    ${If} $R7 == ""
        StrCpy $R7 "  - (Windows did not say which program.)"
    ${EndIf}
    DetailPrint "$G_ChildHuman cannot update: DisplayXRClient.dll is in use by:"
    DetailPrint "$R7"
    ${BLog} "$G_ChildHuman: installer exit code 6, DisplayXRClient.dll is in use by:$\r$\n$R7"
    ${If} ${Silent}
        ${BLog} "$G_ChildHuman: not retried (a silent run answers Cancel to the close-programs prompt)."
    ${EndIf}
    MessageBox MB_YESNOCANCEL|MB_ICONEXCLAMATION "$G_ChildHuman can't update while these programs are using it:$\r$\n$\r$\n$R7$\r$\n$\r$\nClose every OpenXR application, including any web browser tab that has shown a WebXR page.$\r$\n$\r$\nYes$\t= close them for me (each is asked to close normally, so unsaved work can still be saved)$\r$\nNo$\t= I closed them myself, try again$\r$\nCancel$\t= stop the installation (the installed runtime is unchanged)" /SD IDCANCEL IDYES rci_close IDNO rci_retry
    Goto rci_done
  rci_close:
    StrCpy $R6 " /CLOSEAPPS"
    DetailPrint "Retrying $G_ChildHuman, asking the programs above to close..."
    ${BLog} "$G_ChildHuman: retrying with /CLOSEAPPS (Yes was chosen)."
    Goto rci_run
  rci_retry:
    StrCpy $R6 ""
    DetailPrint "Retrying $G_ChildHuman..."
    ${BLog} "$G_ChildHuman: retrying (No was chosen: the programs were closed by hand)."
    Goto rci_run

  rci_done:
    Pop $R7
    Pop $R6
FunctionEnd

;--------------------------------
; CatalogInstall — install, update or repair a component this bundle does NOT
; embed: DXR Avatar and DXR EarthView (unticked by default since 2026-11-30,
; so a bundle that does not install them does not carry them either), and
; DXR Model Builder (a research item: the catalog never installs it unless it
; is named, which ticking its row does), and DXR Browser (a full standalone
; browser, a ~220 MB download: carrying it in the .exe would roughly double
; the bundle for every user).
;
; The bundle has no downloader of its own and must not grow one. It runs the
; dxr-get.exe the runtime child just installed (or that was already there):
;   dxr-get install <id> --yes --no-runtime --no-start-service
; which is the engine behind the runtime installer's catalog page, the
; Dashboard and `displayxr-cli catalog`: it reads the signed catalog, downloads
; the demo's installer from its GitHub release, checks size, SHA-256 and the
; Authenticode signer, runs it with /S and leaves a receipt
; (displayxr-runtime docs/specs/runtime/dxr-get.md). It installs the catalog's
; version, which is the current versions.json pin: the one this bundle was
; built with, or a newer one. --no-runtime: never a second runtime installer;
; --no-start-service: -FinalizeBundleArp restarts the service once (an app
; install does not touch the service anyway).
;
; Bounded like the runtime installer's catalog calls (#2841): nsExec /TIMEOUT
; counts time without output, and dxr-get prints a line every 30 s while a
; component installer runs.
;
; No connection (dxr-get exit 10/11): said once, in words, and every later
; catalog component in this run is skipped without trying again. A failure
; never stops the chain; it is recorded like a failed child (exit code 3,
; LastChildFailure), because what the user asked for was not installed.
;
; In:  $G_ChildHuman (name), $G_CatId (catalog item id)
; Out: $0 = dxr-get's exit code, or "no-dxr-get" / "timeout" / "error"
;--------------------------------
; Third-party licences: names and state (see "Third-party licences" below).
!define LIC_NAME1 "LeiaSR Runtime"
!define LIC_NAME2 "Leia conversion runtime"
Var G_LicArgs          ; install time: the acceptances, then --front-end/--accepted-by ("" = none)
Var G_LicNotAccepted   ; "<name>; " for each prerequisite left out for its licence
Var G_LicCurName       ; LicencePage in: the prerequisite's name
Var G_LicCurState      ; LicencePage in: "show" (text in G_LicCurFile) or "error"; out: "error" if the text could not be loaded
Var G_LicCurWhy        ; LicencePage in: why there is no text ("error")
Var G_LicCurUrl        ; LicencePage in: where the catalog says the licence is published
Var G_LicCurFile       ; LicencePage in: the verified text, UTF-16 LE
Var G_LicCurChk        ; LicencePage out: the checkbox
!macro LIC_SLOT_VARS N
Var G_Lic${N}State     ; "" = not checked, "none" = no page, "show" = text shown, "error" = page without text
Var G_Lic${N}Why       ; why "none" / "error", for the log
Var G_Lic${N}Sha       ; the hash the page offers to accept
Var G_Lic${N}Url
Var G_Lic${N}Agreed    ; 1 = its box was ticked when Next was clicked
!macroend
!insertmacro LIC_SLOT_VARS 1
!ifdef LEIACONV_EXE
!insertmacro LIC_SLOT_VARS 2
!endif

Var G_CatId
Var G_CatOffline   ; 1 once dxr-get reported no connection in this run
Var G_CatQuietOffline ; 1 while a default-ticked item (Model Builder, Browser) runs: offline = quiet skip, not a failure

Function CatalogInstall
    Push $R1
    Push $R2

    ReadRegStr $R1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    ${If} $R1 == ""
    ${OrIfNot} ${FileExists} "$R1\dxr-get.exe"
        StrCpy $0 "no-dxr-get"
        StrCpy $R2 "the installed DisplayXR Runtime has no dxr-get.exe to download it with"
        Goto ci_failed
    ${EndIf}
    ${If} $G_CatOffline == 1
        StrCpy $0 10
        StrCpy $R2 "no internet connection (the DisplayXR Catalog could not be reached)"
        Goto ci_failed
    ${EndIf}

    StrCpy $G_ChildRan 1
    DetailPrint "Downloading $G_ChildHuman from the DisplayXR Catalog (dxr-get install $G_CatId)..."
    ${BLog} "$G_ChildHuman: running $\"$R1\dxr-get.exe$\" install $G_CatId --yes --no-runtime --no-start-service$G_LicArgs"
    nsExec::ExecToLog /TIMEOUT=600000 '"$R1\dxr-get.exe" install $G_CatId --yes --no-runtime --no-start-service$G_LicArgs'
    Pop $0
    ${If} $0 == 0
        DetailPrint "$G_ChildHuman - done."
        ${BLog} "$G_ChildHuman: installed (dxr-get exit code 0)."
        Goto ci_done
    ${EndIf}
    ; 45: installed; only the record of a licence acceptance could not be
    ; written (dxr-get.md § Exit codes). Success with a warning, never a failure.
    ${If} $0 == 45
        DetailPrint "$G_ChildHuman - done. Warning: the record of the licence acceptance could not be written; it will be asked for again."
        ${BLog} "$G_ChildHuman: installed, but the licence acceptance was not recorded (dxr-get exit code 45). Not a failure."
        Goto ci_done
    ${EndIf}
    ; 44: it would install third-party software whose licence is not accepted.
    ; A skip, not a failure (see "Third-party licences"); the Dashboard and the
    ; CLI show that licence and ask.
    ${If} $0 == 44
        StrCpy $G_LicNotAccepted "$G_LicNotAccepted$G_ChildHuman (a prerequisite's licence); "
        DetailPrint "$G_ChildHuman was not installed: it installs third-party software whose licence must be accepted first. Install it from the DisplayXR Dashboard (Apps), which shows the licence and asks, or with: $\"$R1\displayxr-cli.exe$\" catalog install $G_CatId. This is not an error."
        ${BLog} "$G_ChildHuman: NOT installed, a prerequisite's licence is not accepted (dxr-get exit 44). Not counted as a failure; recorded as LicencesNotAccepted. To accept it: the DisplayXR Dashboard (Apps), or $\"$R1\displayxr-cli.exe$\" catalog install $G_CatId."
        Goto ci_done
    ${EndIf}

    ; Exit codes: displayxr-runtime docs/specs/runtime/dxr-get.md § Exit codes.
    ; nsExec's own two answers are words, not numbers.
    StrCpy $R2 "dxr-get reported $0"
    ${If} $0 == "timeout"
        StrCpy $R2 "the download stopped answering and was ended after 10 minutes"
    ${ElseIf} $0 == "error"
        StrCpy $R2 "dxr-get could not be started"
    ${ElseIf} $0 == 10
        StrCpy $R2 "no internet connection (the DisplayXR Catalog could not be reached)"
        StrCpy $G_CatOffline 1
    ${ElseIf} $0 == 11
        StrCpy $R2 "the DisplayXR Catalog failed its signature check"
        StrCpy $G_CatOffline 1
    ${ElseIf} $0 == 20
        StrCpy $R2 "the download failed"
    ${ElseIf} $0 == 21
        StrCpy $R2 "the download failed verification and was discarded"
    ${ElseIf} $0 == 30
        StrCpy $R2 "its installer reported an error"
    ${ElseIf} $0 == 40
        StrCpy $R2 "the DisplayXR Catalog has no signed Windows build of it right now"
    ${ElseIf} $0 == 41
        StrCpy $R2 "it needs a newer DisplayXR Runtime"
    ${ElseIf} $0 == 50
        StrCpy $R2 "dxr-get was not running elevated"
    ${EndIf}

  ci_failed:
    ; A default-ticked optional item (the Model Builder, the Browser) on a PC without a
    ; connection: the user did not ask for it, so its absence is not a failure.
    ; No message box, no failure record, no exit code 3 - one log line, and
    ; the way to add it later.
    ${If} $G_CatQuietOffline == 1
        ${If} $0 == 10
        ${OrIf} $0 == 11
            DetailPrint "$G_ChildHuman skipped: $R2. Add it later from the DisplayXR Dashboard (Apps), or with: $\"$R1\displayxr-cli.exe$\" catalog install $G_CatId"
            ${BLog} "$G_ChildHuman: skipped (optional, default-ticked), $R2 (dxr-get exit $0); not counted as a failure."
            Goto ci_done
        ${EndIf}
    ${EndIf}
    DetailPrint "ERROR: $G_ChildHuman was not installed: $R2 (dxr-get exit $0)."
    ${BLog} "$G_ChildHuman: FAILED, $R2 (dxr-get exit $0)."
    StrCpy $G_ChildFailures "$G_ChildFailures$G_ChildHuman=dxr-get $0; "
    ${If} $0 == 10
    ${OrIf} $0 == 11
        MessageBox MB_OK|MB_ICONEXCLAMATION "$G_ChildHuman was not installed: it is downloaded when you tick it, and $R2.$\n$\nEverything else is being installed as usual. To add $G_ChildHuman later, install it from the DisplayXR Dashboard (Apps), or run this installer again when you are online, or run:$\n$\n    $\"$R1\displayxr-cli.exe$\" catalog install $G_CatId" /SD IDOK
    ${Else}
        MessageBox MB_OK|MB_ICONEXCLAMATION "$G_ChildHuman was not installed: $R2 (dxr-get exit $0).$\n$\nThe other components are still being installed. Run this installer again to retry $G_ChildHuman, or install it from the DisplayXR Dashboard (Apps)." /SD IDOK
    ${EndIf}

  ci_done:
    Pop $R2
    Pop $R1
FunctionEnd

;--------------------------------
; Third-party licences (displayxr-runtime#2979; dxr-get.md, "Third-party
; licence acceptance").
;
; The LeiaSR runtime and the Leia conversion runtime are the display maker's
; software. dxr-get installs them with their own installers, run silently, so
; their own licence screens never appear; it therefore refuses to run such an
; installer (exit 44, before anything is downloaded) until that exact licence
; text is accepted: --accept-license "<name>=<sha256 of the text>", or an
; acceptance already recorded on this PC for that same hash.
;
; WHERE THE BUNDLE ASKS. A licence page must come before the install page, but
; the dxr-get.exe the install uses is laid down by the runtime child DURING the
; install. So the bundle carries its own copy (dxr-get.exe, the asset of the
; pinned runtime release, staged by build-bundle.bat) and, after the
; components page, asks it - the same engine and the same signed catalog the
; install asks a minute later - whether this run would install that runtime
; (its section ticked, a Leia SR display detected, the runtime missing and
; installable) and whether its licence still needs accepting. Only then is its
; page shown: the text from `dxr-get terms`, checked against the catalog's hash
; again by catalog-terms.ps1, and an UNTICKED "I agree" box. Every other run,
; including an upgrade on a PC that already has the runtime, shows nothing.
;
; ACCEPTING = ticking the box. The install then passes
;   --accept-license "<name>=<sha256>" --front-end bundle --accepted-by "<user>"
; to the dxr-get calls that install the runtime. dxr-get records the
; acceptance and establishes who accepted itself; --accepted-by is a hint.
; DECLINING = leaving it unticked: that runtime is not installed, which the
; details and the install log say, with how to accept it later; everything
; else installs. A SILENT run (/S) accepts only what /ACCEPT_LICENSES names,
; the runtime installer's switch:
;   /ACCEPT_LICENSES="LeiaSR Runtime=<sha256>,Leia conversion runtime=<sha256>"
; (the whole switch in quotes works too; names other than these two are
; ignored). Without it: skipped and logged. An interactive run ignores the
; switch: there the pages decide.
;
; NOT A FAILURE. A licence not accepted leaves the exit code alone (0 when
; nothing else failed) and adds nothing to LastChildFailure: it is the user's
; decision, or the unattended caller's, and nothing that was asked for failed.
; A non-zero code would make deployment tools retry, or flag, a PC whose
; install did exactly what it was told. The install log ends with what was
; left out and why.
;--------------------------------
; (The names and variables are declared above CatalogInstall, which uses them.)

; LicAddPair: in: name, then sha256 on top of the stack (push the name first).
; Appends ` --accept-license "<name>=<sha>"` to $G_LicArgs when the name has no
; double quote and the hash is exactly 64 hex digits; otherwise drops it, logged.
Function LicAddPair
    Exch $1 ; sha
    Exch
    Exch $0 ; name
    Push $2
    Push $3
    StrLen $2 $1
    StrCmp $2 64 0 lic_ap_bad
    StrCmp $0 "" lic_ap_bad
    StrCpy $2 0
  lic_ap_hex:
    StrCpy $3 $1 1 $2
    StrCmp $3 "" lic_ap_name
    Push $3
    Call LicIsHex
    Pop $3
    StrCmp $3 1 0 lic_ap_bad
    IntOp $2 $2 + 1
    Goto lic_ap_hex
  lic_ap_name:
    StrCpy $2 0
  lic_ap_q:
    StrCpy $3 $0 1 $2
    StrCmp $3 "" lic_ap_ok
    StrCmp $3 '"' lic_ap_bad
    IntOp $2 $2 + 1
    Goto lic_ap_q
  lic_ap_ok:
    StrCpy $G_LicArgs '$G_LicArgs --accept-license "$0=$1"'
    ${BLog} "Third-party licences: accepting $0 (sha256 $1)."
    Goto lic_ap_done
  lic_ap_bad:
    ${BLog} "Third-party licences: a malformed acceptance is ignored (name '$0', sha256 '$1'): it needs <name>=<64 hex digits>."
  lic_ap_done:
    Pop $3
    Pop $2
    Pop $0
    Pop $1
FunctionEnd

; LicIsHex: in: one character on the stack. out: 1 when it is a hex digit, else 0.
Function LicIsHex
    Exch $0
    Push $1
    Push $2
    StrCpy $1 0
  lic_ih_loop:
    StrCpy $2 "0123456789abcdefABCDEF" 1 $1
    StrCmp $2 "" lic_ih_no
    StrCmp $2 $0 lic_ih_yes
    IntOp $1 $1 + 1
    Goto lic_ih_loop
  lic_ih_yes:
    StrCpy $0 1
    Goto lic_ih_done
  lic_ih_no:
    StrCpy $0 0
  lic_ih_done:
    Pop $2
    Pop $1
    Exch $0
FunctionEnd

; LicQuotedAccept: in: the command line on the stack. out: the value of a
; switch given whole in quotes ("/ACCEPT_LICENSES=a b=..."), up to its closing
; quote, or "". GetOptions does not look inside quotes.
Function LicQuotedAccept
    Exch $0
    Push $1
    Push $2
    Push $3
    StrCpy $1 0
    StrCpy $3 ""
  lic_qa_loop:
    StrCpy $2 $0 1 $1
    StrCmp $2 "" lic_qa_done
    StrCpy $2 $0 18 $1
    ${If} $2 == '"/ACCEPT_LICENSES='
        IntOp $1 $1 + 18
        StrCpy $3 $0 "" $1
        StrCpy $1 0
      lic_qa_end:
        StrCpy $2 $3 1 $1
        StrCmp $2 "" lic_qa_cut
        StrCmp $2 '"' lic_qa_cut
        IntOp $1 $1 + 1
        Goto lic_qa_end
      lic_qa_cut:
        StrCpy $3 $3 $1
        Goto lic_qa_done
    ${EndIf}
    IntOp $1 $1 + 1
    Goto lic_qa_loop
  lic_qa_done:
    StrCpy $0 $3
    Pop $3
    Pop $2
    Pop $1
    Exch $0
FunctionEnd

; LicParseAccept: in: the /ACCEPT_LICENSES value on the stack
; ("name=sha,name=sha"). Each pair is split at its LAST '='; a pair naming
; one of this bundle's two prerequisites goes to LicAddPair, any other is
; logged and ignored (it keeps the dxr-get command lines short).
Function LicParseAccept
    Exch $0
    Push $1
    Push $2
    Push $3
    Push $4
  lic_pa_next:
    StrCmp $0 "" lic_pa_done
    StrCpy $2 0
  lic_pa_comma:
    StrCpy $3 $0 1 $2
    StrCmp $3 "" lic_pa_split
    StrCmp $3 "," lic_pa_split
    IntOp $2 $2 + 1
    Goto lic_pa_comma
  lic_pa_split:
    StrCpy $1 $0 $2
    IntOp $2 $2 + 1
    StrCpy $0 $0 "" $2
  lic_pa_lt:
    StrCpy $3 $1 1
    StrCmp $3 " " 0 lic_pa_rt
    StrCpy $1 $1 "" 1
    Goto lic_pa_lt
  lic_pa_rt:
    StrCpy $3 $1 1 -1
    StrCmp $3 " " 0 lic_pa_last
    StrCpy $1 $1 -1
    Goto lic_pa_rt
  lic_pa_last:
    StrCmp $1 "" lic_pa_next
    StrLen $2 $1
  lic_pa_eq:
    IntOp $2 $2 - 1
    IntCmp $2 0 lic_pa_bad lic_pa_bad
    StrCpy $3 $1 1 $2
    StrCmp $3 "=" 0 lic_pa_eq
    StrCpy $3 $1 $2
    IntOp $2 $2 + 1
    StrCpy $4 $1 "" $2
    ${If} $3 == "${LIC_NAME1}"
    ${OrIf} $3 == "${LIC_NAME2}"
        Push $3
        Push $4
        Call LicAddPair
    ${Else}
        ${BLog} "Third-party licences: /ACCEPT_LICENSES names '$3', which this bundle does not install; ignored."
    ${EndIf}
    Goto lic_pa_next
  lic_pa_bad:
    ${BLog} "Third-party licences: /ACCEPT_LICENSES entry without <name>=<sha256> is ignored: $1"
    Goto lic_pa_next
  lic_pa_done:
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
FunctionEnd

; LicSessionUser: out (stack): DOMAIN\user signed in to the session this
; installer runs in (the person at the wizard, also when an administrator's
; password elevated it), or "". Only --accepted-by's hint: dxr-get finds the
; user itself for the record.
Function LicSessionUser
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    StrCpy $0 ""
    System::Call 'wtsapi32::WTSQuerySessionInformationW(p 0, i -1, i 5, *p .r1, *i .r2) i .r3'
    ${If} $3 != 0
        System::Call 'kernel32::lstrcpynW(w .r4, p r1, i 256)'
        System::Call 'wtsapi32::WTSFreeMemory(p r1)'
        StrCpy $0 $4
        System::Call 'wtsapi32::WTSQuerySessionInformationW(p 0, i -1, i 7, *p .r1, *i .r2) i .r3'
        ${If} $3 != 0
            System::Call 'kernel32::lstrcpynW(w .r4, p r1, i 256)'
            System::Call 'wtsapi32::WTSFreeMemory(p r1)'
            ${If} $4 != ""
            ${AndIf} $0 != ""
                StrCpy $0 "$4\$0"
            ${EndIf}
        ${EndIf}
    ${EndIf}
    ; It goes inside a quoted argument: a value that could end it is dropped.
    StrCpy $1 0
  lic_su_q:
    StrCpy $2 $0 1 $1
    StrCmp $2 "" lic_su_done
    StrCmp $2 '"' 0 +3
    StrCpy $0 ""
    Goto lic_su_done
    IntOp $1 $1 + 1
    Goto lic_su_q
  lic_su_done:
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Exch $0
FunctionEnd

; LicSlotArgs N Name: log what licence page N did and, when its box was
; ticked over a text that was shown, accept that text.
!macro LicSlotArgs N Name
    ${If} $G_Lic${N}State == ""
        ${BLog} "Third-party licence ${Name}: no page (its component is not ticked)."
    ${ElseIf} $G_Lic${N}State == "none"
        ${BLog} "Third-party licence ${Name}: no page - $G_Lic${N}Why."
    ${ElseIf} $G_Lic${N}State == "error"
        ${BLog} "Third-party licence ${Name}: page shown WITHOUT the text ($G_Lic${N}Why); nothing could be accepted."
    ${ElseIf} $G_Lic${N}Agreed == 1
        ${BLog} "Third-party licence ${Name}: page shown, 'I agree' ticked."
        Push "${Name}"
        Push $G_Lic${N}Sha
        Call LicAddPair
    ${Else}
        ${BLog} "Third-party licence ${Name}: page shown, 'I agree' NOT ticked (declined)."
    ${EndIf}
!macroend

; LicBuildArgs: at the start of the install (after StartInstallLog), turn the
; pages' answers (or, silent, /ACCEPT_LICENSES) into $G_LicArgs.
Function LicBuildArgs
    Push $0
    Push $1
    StrCpy $G_LicArgs ""
    StrCpy $G_LicNotAccepted ""
    ${If} ${Silent}
        ${GetParameters} $0
        ClearErrors
        ${GetOptions} $0 "/ACCEPT_LICENSES=" $1
        ${If} ${Errors}
            Push $0
            Call LicQuotedAccept
            Pop $1
        ${EndIf}
        ClearErrors
        ${If} $1 == ""
            ${BLog} "Third-party licences: silent run without /ACCEPT_LICENSES - none accepted; a display-maker runtime that needs its licence accepted is skipped."
        ${Else}
            Push $1
            Call LicParseAccept
        ${EndIf}
    ${Else}
        !insertmacro LicSlotArgs 1 "${LIC_NAME1}"
!ifdef LEIACONV_EXE
        !insertmacro LicSlotArgs 2 "${LIC_NAME2}"
!endif
    ${EndIf}
    ${If} $G_LicArgs != ""
        StrCpy $G_LicArgs "$G_LicArgs --front-end bundle"
        Call LicSessionUser
        Pop $0
        ${If} $0 != ""
            StrCpy $G_LicArgs '$G_LicArgs --accepted-by "$0"'
        ${EndIf}
    ${EndIf}
    Pop $1
    Pop $0
FunctionEnd

; LicSkip Name Human Item Slot: dxr-get refused to install the ${Human}
; because the ${Name} licence is not accepted (exit 44). A skip, never a
; failure: no LastChildFailure, no exit code, never an error box; recorded as
; LicencesNotAccepted (-FinalizeBundleArp). Says why and how to accept it
; later. In: $R1 = runtime InstallPath. Clobbers $R5.
!macro LicSkip Name Human Item Slot
    StrCpy $G_LicNotAccepted "$G_LicNotAccepted${Name}; "
    ${If} ${Silent}
        StrCpy $R5 "this unattended run did not accept it (/ACCEPT_LICENSES)"
    ${ElseIf} $G_Lic${Slot}Agreed == 1
        StrCpy $R5 "the catalog's licence text changed after it was shown"
    ${ElseIf} $G_Lic${Slot}State == "show"
        StrCpy $R5 "$\"I agree$\" was not ticked on its licence page"
    ${ElseIf} $G_Lic${Slot}State == "error"
        StrCpy $R5 "its licence text could not be shown ($G_Lic${Slot}Why), so it could not be accepted"
    ${Else}
        StrCpy $R5 "its licence page was not shown ($G_Lic${Slot}Why)"
    ${EndIf}
    DetailPrint "The ${Human} was not installed: it needs your acceptance of the ${Name} licence, and $R5. This is not an error; everything else is installed."
    DetailPrint "  To accept it later: open the DisplayXR Dashboard (Apps), which shows the licence and asks; or run $\"$R1\displayxr-cli.exe$\" catalog install ${Item}; or run this installer again and tick $\"I agree$\" (unattended: /ACCEPT_LICENSES=$\"${Name}=<sha256>$\"; text and sha256: $\"$R1\dxr-get.exe$\" terms $\"${Name}$\")."
    ${BLog} "${Human}: NOT installed, licence not accepted (dxr-get exit 44): $R5. Not counted as a failure; recorded as LicencesNotAccepted. To accept it: the DisplayXR Dashboard (Apps); or $\"$R1\displayxr-cli.exe$\" catalog install ${Item}; or run the bundle again and tick 'I agree' on its licence page; unattended, pass /ACCEPT_LICENSES=$\"${Name}=<sha256>$\" (text and sha256: $\"$R1\dxr-get.exe$\" terms $\"${Name}$\")."
    ; A box only when it would surprise: never after a deliberate decline.
    ${IfNot} ${Silent}
    ${AndIfNot} $G_Lic${Slot}State == "show"
        MessageBox MB_OK|MB_ICONINFORMATION "The ${Human} for your 3D display was not installed: it needs your acceptance of the ${Name} licence, and $R5.$\n$\nEverything else is being installed. To add it, open the DisplayXR Dashboard (Apps), which shows the licence and asks, or run this installer again and accept the licence on its licence page." /SD IDOK
    ${ElseIf} $G_Lic${Slot}Agreed == 1
        MessageBox MB_OK|MB_ICONINFORMATION "The ${Human} for your 3D display was not installed: $R5.$\n$\nEverything else is being installed. To add it, open the DisplayXR Dashboard (Apps), or run this installer again and accept the new licence text on its licence page." /SD IDOK
    ${EndIf}
!macroend

;--------------------------------
; LeiaSRViaCatalog: on a PC with a Leia SR display and no LeiaSR runtime, install
; the Leia SR plug-in through the DisplayXR Catalog, which installs the LeiaSR
; runtime first (an external prerequisite of the catalog's `leia-sr` item, fetched
; from the display maker's official download, size/SHA-256/Authenticode checked,
; installed /S /SOURCE=displayxr). It runs `dxr-get ensure-for leia-sr` first and
; `install leia-sr` second: `install` alone does nothing at all when the plug-in is
; already at the catalog's version, missing LeiaSR or not, and still exits 0 (the
; trap LeiaConvRuntimeViaCatalog met with leia-conversion). `ensure-for` installs
; what the item NEEDS (the LeiaSR runtime); `install` then brings the plug-in to
; the catalog's version, a no-op when it already is. Everywhere else, and whenever this cannot run
; (no dxr-get, offline, a failure), the section installs the plug-in it embeds,
; exactly as before. The bundle ticks the plug-in on EVERY PC, so this must never
; fetch LeiaSR (~270 MB, system services) without a detected Leia display: the
; decision is the catalog's own `detected: high` (EDID match) for leia-sr AND its
; LeiaSR prerequisite reading unmet AND installable. A present LeiaSR, any version,
; is never touched here.
;
; Out: $0 = "done" when the catalog installed the plug-in (and LeiaSR); otherwise
;      the reason it did not, for the log.
;--------------------------------
Var G_LeiaSRDecision

; LsrField: field N (1-based) of a "|"-separated string, "" when absent.
!macro LsrField Str N Out
    ClearErrors
    ${WordFind} "${Str}" "|" "E+${N}" ${Out}
    ${If} ${Errors}
        !if ${N} == 1
            StrCpy ${Out} "${Str}"   ; no "|" at all: the whole answer
        !else
            StrCpy ${Out} ""
        !endif
    ${EndIf}
!macroend

; CatPrereqQuery: run catalog-prereq.ps1 (extracted to $PLUGINSDIR in .onInit)
; and leave its exit code in $1 and its one line, newlines stripped, in $2:
; "<decision>|<detected>|<met>|<installable>|<action>|<dxr-get exit>", or
; "error|<why>". The query is a script file, not a -Command string: an NSIS
; string holds 1023 chars, and the inlined leia-conversion query outgrew that
; in bundle v2.9.57 (cut short, PowerShell "Missing ]", so the conversion
; runtime decision never ran).
; In: DxrGet = the dxr-get.exe to ask: the installed runtime's
; ("$R1\dxr-get.exe") at install time, the bundle's own copy before it (the
; licence pages). Clobbers $3 (left = the powershell.exe path).
!macro CatPrereqQuery DxrGet DetectItem Item Prereq
    StrCpy $3 "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
    ${IfNot} ${FileExists} $3
        StrCpy $3 "$SYSDIR\WindowsPowerShell\v1.0\powershell.exe"
    ${EndIf}
    nsExec::ExecToStack /TIMEOUT=120000 '"$3" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\catalog-prereq.ps1" -DxrGet "${DxrGet}" -DetectItem "${DetectItem}" -Item "${Item}" -Prereq "${Prereq}"'
    Pop $1
    Pop $2
    ${WordReplace} "$2" "$\r" "" "+" $2
    ${WordReplace} "$2" "$\n" "" "+" $2
!macroend

; CatPrereqCheckFailed: the query gave no decision (PowerShell did not run or
; failed, dxr-get gave no JSON, an unknown answer). Says so in the install log
; and on the details page instead of reading as "nothing to do": the runtime
; was not checked, so it was neither installed nor updated. Not counted as a
; failure: without the answer the bundle cannot tell whether a Leia SR display
; is connected at all.
; In: $1/$2 from CatPrereqQuery, ${Decision} = field 1 of $2, $R1 as above.
; Out: $0 = "check failed" when it failed (the caller then leaves), else "".
; Clobbers $R5.
!macro CatPrereqCheckFailed Decision Prefix Human Item
    StrCpy $0 ""
    ${If} ${Decision} == "error"
        !insertmacro LsrField $2 2 $R5
        StrCpy $R5 "catalog-prereq.ps1: $R5"
    ${Else}
        StrCpy $R5 "PowerShell exit $1, output '$2'"
    ${EndIf}
    ${If} $1 != 0
    ${OrIf} ${Decision} == "error"
        StrCpy $0 "check failed"
    ${ElseIf} ${Decision} != "offline"
    ${AndIf} ${Decision} != "noitem"
    ${AndIf} ${Decision} != "nodisplay"
    ${AndIf} ${Decision} != "noprereq"
    ${AndIf} ${Decision} != "present"
    ${AndIf} ${Decision} != "notinstallable"
    ${AndIf} ${Decision} != "fetch"
        StrCpy $0 "check failed"
    ${EndIf}
    ${If} $0 == "check failed"
        ${BLog} "${Prefix}: CHECK FAILED - the DisplayXR Catalog query gave no decision ($R5). The ${Human} was NOT checked: nothing was installed or updated. If this PC has a Leia SR display, run: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
        DetailPrint "WARNING: the DisplayXR Catalog check for the ${Human} failed ($R5), so it was neither installed nor updated. If this PC has a Leia SR display, run from an administrator terminal: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
        StrCpy ${Decision} "checkfailed"
    ${EndIf}
!macroend

; DisplayRtOffline: the decision for the LeiaSR runtime or the Leia conversion
; runtime when the DisplayXR Catalog could not be reached. dxr-get cannot
; detect a display offline: the EDID rules it matches are data in the signed
; catalog. What the bundle can read without it is the catalog's two local signals: the runtime's own registry marker
; (Found, read by the caller; "" = missing) and the SR platform's device count
; (NConnectedDevices >= 1, the catalog's high-confidence registry rule for a
; Leia SR display). Present: left as it is, as online. Missing with that
; evidence: a failure (LastChildFailure, exit 3), because the display stays 2D.
; Missing without it: a warning only - the plug-in is ticked on every PC, so
; an offline PC without a Leia display must not fail.
; In: $R1 = runtime InstallPath, $R5 = why the catalog was not reached.
; Clobbers $R4.
!macro DisplayRtOffline Prefix Human Item Found
    ${If} ${Found} != ""
        ${BLog} "${Prefix}: present - the ${Human} is already installed and is left as it is (found on this PC: ${Found}; the DisplayXR Catalog could not be reached: $R5)."
    ${Else}
        ClearErrors
        ReadRegDWORD $R4 HKLM "SOFTWARE\Dimenco\Simulated Reality" "NConnectedDevices"
        ${If} ${Errors}
        ${OrIf} $R4 == ""
            StrCpy $R4 0
        ${EndIf}
        ${If} $R4 > 0
            DetailPrint "ERROR: the ${Human} is missing and the DisplayXR Catalog could not be reached to install it ($R5). Connect to the internet and run this installer again, or run from an administrator terminal: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
            ${BLog} "${Prefix}: offline - the DisplayXR Catalog could not be reached ($R5). The SR platform reports a connected Leia SR display (NConnectedDevices = $R4) and the ${Human} is missing: FAILED. Connect to the internet and run the bundle again, or run: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
            StrCpy $G_ChildFailures "$G_ChildFailures${Human}=offline; "
            MessageBox MB_OK|MB_ICONEXCLAMATION "The ${Human} for your 3D display could not be installed: the DisplayXR Catalog could not be reached.$\n$\nConnect to the internet and run this installer again, or run, from an administrator terminal:$\n$\n    $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes" /SD IDOK
        ${Else}
            DetailPrint "WARNING: the DisplayXR Catalog could not be reached ($R5), so no Leia SR display could be detected and the ${Human} was not installed. If this PC has a Leia SR display, connect to the internet and run this installer again, or run from an administrator terminal: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
            ${BLog} "${Prefix}: offline - the DisplayXR Catalog could not be reached ($R5); the ${Human} is not installed, and without the catalog no Leia SR display can be detected (its EDID rules come from the catalog; NConnectedDevices = $R4). Not counted as a failure. If this PC has a Leia SR display, connect to the internet and run the bundle again, or run: $\"$R1\dxr-get.exe$\" ensure-for ${Item} --no-runtime --yes"
        ${EndIf}
    ${EndIf}
!macroend

Function LeiaSRViaCatalog
    Push $1
    Push $2
    Push $3
    Push $R1
    Push $R2
    Push $R3
    Push $R4
    Push $R5
    ReadRegStr $R1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    ${If} $R1 == ""
    ${OrIfNot} ${FileExists} "$R1\dxr-get.exe"
        StrCpy $0 "no dxr-get"
        ${BLog} "LeiaSR decision: not made - the installed DisplayXR Runtime has no dxr-get.exe to ask the catalog with."
        Goto lsr_out
    ${EndIf}
    ${If} $G_CatOffline == 1
        StrCpy $R5 "it could not be reached earlier in this run"
        Goto lsr_offline
    ${EndIf}
    !insertmacro CatPrereqQuery "$R1\dxr-get.exe" "leia-sr" "leia-sr" "${LIC_NAME1}"
    ; $2 = "<decision>|<detected>|<prereq met>|<prereq installable>|<action>|
    ; <dxr-get exit>". Fields 2-6 are only for the log.
    ; "offline" = dxr-get could not read the catalog (exit 10/11, or its
    ; {"offline":true} document): the listing has no items, which is not "noitem".
    !insertmacro LsrField $2 1 $G_LeiaSRDecision
    !insertmacro CatPrereqCheckFailed $G_LeiaSRDecision "LeiaSR decision" "LeiaSR runtime" "leia-sr"
    ${If} $0 == "check failed"
        Goto lsr_out
    ${EndIf}
    !insertmacro LsrField $2 2 $R2
    !insertmacro LsrField $2 3 $R3
    !insertmacro LsrField $2 4 $R4
    ${If} $G_LeiaSRDecision == "offline"
        !insertmacro LsrField $2 6 $R5
        StrCpy $R5 "dxr-get list exit $R5"
        Goto lsr_offline
    ${EndIf}
    ${If} $R2 == ""
        StrCpy $R2 "(none)"
    ${EndIf}
    ${BLog} "Leia SR display detection: $R2 (dxr-get list --json, item leia-sr; 'high' = an EDID match for a Leia SR display)."
    ${BLog} "LeiaSR runtime: prerequisite met = $R3, installable by the catalog = $R4 (the leia-sr item's 'LeiaSR Runtime' prerequisite, as dxr-get detects it)."
    ${If} $G_LeiaSRDecision == "fetch"
        StrCpy $R2 "a Leia SR display is connected and the LeiaSR runtime is missing"
    ${ElseIf} $G_LeiaSRDecision == "nodisplay"
        StrCpy $R2 "no Leia SR display was detected with high confidence, so the LeiaSR runtime is not downloaded"
    ${ElseIf} $G_LeiaSRDecision == "present"
        StrCpy $R2 "the LeiaSR runtime is already installed and is left as it is"
    ${ElseIf} $G_LeiaSRDecision == "notinstallable"
        StrCpy $R2 "the LeiaSR runtime is missing and the catalog cannot install it on this PC"
    ${ElseIf} $G_LeiaSRDecision == "noprereq"
        StrCpy $R2 "the catalog's leia-sr item names no LeiaSR Runtime prerequisite"
    ${Else}
        StrCpy $R2 "the catalog has no leia-sr item"
    ${EndIf}
    ${BLog} "LeiaSR decision: $G_LeiaSRDecision - $R2."
    ${If} $G_LeiaSRDecision != "fetch"
        StrCpy $0 "catalog says: $G_LeiaSRDecision (exit $1)"
        Goto lsr_out
    ${EndIf}

    StrCpy $G_ChildRan 1
    DetailPrint "A Leia SR display is connected and the LeiaSR runtime is missing: installing the LeiaSR runtime from the DisplayXR Catalog (dxr-get ensure-for leia-sr)..."
    ${BLog} "LeiaSR runtime: running $\"$R1\dxr-get.exe$\" ensure-for leia-sr --yes --no-runtime --no-start-service$G_LicArgs"
    nsExec::ExecToLog /TIMEOUT=900000 '"$R1\dxr-get.exe" ensure-for leia-sr --yes --no-runtime --no-start-service$G_LicArgs'
    Pop $1
    ${BLog} "LeiaSR runtime: dxr-get ensure-for leia-sr exit code $1."
    ; 44 = its licence is not accepted (declined, or a silent run without
    ; /ACCEPT_LICENSES): a skip with the way to accept it, never an error. The
    ; section then installs the embedded plug-in, as for any other "not fetched".
    ${If} $1 == 44
        !insertmacro LicSkip "${LIC_NAME1}" "LeiaSR runtime" "leia-sr" 1
        StrCpy $0 "licence not accepted"
        Goto lsr_out
    ${EndIf}
    ; 45: the LeiaSR runtime IS installed; only the record of the licence
    ; acceptance could not be written. Success with a warning: carry on.
    ${If} $1 == 45
        DetailPrint "The LeiaSR runtime was installed. Warning: the record of its licence acceptance could not be written; it will be asked for again."
        ${BLog} "LeiaSR runtime: installed, but the licence acceptance was not recorded (dxr-get exit 45). Not a failure."
    ${ElseIf} $1 != 0
        StrCpy $R2 "ensure-for"
        Goto lsr_failed
    ${EndIf}
    DetailPrint "Bringing the Leia SR plug-in to the DisplayXR Catalog's version (dxr-get install leia-sr)..."
    ${BLog} "DXR Leia SR Plug-in: running $\"$R1\dxr-get.exe$\" install leia-sr --yes --no-runtime --no-start-service$G_LicArgs"
    nsExec::ExecToLog /TIMEOUT=600000 '"$R1\dxr-get.exe" install leia-sr --yes --no-runtime --no-start-service$G_LicArgs'
    Pop $1
    ${BLog} "DXR Leia SR Plug-in: dxr-get install leia-sr exit code $1."
    ${If} $1 == 0
    ${OrIf} $1 == 45
        StrCpy $0 "done"
        ${If} $1 == 45
            ${BLog} "DXR Leia SR Plug-in: installed, but a licence acceptance was not recorded (dxr-get exit 45). Not a failure."
        ${EndIf}
        Goto lsr_out
    ${EndIf}
    StrCpy $R2 "install"

  lsr_failed:
    ${If} $1 == 10
    ${OrIf} $1 == 11
        StrCpy $G_CatOffline 1
    ${EndIf}
    StrCpy $0 "dxr-get $R2 leia-sr reported $1"
    ; A detected Leia SR display without its runtime stays 2D: a failure.
    ; (A failed `install` after a good `ensure-for` is not: the runtime is
    ; there and the section installs the embedded plug-in.)
    ${If} $R2 == "ensure-for"
        DetailPrint "ERROR: the LeiaSR runtime was not installed (dxr-get ensure-for leia-sr exit $1)."
        StrCpy $G_ChildFailures "$G_ChildFailuresLeiaSR runtime=dxr-get $1; "
    ${EndIf}
    MessageBox MB_OK|MB_ICONEXCLAMATION "The LeiaSR runtime for your 3D display could not be installed (dxr-get $R2 exit $1). The DXR Leia SR plug-in is still installed; 3D starts once the LeiaSR runtime is there.$\n$\nTo add it later: connect the display and run this installer again when you are online, or run, from an administrator terminal:$\n$\n    $\"$R1\dxr-get.exe$\" ensure-for leia-sr --yes --no-runtime" /SD IDOK
    Goto lsr_out

  lsr_offline:
    ; The catalog could not be reached: never "noitem" (bundle v2.9.56 said so).
    StrCpy $G_CatOffline 1
    StrCpy $G_LeiaSRDecision "offline"
    StrCpy $0 "offline"
    ${BLog} "Leia SR display detection: not run - the DisplayXR Catalog could not be reached ($R5); dxr-get's display rules come from the catalog."
    ReadRegStr $R3 HKLM "SOFTWARE\LeiaInc\LeiaSR\Install" "InstalledVersion"
    ${If} $R3 == ""
        ReadRegStr $R3 HKLM "SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Simulated Reality Platform" "DisplayVersion"
    ${EndIf}
    ${If} $R3 == ""
        ReadRegStr $R3 HKLM "SYSTEM\CurrentControlSet\Services\SR Service" "ImagePath"
        ${If} $R3 != ""
            StrCpy $R3 "the SR Service"
        ${EndIf}
    ${EndIf}
    !insertmacro DisplayRtOffline "LeiaSR decision" "LeiaSR runtime" "leia-sr" $R3

  lsr_out:
    Pop $R5
    Pop $R4
    Pop $R3
    Pop $R2
    Pop $R1
    Pop $3
    Pop $2
    Pop $1
FunctionEnd

!ifdef LEIACONV_EXE
;--------------------------------
; LeiaConvRuntimeViaCatalog: on a PC with a Leia SR display and no Leia
; conversion runtime, install it through the DisplayXR Catalog. The runtime is an
; external prerequisite of the catalog's `leia-conversion` item (fetched from the
; display maker's official download, size/SHA-256/Authenticode checked, installed
; under its own licence). The verb is `dxr-get ensure-for leia-conversion`: it
; installs what the item NEEDS and not the item, which is what an installer that
; has just laid the component down wants. `install leia-conversion` is the wrong
; verb here: it does nothing at all when the component is already at the
; catalog's version, missing runtime or not.
;
; Called AFTER the section has installed (or repaired) the component it embeds,
; so the registration is already right and a failure here leaves the bundle's
; own result untouched: DXR Leia Conversion is installed either way, and
; conversion falls back to the next provider until the runtime is there.
;
; Same rule as LeiaSRViaCatalog: nothing is downloaded without a detected Leia
; display. The decision is the catalog's `detected: high` (EDID match) on the
; leia-sr item AND the leia-conversion item's 'Leia conversion runtime'
; prerequisite reading unmet AND installable. A present conversion runtime, any
; build, is never touched here (~270 MB).
;
; Out: $0 = "done" when the catalog installed the conversion runtime; otherwise
;      the reason it did not, for the log.
;--------------------------------
Var G_LeiaConvRtDecision

Function LeiaConvRuntimeViaCatalog
    Push $1
    Push $2
    Push $3
    Push $R1
    Push $R2
    Push $R3
    Push $R4
    Push $R5
    ReadRegStr $R1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    ${If} $R1 == ""
    ${OrIfNot} ${FileExists} "$R1\dxr-get.exe"
        StrCpy $0 "no dxr-get"
        ${BLog} "Leia conversion runtime decision: not made - the installed DisplayXR Runtime has no dxr-get.exe to ask the catalog with."
        Goto lcr_out
    ${EndIf}
    ${If} $G_CatOffline == 1
        StrCpy $R5 "it could not be reached earlier in this run"
        Goto lcr_offline
    ${EndIf}
    !insertmacro CatPrereqQuery "$R1\dxr-get.exe" "leia-sr" "leia-conversion" "${LIC_NAME2}"
    ; $2 = "<decision>|<leia-sr detected>|<prereq met>|<prereq installable>|
    ; <prereq action>|<dxr-get exit>". The last five
    ; are only for the log ("offline": as in LeiaSRViaCatalog). The action is
    ; dxr-get's own word for what an install would do with the runtime:
    ; install, none, update, or keep (present, and held by the
    ; KeepExistingPrerequisites marker).
    !insertmacro LsrField $2 1 $G_LeiaConvRtDecision
    !insertmacro CatPrereqCheckFailed $G_LeiaConvRtDecision "Leia conversion runtime decision" "Leia conversion runtime" "leia-conversion"
    ${If} $0 == "check failed"
        Goto lcr_out
    ${EndIf}
    !insertmacro LsrField $2 2 $R2
    !insertmacro LsrField $2 3 $R3
    !insertmacro LsrField $2 4 $R4
    !insertmacro LsrField $2 5 $R5
    ${If} $G_LeiaConvRtDecision == "offline"
        !insertmacro LsrField $2 6 $R5
        StrCpy $R5 "dxr-get list exit $R5"
        Goto lcr_offline
    ${EndIf}
    ${If} $R2 == ""
        StrCpy $R2 "(none)"
    ${EndIf}
    ${BLog} "Leia conversion runtime: Leia SR display detection = $R2, prerequisite met = $R3, installable by the catalog = $R4, catalog action = $R5 (the leia-conversion item's 'Leia conversion runtime' prerequisite, as dxr-get detects it)."
    ${If} $G_LeiaConvRtDecision == "fetch"
        StrCpy $R2 "a Leia SR display is connected and the Leia conversion runtime is missing"
    ${ElseIf} $G_LeiaConvRtDecision == "nodisplay"
        StrCpy $R2 "no Leia SR display was detected with high confidence, so the Leia conversion runtime is not downloaded"
    ${ElseIf} $G_LeiaConvRtDecision == "present"
        StrCpy $R2 "the Leia conversion runtime is already installed and is left as it is"
        ${If} $R5 == "keep"
            StrCpy $R2 "$R2 (kept by the KeepExistingPrerequisites marker)"
        ${ElseIf} $R5 == "update"
            StrCpy $R2 "$R2 (the catalog would replace this copy; the bundle never does)"
        ${EndIf}
    ${ElseIf} $G_LeiaConvRtDecision == "notinstallable"
        StrCpy $R2 "the Leia conversion runtime is missing and the catalog cannot install it on this PC"
    ${ElseIf} $G_LeiaConvRtDecision == "noprereq"
        StrCpy $R2 "the catalog's leia-conversion item names no Leia conversion runtime prerequisite"
    ${Else}
        StrCpy $R2 "the catalog has no leia-conversion item"
    ${EndIf}
    ${BLog} "Leia conversion runtime decision: $G_LeiaConvRtDecision - $R2."
    ${If} $G_LeiaConvRtDecision != "fetch"
        StrCpy $0 "catalog says: $G_LeiaConvRtDecision (exit $1)"
        Goto lcr_out
    ${EndIf}

    StrCpy $G_ChildRan 1
    DetailPrint "A Leia SR display is connected and the Leia conversion runtime is missing: installing it from the DisplayXR Catalog (dxr-get ensure-for leia-conversion)..."
    ${BLog} "Leia conversion runtime: running $\"$R1\dxr-get.exe$\" ensure-for leia-conversion --yes --no-runtime --no-start-service$G_LicArgs"
    nsExec::ExecToLog /TIMEOUT=900000 '"$R1\dxr-get.exe" ensure-for leia-conversion --yes --no-runtime --no-start-service$G_LicArgs'
    Pop $1
    ${BLog} "Leia conversion runtime: dxr-get ensure-for leia-conversion exit code $1."
    ${If} $1 == 0
        StrCpy $0 "done"
    ${ElseIf} $1 == 45
        ; Installed; only the record of the licence acceptance could not be
        ; written. Success with a warning, never a failure.
        StrCpy $0 "done"
        DetailPrint "The Leia conversion runtime was installed. Warning: the record of its licence acceptance could not be written; it will be asked for again."
        ${BLog} "Leia conversion runtime: installed, but the licence acceptance was not recorded (dxr-get exit 45). Not a failure."
    ${ElseIf} $1 == 44
        ; Its licence is not accepted: a skip with the way to accept it, never
        ; an error (see "Third-party licences").
        !insertmacro LicSkip "${LIC_NAME2}" "Leia conversion runtime" "leia-conversion" 2
        StrCpy $0 "licence not accepted"
    ${Else}
        ${If} $1 == 10
        ${OrIf} $1 == 11
            StrCpy $G_CatOffline 1
        ${EndIf}
        StrCpy $0 "dxr-get ensure-for leia-conversion reported $1"
        ; A detected Leia SR display without its conversion runtime: a failure.
        DetailPrint "ERROR: the Leia conversion runtime was not installed (dxr-get ensure-for leia-conversion exit $1)."
        StrCpy $G_ChildFailures "$G_ChildFailuresLeia conversion runtime=dxr-get $1; "
        MessageBox MB_OK|MB_ICONEXCLAMATION "The Leia conversion runtime for your 3D display could not be installed (dxr-get exit $1). DXR Leia Conversion is still installed; it converts once the Leia conversion runtime is there, and until then another conversion provider is used.$\n$\nTo add it later: run this installer again when you are online." /SD IDOK
    ${EndIf}
    Goto lcr_out

  lcr_offline:
    StrCpy $G_CatOffline 1
    StrCpy $G_LeiaConvRtDecision "offline"
    StrCpy $0 "offline"
    ${BLog} "Leia conversion runtime: Leia SR display detection not run - the DisplayXR Catalog could not be reached ($R5); dxr-get's display rules come from the catalog."
    ; The runtime's own marker (the catalog's detect rule). The key is split so
    ; the vendor's technology name, kept out of bundle text by
    ; check_bundle_coverage.ps1, does not appear in this file.
    !define /ifndef LCR_RT_KEY_STEM "SOFTWARE\LeiaInc\Neur"
    ReadRegStr $R3 HKLM "${LCR_RT_KEY_STEM}D" "Version"
    !insertmacro DisplayRtOffline "Leia conversion runtime decision" "Leia conversion runtime" "leia-conversion" $R3

  lcr_out:
    Pop $R5
    Pop $R4
    Pop $R3
    Pop $R2
    Pop $R1
    Pop $3
    Pop $2
    Pop $1
FunctionEnd
!endif

;--------------------------------
; CatalogDemoSection — the body of an optional component that is downloaded,
; not embedded (the two optional demos, the model builder and the browser). Same
; diff-and-act template as every other section:
;   ticked + not installed            -> dxr-get install
;   ticked + installed, older than    -> dxr-get install (brings it to the
;     the bundle's pin                   catalog version; never downgrades)
;   ticked + installed, current       -> nothing, and no network call
;   ticked + marker but files missing -> repair: drop its Version value first
;     or damaged (DetectComponent)       (MarkerKey, the catalog item's
;                                        registry_version), so dxr-get's
;                                        skip-if-current, which reads that
;                                        value, does not answer "nothing to
;                                        do" over missing files
;   unticked + installed              -> its own uninstaller (as before)
; An installed demo comes up ticked (.onInit), so a user who already has one
; keeps getting updates unless they untick it.
;
; CATALOG_ROW_KEEP defined around the insertion (and around the row's LogBefore)
; opts ONE row out of the removal: unticked + installed -> left installed,
; never uninstalled. Only DXR Play uses it. !undef it right after.
;
; Args: SecIdx (${SecXxx}, the section's own index)  Human  CatId  ArpKey
;       MarkerKey (HKLM subkey holding the Version value dxr-get reads, e.g.
;       Software\DisplayXR\Demos\Avatar)  InstalledVar  VerVar  PinVer
;--------------------------------
!macro CatalogDemoSection SecIdx Human CatId ArpKey MarkerKey InstalledVar VerVar PinVer
    !insertmacro SkipIfRuntimeFailed "${Human}"
    !insertmacro ComponentLogo ${SecIdx} ${InstalledVar} "${CatId}" "${Human}"
    ${If} ${SectionIsSelected} ${SecIdx}
        StrCpy $G_ChildHuman "${Human}"
        StrCpy $G_CatId "${CatId}"
        ${If} ${InstalledVar} == 1
            ${VersionCompare} "${VerVar}" "${PinVer}" $R0
            ${If} $R0 == 2
                DetailPrint "Updating ${Human} (${VerVar}, bundle pin ${PinVer})..."
                ${BLog} "${Human}: updating ${VerVar} (bundle pin ${PinVer}) from the DisplayXR Catalog."
                Call CatalogInstall
            ${Else}
                DetailPrint "${Human} ${VerVar} is current (target ${PinVer}) - skipping."
                ${BLog} "${Human}: skipped, ${VerVar} is installed and current (bundle pin ${PinVer})."
            ${EndIf}
        ${Else}
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${ArpKey}" "UninstallString"
            ${If} $1 != ""
                DetailPrint "${Human}: registry entry present, files missing or damaged - reinstalling."
                ${BLog} "${Human}: registry entry present, files missing or damaged - reinstalling."
                DeleteRegValue HKLM "${MarkerKey}" "Version"
            ${Else}
                ${BLog} "${Human}: not installed, ticked - installing from the DisplayXR Catalog."
            ${EndIf}
            Call CatalogInstall
        ${EndIf}
    ${ElseIf} ${InstalledVar} == 1
!ifdef CATALOG_ROW_KEEP
        DetailPrint "${Human}: not ticked - left installed, not updated. Remove it from Windows' installed apps."
        ${BLog} "${Human}: not ticked, left installed (${VerVar})."
!else
        DetailPrint "Removing ${Human}..."
        ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${ArpKey}" "UninstallString"
        ${If} $1 != ""
            StrCpy $G_ChildRan 1
            !insertmacro ExecChild '$1 /S'
            !insertmacro ChildRemoved "${Human}" $0
        ${EndIf}
!endif
    ${EndIf}
!macroend

;--------------------------------
; RuntimeHolderPreflight — before the chain starts, name any program that
; already has the installed DisplayXRClient.dll loaded and that no installer
; in the chain will close (displayxr-runtime#2075).
;
; The service and shell are stopped by -StopDisplayXRProcesses, and the
; runtime installer ends browsers' WebXR utility processes itself, so those
; are left out. So are the service's two satellites, displayxr-conversion-host
; (ADR-053) and displayxr-tracking-host: both map DisplayXRClient.dll, both
; die with the service's job object, and the runtime installer taskkills any
; straggler (CloseRuntimeClients). Listing them was a false alarm the user
; could only Ignore — Retry never cleared it, because the running service
; respawns the conversion host to describe its providers. Anything else (a Unity editor, a customer app, the DisplayXR
; Browser's own window) blocks the runtime update. Saying so before anything
; runs beats a code-6 stop halfway through the chain.
;
; 64-bit PowerShell on purpose: this bundle is a 32-bit process, and a 32-bit
; PowerShell cannot read a 64-bit process's module list. It would find
; nothing, silently. An elevated 64-bit one can.
; Advisory only: Ignore continues, and RunChildInstaller still handles a holder
; that appears later.
;
; installer#127: the user is first offered "close them for me" (graceful window
; close, then end by PID tree -- runtime-holders.ps1). Declining, or a holder
; that survives the close, falls back to the Abort/Retry/Ignore choice.
;--------------------------------
Function RuntimeHolderPreflight
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    StrCpy $4 0   ; 1 once the close offer has been made

    ReadRegStr $1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    StrCmp $1 "" rhp_done
    IfFileExists "$1\DisplayXRClient.dll" 0 rhp_done

    StrCpy $3 "$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
    IfFileExists "$3" +2
    StrCpy $3 "powershell.exe"

  rhp_scan:
    ; The scan (and the close below) live in runtime-holders.ps1, which
    ; reports each holder by its root process and product name.
    nsExec::ExecToStack `"$3" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\runtime-holders.ps1" -Dll "$1\DisplayXRClient.dll"`
    Pop $0   ; exit code
    Pop $2   ; holder lines
    StrCmp $2 "" rhp_done

    DetailPrint "DisplayXRClient.dll is in use by:"
    DetailPrint "$2"
    ${BLog} "Before the runtime update, DisplayXRClient.dll is in use by:$\r$\n$2"

    ; installer#127: offer to close them, once per run. A silent run never
    ; closes anything on its own (/SD IDNO) and answers Ignore below, as before.
    StrCmp $4 1 rhp_ask
    StrCpy $4 1
    MessageBox MB_YESNOCANCEL|MB_ICONEXCLAMATION "These programs are using DisplayXR and will block the runtime update:$\r$\n$\r$\n$2$\r$\n$\r$\nClose them now?$\r$\n$\r$\nYes$\t= close them for me (unsaved work in them may be lost)$\r$\nNo$\t= I will close them myself$\r$\nCancel$\t= stop now (nothing has been changed)" /SD IDNO IDYES rhp_close IDNO rhp_ask
    Abort

  rhp_close:
    DetailPrint "Closing them..."
    ${BLog} "Closing them at the user's request."
    nsExec::ExecToStack `"$3" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\runtime-holders.ps1" -Dll "$1\DisplayXRClient.dll" -Close`
    Pop $0
    Pop $2
    Goto rhp_scan   ; anything that survived is listed again, with Abort/Retry/Ignore

  rhp_ask:
    ${If} ${Silent}
        ${BLog} "Continuing anyway (a silent run answers Ignore); the runtime installer may still stop on them (exit code 6)."
    ${EndIf}
    MessageBox MB_ABORTRETRYIGNORE|MB_ICONEXCLAMATION "These programs are using DisplayXR and will block the runtime update:$\r$\n$\r$\n$2$\r$\n$\r$\nClose them, then choose Retry.$\r$\n$\r$\nAbort$\t= stop now (nothing has been changed)$\r$\nRetry$\t= check again$\r$\nIgnore$\t= continue anyway (you will be asked again if they are still running)" /SD IDIGNORE IDRETRY rhp_scan IDIGNORE rhp_done
    Abort

  rhp_done:
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
FunctionEnd

;--------------------------------
; Unquote — strip one pair of surrounding double quotes from VAR in place.
; TMP is a scratch $Var the caller owns. ARP values are conventionally
; quoted ("C:\...\Uninstall.exe"); ${FileExists} needs them bare.
;--------------------------------
!macro Unquote VAR TMP
    StrCpy ${TMP} ${VAR} 1
    ${If} ${TMP} == '$\"'
        StrCpy ${VAR} ${VAR} "" 1
        StrCpy ${TMP} ${VAR} 1 -1
        ${If} ${TMP} == '$\"'
            StrCpy ${VAR} ${VAR} -1
        ${EndIf}
    ${EndIf}
!macroend

;--------------------------------
; ProbeComponent — decide whether a component is REALLY installed, not
; merely remembered (#1233).
;
; The bundle used to read "is it installed?" off the existence of the ARP
; UninstallString alone, and then let UpgradeOrSkip decide on a version
; compare. A registry marker is not evidence that any file survives: after
; an AV/EDR quarantine (the field case: SentinelOne ate the shell, the file
; picker, MCP and 4 of 5 demo exes) every marker was intact, so the bundle
; skipped all six components whose pin had not moved, left the box broken,
; and exited 0 reporting success. It could not self-heal, which is the one
; thing a user re-runs it for.
;
; So probe the marker's own targets. Both are checked, because the observed
; damage hit them independently — Uninstall-Shell.exe was quarantined for
; the shell, while for a demo the payload exe went and the uninstaller
; stayed. Probing either one alone misses half the real cases:
;   UninstallString -> "$INSTDIR\Uninstall*.exe"  (quoted, no args;
;                      QuietUninstallString is the one that carries /S)
;   DisplayIcon     -> the component's main payload file
; Verified to hold for all nine children (runtime, shell, leia-plugin, mcp,
; five demos), which is why one uniform probe needs no per-component table.
; It holds for the Leia conversion component too (quoted UninstallString,
; DisplayIcon = its provider binary).
;
; DisplayIcon also has a documented "path,index" form. None of ours use it;
; one that did would read as permanently broken here and reinstall on every
; run. Fixing that means splitting on the last comma, and is only worth
; doing if a child ever starts writing it.
;
; Stack in:  ARP key name (e.g. "DisplayXRShell")
; Stack out: "1" installed and intact
;            "0" marker present, files missing -> caller should REINSTALL
;            ""  no marker at all -> not installed
;--------------------------------
Function ProbeComponent
    Exch $R5                 ; in: ARP key -> out: verdict
    Push $R1
    Push $R2
    Push $R3
    Push $R4
    StrCpy $R4 $R5           ; keep the key; $R5 is now the result slot

    ReadRegStr $R1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\$R4" "UninstallString"
    ${If} $R1 == ""
        StrCpy $R5 ""
        Goto pc_done
    ${EndIf}

    ; Marker present. Believe it only as far as its targets survive.
    StrCpy $R5 "1"

    !insertmacro Unquote $R1 $R3
    ${IfNot} ${FileExists} "$R1"
        StrCpy $R5 "0"
        Goto pc_done
    ${EndIf}

    ReadRegStr $R2 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\$R4" "DisplayIcon"
    ${If} $R2 != ""
        !insertmacro Unquote $R2 $R3
        ${IfNot} ${FileExists} "$R2"
            StrCpy $R5 "0"
        ${EndIf}
    ${EndIf}

  pc_done:
    Pop $R4
    Pop $R3
    Pop $R2
    Pop $R1
    Exch $R5
FunctionEnd

;--------------------------------
; ProbeContent — for a component ProbeComponent called intact, look INSIDE
; its files: is any of them zero-filled?
;
; ProbeComponent proves the files exist; it cannot see that one is garbage.
; A write cut short by a power loss or hard reset can leave NTFS with a
; file's size committed and its data never flushed — right length, all
; zeros. Field case (installer#86): a demo's four bundled .glb models read
; back that way, the viewer showed nothing, and re-running the bundle
; changed nothing because the marker, the files and the version all looked
; current, so UpgradeOrSkip answered "current - skipping". Same structural
; failure as #1233, one level deeper: existence is not integrity.
;
; ProbeContentAll runs probe-zero-filled.ps1 ONCE in .onInit over every
; scanned component's install dir (the parent of its UninstallString) and
; keeps the verdicts in $G_ProbeOut; ProbeContent just looks a key up there.
; One launch, not one per component: per-component launches made a no-op
; bundle run ~4x slower (installer#88 Windows validation).
;
; FAILS OPEN — no PowerShell, a script error, a missing verdict all read as
; intact — so it can only ever add a repair, never block an install.
;
; Only for components that OWN their install dir (see DetectComponent's
; ScanContent): the runtime and the shell share one, so a damaged shell
; file would be blamed on the runtime, which would then be reinstalled on
; every run without ever rewriting the shell file.
;--------------------------------
Var G_ProbeMap   ; "KEY=dir|KEY=dir|..." built by ProbeAddDir
Var G_ProbeOut   ; "|KEY=rel\file|...|" from the scanner, "" if it failed

; Stack in: ARP key. Appends "KEY=<install dir>|" to $G_ProbeMap when the
; key has an UninstallString.
Function ProbeAddDir
    Exch $R5
    Push $R1
    Push $R3
    ReadRegStr $R1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\$R5" "UninstallString"
    ${If} $R1 != ""
        !insertmacro Unquote $R1 $R3
        ${GetParent} "$R1" $R1
        StrCpy $G_ProbeMap "$G_ProbeMap$R5=$R1|"
    ${EndIf}
    Pop $R3
    Pop $R1
    Pop $R5
FunctionEnd

Function ProbeContentAll
    StrCpy $G_ProbeOut ""
    ${If} $G_ProbeMap == ""
        Return
    ${EndIf}
    nsExec::ExecToStack '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\probe-zero-filled.ps1" -Map "$G_ProbeMap"'
    Pop $0                   ; exit code ("error" if it could not launch)
    Pop $1                   ; stdout
    ${If} $0 == 0
        StrCpy $G_ProbeOut $1
    ${EndIf}
FunctionEnd

; Stack in:  ARP key name
; Stack out: ""  nothing damaged (or no verdict)
;            otherwise the first damaged file, relative to the install dir
Function ProbeContent
    Exch $R5
    Push $R1
    ClearErrors
    ${WordFind} "$G_ProbeOut" "|$R5=" "E+1}" $R1
    ${If} ${Errors}
        StrCpy $R5 ""
    ${Else}
        ${WordFind} "$R1" "|" "+1" $R5
        ${If} $R5 == ""
            StrCpy $R5 "?"   ; damaged, name unknown — still a repair
        ${EndIf}
    ${EndIf}
    Pop $R1
    Exch $R5
FunctionEnd

!macro ProbeAdd ArpKey
    Push "${ArpKey}"
    Call ProbeAddDir
!macroend

;--------------------------------
; DetectComponent — ProbeComponent + the per-child bookkeeping .onInit did
; inline nine times over. Leaves the verdict in $0 so callers can keep
; driving SelectSection off "is there a marker" (`$0 != ""`), which is a
; different question from "are its files there" and stays the right one:
; a component whose payload was eaten should come back PRE-CHECKED so the
; run repairs it.
;
; A broken component is reported as NOT installed, so the section's
; existing "not installed -> install" branch does a full reinstall — which
; also rewrites the ARP entry and restores the uninstaller, curing an entry
; that was unremovable while its uninstaller was missing.
;
; ScanContent 1 also runs ProbeContent over an intact-looking component, and
; reports a zero-filled file the same way as a missing one: not installed,
; so it is reinstalled. 1 only for a component that owns its install dir.
;
; Args: ArpKey (literal)  InstalledVar ($Var)  VerVar ($Var)  Human (literal)
;       ScanContent (0|1)
;--------------------------------
!macro DetectComponent ArpKey InstalledVar VerVar Human ScanContent
    Push "${ArpKey}"
    Call ProbeComponent
    Pop $0
    StrCpy $1 "files missing"
    !if ${ScanContent} == 1
        ${If} $0 == "1"
            Push "${ArpKey}"
            Call ProbeContent
            Pop $1
            ${If} $1 != ""
                StrCpy $0 "0"
                StrCpy $1 "zero-filled: $1"
            ${EndIf}
        ${EndIf}
    !endif
    ${If} $0 != ""
        ReadRegStr ${VerVar} HKLM \
            "Software\Microsoft\Windows\CurrentVersion\Uninstall\${ArpKey}" "DisplayVersion"
        ${If} $0 == "1"
            StrCpy ${InstalledVar} 1
        ${Else}
            ; Marker without (intact) files. Drop the recorded version too: leaving it
            ; set would send this through UpgradeOrSkip, which compares
            ; versions and would answer "current - skipping" over an empty dir.
            StrCpy ${InstalledVar} 0
            StrCpy ${VerVar} ""
            StrCpy $G_RepairList "$G_RepairList${Human} ($1), "
        ${EndIf}
    ${EndIf}
!macroend

;--------------------------------
; Component sections.
;
; Each optional section follows the same diff-and-act template:
;   selected + not installed → install
;   selected + already installed → no-op (avoid spurious /S re-runs)
;   not selected + already installed → uninstall (modify-remove)
;   not selected + not installed → no-op
;
; The Runtime section is SectionIn RO so it's always selected; its
; body just skips re-install when already present.
;--------------------------------

;--------------------------------
; #461 (runtime repo): stop DisplayXR processes ONCE before any child
; installer runs. A running displayxr-service has plug-in DLLs mapped;
; NSIS /S installs skip locked files SILENTLY (exit 0), which is how the
; v0.14.0 bundle left a stale Leia SR DLL on disk under a fresh registry
; Version. Covers every chain shape — including "Leia-SR-only upgrade",
; where the logon-started service would otherwise hold the DLL. The
; service is restarted exactly once at the end (-FinalizeBundleArp,
; #342); children are invoked with /NOSTART so none of them brings it
; back mid-chain.
;--------------------------------
Section "-StopDisplayXRProcesses"
    ; First thing the install does: start this run's install.log (moves the
    ; previous one aside) with what .onInit found and what is ticked.
    Call StartInstallLog
    ; Third-party licences: what the licence pages (or /ACCEPT_LICENSES) accepted.
    Call LicBuildArgs
    ; #1233: say out loud that this run is a repair, and for what. A
    ; component listed here had an intact registry marker over missing or
    ; zero-filled files, so it is being reinstalled rather than version-skipped.
    ${If} $G_RepairList != ""
        StrCpy $0 $G_RepairList -2      ; drop the trailing ", "
        DetailPrint "Repairing (registry entry present, files missing or damaged): $0"
        ${BLog} "Repairing (registry entry present, files missing or damaged): $0"
    ${EndIf}
    ; runtime#2075: warn about foreign holders of the runtime DLL, but only
    ; when the runtime sub-installer is actually going to run.
    StrCpy $R0 2
    ${If} $G_RuntimeInstalled != 0
        ${VersionCompare} "$G_RuntimeVer" "${RUNTIME_VER}" $R0
    ${EndIf}
    ${If} $R0 == 2
        Call RuntimeHolderPreflight
    ${EndIf}
    DetailPrint "Stopping DisplayXR processes for the install chain..."
    nsExec::ExecToLog 'taskkill /f /im displayxr-shell.exe'
    Pop $0
    nsExec::ExecToLog 'taskkill /f /im displayxr-service.exe'
    Pop $0
    Sleep 1500   ; let killed processes release their file handles
SectionEnd

Section "DisplayXR Runtime (required)" SecRuntime
    SectionIn RO
    !insertmacro ShowLogo "displayxr" "DisplayXR Runtime"
    SetOutPath "$INSTDIR"

    ${If} $G_RuntimeInstalled == 0
        DetailPrint "Installing DisplayXR Runtime..."
        ${BLog} "DisplayXR Runtime: not installed (or being repaired), installing ${RUNTIME_VER}."
        File "${BUNDLE_STAGE}\${RUNTIME_EXE}"
        StrCpy $G_ChildExe   "${RUNTIME_EXE}"
        StrCpy $G_ChildHuman "DisplayXR Runtime"
        StrCpy $G_ChildArgs  "/NOSTART"
        Call RunChildInstaller
        ${If} $0 != 0
            !insertmacro ChildFailed "DisplayXR Runtime" $0 1
        ${EndIf}
        Delete "$INSTDIR\${RUNTIME_EXE}"
    ${Else}
        !insertmacro UpgradeOrSkip $G_RuntimeVer "${RUNTIME_VER}" "${RUNTIME_EXE}" "DisplayXR Runtime" "/NOSTART" 1
    ${EndIf}

    ; A failed runtime install/upgrade stops here (the old `Abort` did the
    ; same, but also skipped -FinalizeBundleArp and so the service restart).
    ${If} $G_RuntimeFailed == 1
        Return
    ${EndIf}

    ; Re-assert the OpenXR ActiveRuntime registration UNCONDITIONALLY —
    ; including on the version-skip path above, which is the whole point.
    ;
    ; ActiveRuntime is machine state this bundle owns, not versioned payload.
    ; Any OpenXR runtime installed after us overwrites the single Khronos value
    ; and every DisplayXR app on the box silently starts loading that one
    ; instead. Re-running the bundle is the first thing a user tries, and it did
    ; nothing: the files were all intact, so ProbeComponent said "installed";
    ; the pin had not moved, so UpgradeOrSkip said "current - skipping"; so the
    ; runtime sub-installer never ran and its ActiveRuntime write never
    ; executed. Same structural failure as #1233 (a marker is not evidence of
    ; correct state), a different flavour of state.
    ;
    ; This is not a background land-grab: it happens only inside an install the
    ; user explicitly started. Nothing re-asserts the key at logon.
    ;
    ; Written inline rather than shelled out to `displayxr-cli runtime activate`
    ; on purpose - on the skip path the CLI on disk is the OLD one, which may
    ; predate the both-views fix, so the bundle must not depend on its version.
    ReadRegStr $R1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    ${If} $R1 != ""
    ${AndIf} ${FileExists} "$R1\DisplayXR_win64.json"
        ReadRegStr $R2 HKLM "Software\Khronos\OpenXR\1" "ActiveRuntime"
        ${If} $R2 != "$R1\DisplayXR_win64.json"
            ${If} $R2 == ""
                DetailPrint "OpenXR ActiveRuntime was unset - pointing it at DisplayXR."
                ${BLog} "OpenXR ActiveRuntime: was unset, now points at $R1\DisplayXR_win64.json."
            ${Else}
                DetailPrint "OpenXR ActiveRuntime pointed at another runtime ($R2) - restoring DisplayXR."
                ${BLog} "OpenXR ActiveRuntime: pointed at another runtime ($R2), restored to $R1\DisplayXR_win64.json."
            ${EndIf}
        ${Else}
            ${BLog} "OpenXR ActiveRuntime: already DisplayXR ($R1\DisplayXR_win64.json); written again."
        ${EndIf}
        WriteRegStr HKLM "Software\Khronos\OpenXR\1" "ActiveRuntime" "$R1\DisplayXR_win64.json"
        WriteRegDWORD HKLM "Software\Khronos\OpenXR\1\AvailableRuntimes" "$R1\DisplayXR_win64.json" 0
        ; 32-bit apps read the WOW6432Node view instead of the one above.
        SetRegView 32
        WriteRegStr HKLM "Software\Khronos\OpenXR\1" "ActiveRuntime" "$R1\DisplayXR_win64.json"
        WriteRegDWORD HKLM "Software\Khronos\OpenXR\1\AvailableRuntimes" "$R1\DisplayXR_win64.json" 0
        SetRegView 64
        ; A per-user value silently outranks every write above.
        DeleteRegValue HKCU "Software\Khronos\OpenXR\1" "ActiveRuntime"
        SetRegView 32
        DeleteRegValue HKCU "Software\Khronos\OpenXR\1" "ActiveRuntime"
        SetRegView 64
    ${Else}
        DetailPrint "WARNING: no DisplayXR InstallPath on record - cannot assert ActiveRuntime."
        ${BLog} "OpenXR ActiveRuntime: NOT set - no DisplayXR InstallPath (or no DisplayXR_win64.json) on record."
    ${EndIf}
SectionEnd

SectionGroup /e "Workspace" SecGrpWorkspace
    Section "DXR Shell" SecShell
        !insertmacro SkipIfRuntimeFailed "DXR Shell"
        !insertmacro ComponentLogo ${SecShell} $G_ShellInstalled "displayxr-shell" "DXR Shell"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecShell}
            ${If} $G_ShellInstalled == 0
                DetailPrint "Installing DisplayXR Shell..."
                ${BLog} "DXR Shell: not installed (or being repaired), installing ${SHELL_VER}."
                File "${BUNDLE_STAGE}\${SHELL_EXE}"
                StrCpy $G_ChildExe   "${SHELL_EXE}"
                StrCpy $G_ChildHuman "DXR Shell"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Shell" $0 0
                ${EndIf}
                Delete "$INSTDIR\${SHELL_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_ShellVer "${SHELL_VER}" "${SHELL_EXE}" "DXR Shell" "" 0
            ${EndIf}
        ${ElseIf} $G_ShellInstalled == 1
            DetailPrint "Removing DisplayXR Shell..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRShell" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Shell" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

    Section "DXR MCP Tools" SecMcp
        !insertmacro SkipIfRuntimeFailed "DXR MCP Tools"
        !insertmacro ComponentLogo ${SecMcp} $G_McpInstalled "mcp-tools" "DXR MCP Tools"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecMcp}
            ${If} $G_McpInstalled == 0
                DetailPrint "Installing DisplayXR MCP Tools..."
                ${BLog} "DXR MCP Tools: not installed (or being repaired), installing ${MCP_VER}."
                File "${BUNDLE_STAGE}\${MCP_EXE}"
                StrCpy $G_ChildExe   "${MCP_EXE}"
                StrCpy $G_ChildHuman "DXR MCP Tools"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR MCP Tools" $0 0
                ${EndIf}
                Delete "$INSTDIR\${MCP_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_McpVer "${MCP_VER}" "${MCP_EXE}" "DXR MCP Tools" "" 0
            ${EndIf}
        ${ElseIf} $G_McpInstalled == 1
            DetailPrint "Removing DisplayXR MCP Tools..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRMCP" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR MCP Tools" $0
            ${EndIf}
        ${EndIf}
    SectionEnd
SectionGroupEnd

SectionGroup /e "Vendor plug-ins" SecGrpVendors
    Section "DXR Leia SR Plug-in" SecLeia
        !insertmacro SkipIfRuntimeFailed "DXR Leia SR Plug-in"
        !insertmacro ComponentLogo ${SecLeia} $G_LeiaInstalled "leia-sr" "DXR Leia SR Plug-in"
        SetOutPath "$INSTDIR"
        ${IfNot} ${SectionIsSelected} ${SecLeia}
            ${BLog} "LeiaSR decision: not made - DXR Leia SR Plug-in is not ticked."
        ${EndIf}
        ${If} ${SectionIsSelected} ${SecLeia}
            Call LeiaSRViaCatalog
            ${If} $0 == "done"
                DetailPrint "DXR Leia SR Plug-in and the LeiaSR runtime - done (DisplayXR Catalog)."
                ${BLog} "DXR Leia SR Plug-in: installed with the LeiaSR runtime through the DisplayXR Catalog."
            ${Else}
            DetailPrint "LeiaSR runtime not fetched ($0); installing the embedded DXR Leia SR plug-in."
            ${BLog} "DXR Leia SR Plug-in: LeiaSR runtime not fetched ($0); using the plug-in installer embedded in this bundle."
            ${If} $G_LeiaInstalled == 0
                DetailPrint "Installing Leia SR plug-in..."
                ${BLog} "DXR Leia SR Plug-in: not installed (or being repaired), installing ${LEIA_VER}."
                File "${BUNDLE_STAGE}\${LEIA_EXE}"
                StrCpy $G_ChildExe   "${LEIA_EXE}"
                StrCpy $G_ChildHuman "DXR Leia SR Plug-in"
                StrCpy $G_ChildArgs  "/NOSTART"
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Leia SR Plug-in" $0 0
                ${EndIf}
                Delete "$INSTDIR\${LEIA_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_LeiaVer "${LEIA_VER}" "${LEIA_EXE}" "DXR Leia SR Plug-in" "/NOSTART" 0
            ${EndIf}
            ${EndIf}
        ${ElseIf} $G_LeiaInstalled == 1
            DetailPrint "Removing Leia SR plug-in..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRLeiaSR" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Leia SR Plug-in" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

!ifdef LEIACONV_EXE
    ; Leia conversion: the display maker's 2D-to-3D conversion provider, a
    ; separate component since the plug-in stopped carrying it.
    ;
    ; ORDER IS LOAD-BEARING: this section must stay AFTER "DXR Leia SR Plug-in".
    ; On an upgrade the plug-in installer above removes the provider copy an
    ; older plug-in left behind and drops the registration that pointed at it;
    ; this installer then writes the registration for its own copy. That is
    ; the order the handover is specified in (displayxr-leia-conversion,
    ; docs/installer.md, "Handover from the Leia SR plug-in").
    ;
    ; A sub-choice of the plug-in: it is only useful where the plug-in is, so
    ; .onSelChange keeps it unchecked whenever "DXR Leia SR Plug-in" is unchecked.
    ; It needs the Leia conversion runtime, which the display maker ships with
    ; its own installer. The bundle does not embed that; on a PC with a Leia SR
    ; display and no conversion runtime it asks the DisplayXR Catalog to install
    ; it (LeiaConvRuntimeViaCatalog, below the component's own install).
    ;
    ; The child accepts /NOSTART (it never starts anything) and is passed it
    ; like every child that could.
    Section "DXR Leia Conversion" SecLeiaConv
        !insertmacro SkipIfRuntimeFailed "DXR Leia Conversion"
        !insertmacro ComponentLogo ${SecLeiaConv} $G_LeiaConvInstalled "leia-conversion" "DXR Leia Conversion"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecLeiaConv}
            ; Installed and current is not enough: the component can be on disk
            ; without being the REGISTERED provider. An older plug-in installer
            ; run after it takes the registration; the plug-in upgrade above
            ; then drops that registration with its leftover copy, and a
            ; version compare here would answer "current - skipping" over a
            ; box with no Leia conversion registered at all. So when the
            ; registration does not point into this component's install dir,
            ; run its installer again - that is what rewrites it.
            ${If} $G_LeiaConvInstalled == 1
                ReadRegStr $1 HKLM "Software\DisplayXR\Plugins\LeiaConversion" "InstallPath"
                ReadRegStr $2 HKLM "Software\DisplayXR\ConversionProviders\leia-conversion" "Binary"
                StrLen $3 $1
                StrCpy $4 $2 $3
                ${If} $1 == ""
                ${OrIf} $4 != $1
                    DetailPrint "Leia conversion is installed but is not the registered provider - registering it again."
                    StrCpy $G_LeiaConvInstalled 0
                ${EndIf}
            ${EndIf}
            ${If} $G_LeiaConvInstalled == 0
                DetailPrint "Installing Leia conversion..."
                ${BLog} "DXR Leia Conversion: not installed (or being repaired), installing ${LEIACONV_VER}."
                File "${BUNDLE_STAGE}\${LEIACONV_EXE}"
                StrCpy $G_ChildExe   "${LEIACONV_EXE}"
                StrCpy $G_ChildHuman "DXR Leia Conversion"
                StrCpy $G_ChildArgs  "/NOSTART"
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Leia Conversion" $0 0
                ${EndIf}
                Delete "$INSTDIR\${LEIACONV_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_LeiaConvVer "${LEIACONV_VER}" "${LEIACONV_EXE}" "DXR Leia Conversion" "/NOSTART" 0
            ${EndIf}
            ; The component is in place and registered. Its runtime is the
            ; display maker's: fetched through the catalog when a Leia SR
            ; display is connected and the runtime is missing, left alone
            ; everywhere else.
            Call LeiaConvRuntimeViaCatalog
            ${If} $0 == "done"
                DetailPrint "Leia conversion runtime - done (DisplayXR Catalog)."
                ${BLog} "DXR Leia Conversion: the Leia conversion runtime was installed through the DisplayXR Catalog."
            ${Else}
                DetailPrint "Leia conversion runtime not fetched ($0)."
                ${BLog} "DXR Leia Conversion: the Leia conversion runtime was not fetched ($0)."
            ${EndIf}
        ${ElseIf} $G_LeiaConvInstalled == 1
            DetailPrint "Removing Leia conversion..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRLeiaConversion" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Leia Conversion" $0
            ${EndIf}
        ${EndIf}
    SectionEnd
!endif
SectionGroupEnd

SectionGroup /e "Conversion providers" SecGrpConversion
    ; Open-model 2D-to-3D conversion provider (ADR-053 P4). Same shape as the
    ; vendor plug-in section: default-checked, pre-checked when installed, removed via
    ; its own UninstallString. The child has no /NOSTART switch (it never
    ; starts anything), so it is invoked with /S only.
    Section "DXR Open Conversion" SecOpenConv
        !insertmacro SkipIfRuntimeFailed "DXR Open Conversion"
        !insertmacro ComponentLogo ${SecOpenConv} $G_OpenConvInstalled "open-conversion" "DXR Open Conversion"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecOpenConv}
            ${If} $G_OpenConvInstalled == 0
                DetailPrint "Installing Open Conversion provider..."
                ${BLog} "DXR Open Conversion: not installed (or being repaired), installing ${OPENCONV_VER}."
                File "${BUNDLE_STAGE}\${OPENCONV_EXE}"
                StrCpy $G_ChildExe   "${OPENCONV_EXE}"
                StrCpy $G_ChildHuman "DXR Open Conversion"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Open Conversion" $0 0
                ${EndIf}
                Delete "$INSTDIR\${OPENCONV_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_OpenConvVer "${OPENCONV_VER}" "${OPENCONV_EXE}" "DXR Open Conversion" "" 0
            ${EndIf}
        ${ElseIf} $G_OpenConvInstalled == 1
            DetailPrint "Removing Open Conversion provider..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXROpenConversion" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Open Conversion" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

    ; DXR Model Builder (displayxr-conversion-open, tag line model-builder-v*):
    ; a RESEARCH item (catalog id open-conversion-model-builder, research:
    ; true). It builds research-only (non-commercial) conversion models on this
    ; PC from their official files when the user asks (displayxr-cli conv
    ; models fetch); it builds nothing by itself. UNTICKED on a fresh install
    ; (/o) and not embedded: ticking it names the item to dxr-get, which is the
    ; only way the catalog installs a research item. Pre-ticked in .onInit when
    ; already installed, so an existing install keeps being updated.
    Section "DXR Model Builder (research preview)" SecModelBuilder
        StrCpy $G_CatQuietOffline 1
        !insertmacro CatalogDemoSection ${SecModelBuilder} "DXR Model Builder" "open-conversion-model-builder" \
            "DisplayXRModelBuilder" "Software\DisplayXR\ModelBuilders\open-model-builder" \
            $G_ModelBuilderInstalled $G_ModelBuilderVer "${MODELBUILDER_VER}"
        StrCpy $G_CatQuietOffline 0
    SectionEnd
SectionGroupEnd

SectionGroup /e "Demos & samples" SecGrpDemos
    Section "DXR Splat Viewer" SecGauss
        !insertmacro SkipIfRuntimeFailed "DXR Splat Viewer"
        !insertmacro ComponentLogo ${SecGauss} $G_GaussInstalled "splat-viewer" "DXR Splat Viewer"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecGauss}
            ${If} $G_GaussInstalled == 0
                DetailPrint "Installing Gaussian Splat viewer..."
                ${BLog} "DXR Splat Viewer: not installed (or being repaired), installing ${GAUSS_VER}."
                File "${BUNDLE_STAGE}\${GAUSS_EXE}"
                StrCpy $G_ChildExe   "${GAUSS_EXE}"
                StrCpy $G_ChildHuman "DXR Splat Viewer"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Splat Viewer" $0 0
                ${EndIf}
                Delete "$INSTDIR\${GAUSS_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_GaussVer "${GAUSS_VER}" "${GAUSS_EXE}" "DXR Splat Viewer" "" 0
            ${EndIf}
        ${ElseIf} $G_GaussInstalled == 1
            DetailPrint "Removing Gaussian Splat viewer..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRGaussianSplat" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Splat Viewer" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

    Section "DXR Model Viewer" SecModelViewer
        !insertmacro SkipIfRuntimeFailed "DXR Model Viewer"
        !insertmacro ComponentLogo ${SecModelViewer} $G_ModelViewerInstalled "model-viewer" "DXR Model Viewer"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecModelViewer}
            ${If} $G_ModelViewerInstalled == 0
                DetailPrint "Installing 3D Model Viewer..."
                ${BLog} "DXR Model Viewer: not installed (or being repaired), installing ${MODELVIEWER_VER}."
                File "${BUNDLE_STAGE}\${MODELVIEWER_EXE}"
                StrCpy $G_ChildExe   "${MODELVIEWER_EXE}"
                StrCpy $G_ChildHuman "DXR Model Viewer"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Model Viewer" $0 0
                ${EndIf}
                Delete "$INSTDIR\${MODELVIEWER_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_ModelViewerVer "${MODELVIEWER_VER}" "${MODELVIEWER_EXE}" "DXR Model Viewer" "" 0
            ${EndIf}
        ${ElseIf} $G_ModelViewerInstalled == 1
            DetailPrint "Removing 3D Model Viewer..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRModelViewer" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Model Viewer" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

    Section "DXR Media Player" SecMediaPlayer
        !insertmacro SkipIfRuntimeFailed "DXR Media Player"
        !insertmacro ComponentLogo ${SecMediaPlayer} $G_MediaPlayerInstalled "media-player" "DXR Media Player"
        SetOutPath "$INSTDIR"
        ${If} ${SectionIsSelected} ${SecMediaPlayer}
            ${If} $G_MediaPlayerInstalled == 0
                DetailPrint "Installing Stereo Media Player..."
                ${BLog} "DXR Media Player: not installed (or being repaired), installing ${MEDIAPLAYER_VER}."
                File "${BUNDLE_STAGE}\${MEDIAPLAYER_EXE}"
                StrCpy $G_ChildExe   "${MEDIAPLAYER_EXE}"
                StrCpy $G_ChildHuman "DXR Media Player"
                StrCpy $G_ChildArgs  ""
                Call RunChildInstaller
                ${If} $0 != 0
                    !insertmacro ChildFailed "DXR Media Player" $0 0
                ${EndIf}
                Delete "$INSTDIR\${MEDIAPLAYER_EXE}"
            ${Else}
                !insertmacro UpgradeOrSkip $G_MediaPlayerVer "${MEDIAPLAYER_VER}" "${MEDIAPLAYER_EXE}" "DXR Media Player" "" 0
            ${EndIf}
        ${ElseIf} $G_MediaPlayerInstalled == 1
            DetailPrint "Removing Stereo Media Player..."
            ReadRegStr $1 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRMediaPlayer" "UninstallString"
            ${If} $1 != ""
                StrCpy $G_ChildRan 1
                !insertmacro ExecChild '$1 /S'
                !insertmacro ChildRemoved "DXR Media Player" $0
            ${EndIf}
        ${EndIf}
    SectionEnd

    ; DXR Avatar and DXR EarthView: optional since 2026-11-30, UNTICKED on a
    ; fresh install (/o) and not embedded - ticking one downloads it from the
    ; DisplayXR Catalog (CatalogInstall). Pre-ticked in .onInit when already
    ; installed, so an existing install keeps being updated.
    Section /o "DXR Avatar" SecAvatar
        !insertmacro CatalogDemoSection ${SecAvatar} "DXR Avatar" "avatar" "DisplayXRAvatar" "Software\DisplayXR\Demos\Avatar" \
            $G_AvatarInstalled $G_AvatarVer "${AVATAR_VER}"
    SectionEnd

    Section /o "DXR EarthView" SecEarthView
        !insertmacro CatalogDemoSection ${SecEarthView} "DXR EarthView" "earthview" "DisplayXREarthView" "Software\DisplayXR\Demos\EarthView" \
            $G_EarthViewInstalled $G_EarthViewVer "${EARTHVIEW_VER}"
    SectionEnd

    ; DXR Marble: same rules as Avatar and EarthView (David, 2026-12-16).
    Section /o "DXR Marble" SecMarble
        !insertmacro CatalogDemoSection ${SecMarble} "DXR Marble" "marble" "DisplayXRMarble" "Software\DisplayXR\Demos\Marble" \
            $G_MarbleInstalled $G_MarbleVer "${MARBLE_VER}"
    SectionEnd

!ifdef PLAY_VER
    ; DXR Play: shows the games on this PC in 3D. Same rules as Avatar and
    ; EarthView (UNTICKED on a fresh install, downloaded when ticked, pre-ticked
    ; in .onInit when already installed), with one difference: unticking it
    ; never runs its uninstaller (CATALOG_ROW_KEEP), and neither does the
    ; bundle's uninstaller. Its silent uninstall is not ready to be run
    ; unattended; remove the opt-out once a release has that fixed.
    Section /o "DXR Play" SecPlay
        !define CATALOG_ROW_KEEP
        !insertmacro CatalogDemoSection ${SecPlay} "DXR Play" "dxr-play" "DXRPlay" "Software\DisplayXR\Play" \
            $G_PlayInstalled $G_PlayVer "${PLAY_VER}"
        !undef CATALOG_ROW_KEEP
    SectionEnd
!endif
SectionGroupEnd

SectionGroup /e "Web" SecGrpWeb
    ; DXR Browser (displayxr-browser, tags vX.Y.Z; catalog id browser): the
    ; Chromium-based browser that shows inline 3D on web pages. TICKED by
    ; default (David, 2026-12-09; this reverses browser-pvt#120 D4, which had
    ; kept it out of the default install) and NOT embedded: a ~220 MB download
    ; would roughly double the .exe for every user, so dxr-get fetches it from
    ; the DisplayXR Catalog (CatalogInstall). Same rules as the Model Builder,
    ; the other default-ticked catalog row:
    ;   not installed                 -> dxr-get install browser
    ;   installed, older than the pin -> dxr-get install browser (update)
    ;   installed, same or newer      -> "is current (target ...) - skipping",
    ;                                    no network call
    ;   offline (dxr-get 10/11)       -> logged skip, no message box, not a
    ;                                    failure (G_CatQuietOffline)
    ;   unticked + installed          -> its own uninstaller
    ; A silent run (/S) installs it, like every default-ticked row.
    ; Last in the chain: it needs the runtime's dxr-get, and it is the largest
    ; download, so everything else is in place before it starts.
    Section "DXR Browser" SecBrowser
        StrCpy $G_CatQuietOffline 1
        !insertmacro CatalogDemoSection ${SecBrowser} "DXR Browser" "browser" \
            "DisplayXR Browser" "Software\DisplayXR\Browser" \
            $G_BrowserInstalled $G_BrowserVer "${BROWSER_VER}"
        StrCpy $G_CatQuietOffline 0
    SectionEnd
SectionGroupEnd

;--------------------------------
; Hidden bookkeeping section — ALWAYS runs, also after a failed child
; (no section Aborts any more — see G_ChildFailures): writes the bundle
; ARP entry, caches a copy of the bundle .exe for the Modify button,
; records the failures, and restarts the service.
;--------------------------------

Section "-FinalizeBundleArp"
    ; Back to the neutral DisplayXR logo for the wrap-up and the end of the page.
    !insertmacro ShowLogo "displayxr" "DisplayXR"
    ; After a failed runtime install the bundle did not install this
    ; version: leave the ARP entry / cache of whatever version was there
    ; (if any) untouched, exactly as the old Abort did, and go straight to
    ; the failure record + service restart.
    StrCmp $G_RuntimeFailed 1 finalize_record

    ; Cache the bundle .exe in a stable location so ARP Modify can
    ; re-launch it after the user has discarded the original download.
    CreateDirectory "${BUNDLE_CACHE_DIR}"
    CopyFiles /SILENT "$EXEPATH" "${BUNDLE_CACHE_FILE}"

    ; #25: now that this version is cached, drop every OLDER cached bundle
    ; installer so the dir doesn't accumulate one per version forever.
    !insertmacro PurgeBundleCaches "DisplayXRBundle-${BUNDLE_VERSION}.exe" INSTALL

    ; Uninstaller goes to the stable cache dir, NOT $INSTDIR — $INSTDIR is
    ; $TEMP and gets swept, which orphans the ARP entry below.
    WriteUninstaller "${BUNDLE_UNINST_FILE}"

    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "DisplayName"          "DisplayXR ${BUNDLE_VERSION}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "Publisher"            "DisplayXR"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "DisplayVersion"       "${BUNDLE_VERSION}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "UninstallString"      '"${BUNDLE_UNINST_FILE}"'
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "QuietUninstallString" '"${BUNDLE_UNINST_FILE}" /S'
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "InstallLocation"      "${BUNDLE_CACHE_DIR}"
    ; ModifyPath re-launches the cached bundle .exe so the user can
    ; re-show the Components page and add/remove components without
    ; uninstalling the whole stack. NoModify=0 makes Windows surface
    ; the Modify button in Add/Remove Programs.
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "ModifyPath"           '"${BUNDLE_CACHE_FILE}"'
    WriteRegDWORD HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "NoModify" 0
    WriteRegDWORD HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
        "NoRepair" 1

  finalize_record:
    ; Record which children failed (cleared on a clean run). The value
    ; lives on the bundle's own ARP key; after a failed FIRST install that
    ; key holds only this value, which Windows does not list (no
    ; DisplayName) and which the next run or the bundle uninstaller replaces.
    ${If} $G_ChildFailures != ""
        StrCpy $G_ChildFailures $G_ChildFailures -2      ; drop the trailing "; "
        WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
            "LastChildFailure" "$G_ChildFailures"
        DetailPrint "Components that did not install cleanly: $G_ChildFailures"
        ${BLog} "Recorded as LastChildFailure on the bundle's uninstall key: $G_ChildFailures"
    ${Else}
        DeleteRegValue HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
            "LastChildFailure"
    ${EndIf}
    ; Same key, for what a licence kept out (LicSkip / CatalogInstall exit 44).
    ; Not a failure, so it moves no exit code: a silent run that skips a
    ; prerequisite still exits 0, and fleet tools read this value to see it.
    ; Cleared by the next run that accepts it or does not need it.
    ${If} $G_LicNotAccepted != ""
        StrCpy $0 $G_LicNotAccepted -2                   ; drop the trailing "; "
        WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
            "LicencesNotAccepted" "$0"
        ${BLog} "Recorded as LicencesNotAccepted on the bundle's uninstall key: $0"
    ${Else}
        DeleteRegValue HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle" \
            "LicencesNotAccepted"
    ${EndIf}

    ; Flush the volume cache before declaring the install done (#86). NTFS
    ; journals metadata, not data: a power loss or hard reset in the minutes
    ; after the chain exits can keep every file's SIZE and lose its CONTENTS,
    ; leaving the zero-filled payload #86 found (and ProbeContent now repairs
    ; on the next run). Checking files right after writing them cannot see this
    ; -- the read is served from the very cache that has not reached the disk --
    ; so the fix is to get it to the disk. Write-VolumeCache (Windows 8+, needs
    ; the elevation the bundle already has) flushes the whole volume, which is
    ; the only way to cover files the CHILD installers wrote. Best-effort: a
    ; failure is logged and ignored.
    ; Skipped when no child ran: a no-op run wrote nothing worth flushing,
    ; and the flush cost ~2-4 s of a ~4 s no-op (installer#88 validation).
    ${If} $G_ChildRan == 1
        StrCpy $2 $PROGRAMFILES64 1
        DetailPrint "Flushing volume $2: to disk..."
        nsExec::ExecToLog '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Write-VolumeCache -DriveLetter $2"'
        Pop $0
        ${If} $0 != 0
            DetailPrint "  volume flush did not complete (exit $0) - continuing."
        ${EndIf}
    ${EndIf}

    ; -----------------------------------------------------------------
    ; #342: Restart displayxr-service so it re-probes display processors
    ; AFTER every component (esp. a vendor plug-in) has registered its
    ; HKLM\Software\DisplayXR\DisplayProcessors\* entry. The runtime
    ; installer is passed /NOSTART and -StopDisplayXRProcesses killed any
    ; running instance, so this is the ONLY start of the chain — which is
    ; why it must run even when a child failed (a runtime that was already
    ; installed is still there after a failed upgrade, and must come back).
    ; -----------------------------------------------------------------
    DetailPrint "Restarting DisplayXR Service to re-probe display processors..."
    nsExec::ExecToLog 'taskkill /f /im displayxr-service.exe'
    Pop $0
    Sleep 1500   ; let the killed process release its handles

    ReadRegStr $1 HKLM "Software\DisplayXR\Runtime" "InstallPath"
    ${If} $1 != ""
    ${AndIf} ${FileExists} "$1\displayxr-service.exe"
        ; #1478 (runtime repo): the bundle runs elevated, so a plain Exec would
        ; hand the service a High-integrity token, which the IPC layer does not
        ; expect (a Medium client cannot OpenProcess(PROCESS_DUP_HANDLE) a High
        ; service, and every child the service spawns inherits the elevation).
        ; Launch through the user's explorer.exe (Medium), the same way the
        ; logon Run key starts it. Non-blocking, mirrors the runtime installer.
        Exec 'explorer.exe "$1\displayxr-service.exe"'
        DetailPrint "DisplayXR Service restarted from $1."
        ${BLog} "DisplayXR Service: restarted from $1."
    ${Else}
        DetailPrint "displayxr-service.exe not found via Software\DisplayXR\Runtime\InstallPath ($1) - skipping restart."
        ${BLog} "DisplayXR Service: NOT restarted - displayxr-service.exe not found under InstallPath ($1)."
    ${EndIf}

    ; Third-party licences not accepted: said, never counted (see "Third-party
    ; licences": a decision, not a failure).
    ${If} $G_LicNotAccepted != ""
        StrCpy $0 $G_LicNotAccepted -2
        StrCpy $G_FinishExtra "$\r$\n$\r$\nNot installed, because its licence was not accepted (not an error): $0.$\r$\nTo add it later, open the DisplayXR Dashboard (Apps), which shows the licence and asks, or run this installer again and accept it on its licence page."
        DetailPrint "Not installed because a licence was not accepted (not an error): $0"
        ${BLog} "Not installed because a licence was not accepted: $0. Not a failure: the exit code does not count it."
    ${EndIf}

    ; Exit code for unattended callers: 2 = the runtime failed (nothing
    ; after it was installed; same code the old Abort produced), 3 = the
    ; runtime is fine but at least one other component failed. Details in
    ; the log and in LastChildFailure.
    ${If} $G_RuntimeFailed == 1
        SetErrorLevel 2
        StrCpy $G_ExitCode 2
    ${ElseIf} $G_ChildFailures != ""
        SetErrorLevel 3
        StrCpy $G_ExitCode 3
    ${EndIf}

    ; Last, so the file holds every line above it.
    DetailPrint "Install log: ${BUNDLE_LOG_FILE}"
    Push "completed"
    Call WriteInstallLog
SectionEnd

; An Abort (the preflight's Abort button) skips -FinalizeBundleArp; keep the
; log for that run too.
Function .onInstFailed
    Push "aborted"
    Call WriteInstallLog
FunctionEnd

;--------------------------------
; StartInstallLog - begin this run's install.log (see "install.log" above).
; Called by the first section, so a run cancelled on the wizard pages leaves
; the previous run's log alone (that run is still the last install). Defined
; after the sections because it reads their ${Sec*} indices.
;--------------------------------
!macro LogBefore Human InstalledVar VerVar SecIdx PinVer
    ${If} ${InstalledVar} == 1
        StrCpy $R1 "${VerVar} installed"
    ${Else}
        StrCpy $R1 "not installed"
    ${EndIf}
    ${If} ${SectionIsSelected} ${SecIdx}
        StrCpy $R1 "$R1; ticked"
    ${ElseIf} ${InstalledVar} == 1
!ifdef CATALOG_ROW_KEEP
        StrCpy $R1 "$R1; not ticked, left installed"
!else
        StrCpy $R1 "$R1; NOT ticked, so it is removed"
!endif
    ${Else}
        StrCpy $R1 "$R1; not ticked, nothing to do"
    ${EndIf}
    ${BLog} "  ${Human}: $R1; bundle pin ${PinVer}."
!macroend

Function StartInstallLog
    Push $0
    Push $1
    Push $2
    Push $3
    Push $4
    Push $5
    Push $6
    Push $R0
    Push $R1

    StrCpy $G_LogStarted 0
    CreateDirectory "${BUNDLE_CACHE_DIR}"
    Delete "${BUNDLE_LOG_PREV_FILE}"
    Rename "${BUNDLE_LOG_FILE}" "${BUNDLE_LOG_PREV_FILE}"
    ClearErrors
    FileOpen $5 "${BUNDLE_LOG_FILE}" w
    IfErrors sil_done
    FileClose $5
    StrCpy $G_LogStarted 1

    ${GetTime} "" "L" $0 $1 $2 $3 $4 $5 $6
    ${If} ${Silent}
        StrCpy $R1 "silent install (/S)"
    ${Else}
        StrCpy $R1 "interactive install"
    ${EndIf}
    ${BLog} "DisplayXR bundle ${BUNDLE_VERSION}: $R1, $2-$1-$0 $4:$5:$6."
    ${BLog} "This file replaces the log of the previous run, which is kept as install.prev.log."
    ${BLog} "Installer: $EXEPATH"
    ${GetParameters} $R0
    ${If} $R0 == ""
        StrCpy $R0 "(none)"
    ${EndIf}
    ${BLog} "Parameters: $R0"
    ${BLog} "Components (installed before this run; ticked or not; the version this bundle carries):"
    !insertmacro LogBefore "DisplayXR Runtime" $G_RuntimeInstalled $G_RuntimeVer ${SecRuntime} "${RUNTIME_VER}"
    !insertmacro LogBefore "DXR Shell" $G_ShellInstalled $G_ShellVer ${SecShell} "${SHELL_VER}"
    !insertmacro LogBefore "DXR MCP Tools" $G_McpInstalled $G_McpVer ${SecMcp} "${MCP_VER}"
    !insertmacro LogBefore "DXR Leia SR Plug-in" $G_LeiaInstalled $G_LeiaVer ${SecLeia} "${LEIA_VER}"
!ifdef LEIACONV_EXE
    !insertmacro LogBefore "DXR Leia Conversion" $G_LeiaConvInstalled $G_LeiaConvVer ${SecLeiaConv} "${LEIACONV_VER}"
!endif
    !insertmacro LogBefore "DXR Open Conversion" $G_OpenConvInstalled $G_OpenConvVer ${SecOpenConv} "${OPENCONV_VER}"
    !insertmacro LogBefore "DXR Model Builder" $G_ModelBuilderInstalled $G_ModelBuilderVer ${SecModelBuilder} "${MODELBUILDER_VER} (downloaded when ticked)"
    !insertmacro LogBefore "DXR Splat Viewer" $G_GaussInstalled $G_GaussVer ${SecGauss} "${GAUSS_VER}"
    !insertmacro LogBefore "DXR Model Viewer" $G_ModelViewerInstalled $G_ModelViewerVer ${SecModelViewer} "${MODELVIEWER_VER}"
    !insertmacro LogBefore "DXR Media Player" $G_MediaPlayerInstalled $G_MediaPlayerVer ${SecMediaPlayer} "${MEDIAPLAYER_VER}"
    !insertmacro LogBefore "DXR Avatar" $G_AvatarInstalled $G_AvatarVer ${SecAvatar} "${AVATAR_VER} (downloaded when ticked)"
    !insertmacro LogBefore "DXR EarthView" $G_EarthViewInstalled $G_EarthViewVer ${SecEarthView} "${EARTHVIEW_VER} (downloaded when ticked)"
    !insertmacro LogBefore "DXR Marble" $G_MarbleInstalled $G_MarbleVer ${SecMarble} "${MARBLE_VER} (downloaded when ticked)"
!ifdef PLAY_VER
    !define CATALOG_ROW_KEEP
    !insertmacro LogBefore "DXR Play" $G_PlayInstalled $G_PlayVer ${SecPlay} "${PLAY_VER} (downloaded when ticked)"
    !undef CATALOG_ROW_KEEP
!endif
    !insertmacro LogBefore "DXR Browser" $G_BrowserInstalled $G_BrowserVer ${SecBrowser} "${BROWSER_VER} (downloaded when ticked)"
    ${If} $G_RepairList != ""
        StrCpy $R1 $G_RepairList -2      ; drop the trailing ", "
        ${BLog} "Registry entry present but files missing or damaged (reinstalled when ticked): $R1"
    ${EndIf}

  sil_done:
    Pop $R1
    Pop $R0
    Pop $6
    Pop $5
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
FunctionEnd

;--------------------------------
; .onInit — SetRegView 64 (so HKLM\Software\... isn't redirected to
; WOW6432Node, which was bug #2 in PR #1), then read each child's
; current install state and pre-check the matching section.
;
; Must run AFTER all Section declarations so the ${SecShell} /
; ${SecMcp} / ${SecLeia} / ${SecGauss} !defines are populated by NSIS.
;--------------------------------

;--------------------------------
; Third-party licence pages (see "Third-party licences" above for the rule).
;
; LicQuery: ask the bundle's own dxr-get (in $PLUGINSDIR, see .onInit) whether
; this run would install the prerequisite and needs its licence accepted, and
; when so get its verified text.
; In (stack, push in this order): detect item, catalog item, prerequisite
; name, file for the text. Out: $0 = "none" | "show" | "error", $1 = why,
; $2 = sha256, $3 = licence URL. A page function: clobbers $0-$9, $R0, $R1.
;--------------------------------
Function LicQuery
    Pop $7 ; text file
    Pop $6 ; prerequisite name
    Pop $5 ; catalog item
    Pop $4 ; detect item
    StrCpy $0 "none"
    StrCpy $2 ""
    StrCpy $R0 ""
    ${IfNot} ${FileExists} "$PLUGINSDIR\dxr-get.exe"
        StrCpy $1 "this bundle carries no dxr-get.exe to ask the catalog with"
        Goto lq_out
    ${EndIf}
    !insertmacro CatPrereqQuery "$PLUGINSDIR\dxr-get.exe" "$4" "$5" "$6"
    ; $1 = exit, $2 = "<decision>|...|<needs_acceptance>|<sha256>|<url>"
    ; (catalog-prereq.ps1; the last three are "-" when empty).
    StrCpy $R1 $2
    !insertmacro LsrField $R1 1 $8
    ${If} $1 != 0
    ${OrIf} $8 == "error"
        StrCpy $1 "the catalog check before the install gave no answer ($R1)"
        StrCpy $2 ""
        Goto lq_out
    ${EndIf}
    ${If} $8 != "fetch"
        StrCpy $1 "the catalog check before the install said '$8' (fetch = a Leia SR display is connected and the runtime is missing)"
        StrCpy $2 ""
        Goto lq_out
    ${EndIf}
    !insertmacro LsrField $R1 7 $9
    !insertmacro LsrField $R1 8 $2
    !insertmacro LsrField $R1 9 $R0
    ${If} $R0 == "-"
        StrCpy $R0 ""
    ${EndIf}
    ${If} $9 != "True"
        StrCpy $1 "its licence is already accepted on this PC, or names no text (needs_acceptance '$9')"
        StrCpy $2 ""
        Goto lq_out
    ${EndIf}
    StrLen $8 $2
    ${If} $8 != 64
        StrCpy $1 "the catalog names no hash for its licence, so no text can be accepted"
        StrCpy $2 ""
        Goto lq_out
    ${EndIf}
    ; The text, from dxr-get terms only, checked again (catalog-terms.ps1).
    nsExec::ExecToStack /TIMEOUT=120000 '"$3" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\catalog-terms.ps1" -DxrGet "$PLUGINSDIR\dxr-get.exe" -Name "$6" -Sha256 "$2" -Out "$7"'
    Pop $8
    Pop $9
    ${WordReplace} "$9" "$\r" "" "+" $9
    ${WordReplace} "$9" "$\n" "" "+" $9
    !insertmacro LsrField $9 1 $1
    ${If} $8 == 0
    ${AndIf} $1 == "ok"
    ${AndIf} ${FileExists} "$7"
        StrCpy $0 "show"
        StrCpy $1 ""
    ${Else}
        StrCpy $0 "error"
        !insertmacro LsrField $9 2 $1
        ${If} $1 == ""
            StrCpy $1 "catalog-terms.ps1 exit $8, '$9'"
        ${EndIf}
    ${EndIf}
  lq_out:
    StrCpy $3 $R0
FunctionEnd

; LicencePage: build and show one licence page from the G_LicCur* inputs.
; A licence is longer than an NSIS string holds (NSIS_MAX_STRLEN, 1 KB), so
; the verified text (UTF-16 LE, from catalog-terms.ps1) is read from its file
; into memory and handed to an edit control with WM_SETTEXT. The control is
; created with CreateWindowExW, so it is Unicode whatever this build's
; character set: the text shown is the text accepted, without loss. Its place
; comes from a hidden placeholder sized in dialog units, so it scales with
; the DPI.
Function LicencePage
    !insertmacro MUI_HEADER_TEXT "Licence: $G_LicCurName" "Software from your 3D display's maker. Read its licence, and tick the box to accept it."
    nsDialogs::Create 1018
    Pop $0
    ${If} $0 == error
        StrCpy $G_LicCurState "error"
        Abort
    ${EndIf}
    ${NSD_CreateLabel} 0 0 100% 26u "Setup would also install the $G_LicCurName, which your 3D display needs. It is the display maker's software, under its own licence, shown below. If you do not accept it, the $G_LicCurName is not installed; everything else is."
    Pop $1
    ${NSD_CreateLabel} 0 28u 100% 82u ""
    Pop $2
    ShowWindow $2 0
    ; Placeholder rect, in the page's client coordinates.
    System::Call '*(i, i, i, i) p.r3'
    System::Call 'user32::GetWindowRect(p r2, p r3)'
    System::Call 'user32::MapWindowPoints(p 0, p r0, p r3, i 2)'
    System::Call '*$3(i .r4, i .r5, i .r6, i .r7)'
    System::Free $3
    IntOp $6 $6 - $4
    IntOp $7 $7 - $5
    System::Call 'kernel32::GetModuleHandleW(p 0) p .r8'
    ; WS_EX_CLIENTEDGE; WS_CHILD|WS_VISIBLE|WS_VSCROLL|WS_TABSTOP|ES_MULTILINE|ES_AUTOVSCROLL|ES_READONLY
    System::Call 'user32::CreateWindowExW(i 0x200, w "EDIT", w "", i 0x50210844, i r4, i r5, i r6, i r7, p r0, p 0, p r8, p 0) p .r9'
    SendMessage $2 ${WM_GETFONT} 0 0 $3
    SendMessage $9 ${WM_SETFONT} $3 1
    SendMessage $9 0x00C5 0 0   ; EM_LIMITTEXT 0 = no limit

    StrCpy $R9 0
    ${If} $G_LicCurState == "show"
    ${AndIf} $9 != 0
        StrCpy $1 $G_LicCurFile
        System::Call 'kernel32::CreateFileW(w r1, i 0x80000000, i 1, p 0, i 3, i 0, p 0) p .r3'
        ${If} $3 != -1
        ${AndIf} $3 != 0
            System::Call 'kernel32::GetFileSize(p r3, p 0) i .r4'
            ${If} $4 > 1
            ${AndIf} $4 < 16777216
                IntOp $5 $4 + 4
                System::Alloc $5   ; zero-filled: the text ends in a NUL
                Pop $6
                System::Call 'kernel32::ReadFile(p r3, p r6, i r4, *i .r7, p 0) i .r8'
                ${If} $8 != 0
                ${AndIf} $7 == $4
                    System::Call 'user32::SendMessageW(p r9, i 0x000C, p 0, p r6) i .r8'
                    ${If} $8 != 0
                        StrCpy $R9 1
                    ${EndIf}
                ${EndIf}
                System::Free $6
            ${EndIf}
            System::Call 'kernel32::CloseHandle(p r3)'
        ${EndIf}
        ${If} $R9 != 1
            StrCpy $G_LicCurState "error"
            StrCpy $G_LicCurWhy "the verified text could not be loaded into this page"
        ${EndIf}
    ${EndIf}
    ${If} $G_LicCurState != "show"
        StrCpy $1 "This licence cannot be shown here exactly as published ($G_LicCurWhy), so it cannot be accepted here, and the $G_LicCurName will not be installed. Everything else installs as usual."
        System::Call 'user32::SetWindowTextW(p r9, w r1)'
    ${EndIf}

    ${NSD_CreateCheckbox} 0 112u 100% 11u "I agree to the $G_LicCurName licence"
    Pop $G_LicCurChk
    ${NSD_Uncheck} $G_LicCurChk
    ${If} $G_LicCurState != "show"
        EnableWindow $G_LicCurChk 0
    ${EndIf}
    ${If} $G_LicCurUrl != ""
        ; The address in full, in a read-only one-line edit: a long address
        ; scrolls inside it (and can be selected and copied) instead of
        ; wrapping onto a line the page cuts off.
        ${NSD_CreateLabel} 0 127u 20% 10u "Published at:"
        Pop $1
        ${NSD_CreateText} 20% 125u 80% 12u "$G_LicCurUrl"
        Pop $1
        SendMessage $1 0x00CF 1 0   ; EM_SETREADONLY
    ${EndIf}
    nsDialogs::Show
FunctionEnd

; One pre/leave pair per prerequisite. The page shows only when its
; component is ticked and LicQuery says "show" or "error"; the catalog is asked
; once per run (Back and Next again reuse the answer). The box starts
; unticked every time the page is shown.
!macro LIC_PAGE_FUNCS N Sec DetectItem Item Name
Function LicPre${N}
    StrCpy $G_Lic${N}Agreed 0
    ${IfNot} ${SectionIsSelected} ${Sec}
        Abort
    ${EndIf}
    ${If} $G_Lic${N}State == ""
        ; The query can take seconds (catalog fetch, then the licence text):
        ; say so instead of a frozen wizard between Components and the next page.
        Banner::show /NOUNLOAD /set 76 "Checking the DisplayXR Catalog..." "Looking for software your 3D display needs, and its licence."
        Push "${DetectItem}"
        Push "${Item}"
        Push "${Name}"
        Push "$PLUGINSDIR\licence${N}.txt"
        Call LicQuery
        Banner::destroy
        StrCpy $G_Lic${N}State $0
        StrCpy $G_Lic${N}Why $1
        StrCpy $G_Lic${N}Sha $2
        StrCpy $G_Lic${N}Url $3
    ${EndIf}
    ${If} $G_Lic${N}State == "none"
        Abort
    ${EndIf}
    StrCpy $G_LicCurName "${Name}"
    StrCpy $G_LicCurState $G_Lic${N}State
    StrCpy $G_LicCurWhy $G_Lic${N}Why
    StrCpy $G_LicCurUrl $G_Lic${N}Url
    StrCpy $G_LicCurFile "$PLUGINSDIR\licence${N}.txt"
    Call LicencePage
FunctionEnd

Function LicLeave${N}
    ${NSD_GetState} $G_LicCurChk $0
    ${If} $0 == ${BST_CHECKED}
    ${AndIf} $G_LicCurState == "show"
    ${AndIf} $G_Lic${N}State == "show"
        StrCpy $G_Lic${N}Agreed 1
    ${EndIf}
    ${If} $G_LicCurState == "error"
        StrCpy $G_Lic${N}State "error"
        StrCpy $G_Lic${N}Why $G_LicCurWhy
    ${EndIf}
FunctionEnd
!macroend
!insertmacro LIC_PAGE_FUNCS 1 ${SecLeia} "leia-sr" "leia-sr" "${LIC_NAME1}"
!ifdef LEIACONV_EXE
!insertmacro LIC_PAGE_FUNCS 2 ${SecLeiaConv} "leia-sr" "leia-conversion" "${LIC_NAME2}"
!endif

Function .onInit
    SetRegView 64
    ; Per-machine installer → $APPDATA maps to C:\ProgramData rather
    ; than the current user's roaming dir. Affects BUNDLE_CACHE_DIR.
    SetShellVarContext all

    StrCpy $G_RuntimeInstalled 0
    StrCpy $G_ShellInstalled   0
    StrCpy $G_LeiaInstalled    0
    StrCpy $G_McpInstalled     0
    StrCpy $G_OpenConvInstalled 0
!ifdef LEIACONV_EXE
    StrCpy $G_LeiaConvInstalled 0
    StrCpy $G_LeiaConvVer      ""
!endif
    StrCpy $G_GaussInstalled   0
    StrCpy $G_ModelViewerInstalled 0
    StrCpy $G_MediaPlayerInstalled 0
    StrCpy $G_AvatarInstalled  0
    StrCpy $G_EarthViewInstalled 0
    StrCpy $G_MarbleInstalled  0
!ifdef PLAY_VER
    StrCpy $G_PlayInstalled    0
    StrCpy $G_PlayVer          ""
!endif
    StrCpy $G_ModelBuilderInstalled 0
    StrCpy $G_BrowserInstalled 0
    StrCpy $G_ChildFailures    ""
    StrCpy $G_RuntimeFailed    0
    StrCpy $G_RepairList       ""
    StrCpy $G_ChildRan         0
    StrCpy $G_RuntimeVer       ""
    StrCpy $G_ShellVer         ""
    StrCpy $G_LeiaVer          ""
    StrCpy $G_McpVer           ""
    StrCpy $G_OpenConvVer      ""
    StrCpy $G_GaussVer         ""
    StrCpy $G_ModelViewerVer   ""
    StrCpy $G_MediaPlayerVer   ""
    StrCpy $G_AvatarVer        ""
    StrCpy $G_EarthViewVer     ""
    StrCpy $G_MarbleVer        ""
    StrCpy $G_ModelBuilderVer  ""
    StrCpy $G_BrowserVer       ""
    StrCpy $G_CatOffline       0
    StrCpy $G_CatQuietOffline  0
    StrCpy $G_LogStarted       0
    StrCpy $G_ExitCode         0
    StrCpy $G_LicArgs          ""
    StrCpy $G_LicNotAccepted   ""
    StrCpy $G_Lic1State        ""
    StrCpy $G_Lic1Agreed       0
!ifdef LEIACONV_EXE
    StrCpy $G_Lic2State        ""
    StrCpy $G_Lic2Agreed       0
!endif

    ; ProbeContent's scanner: one run over every ScanContent=1 component
    ; (keep this list in step with the DetectComponent calls below).
    InitPluginsDir
    File "/oname=$PLUGINSDIR\probe-zero-filled.ps1" "${__FILEDIR__}\probe-zero-filled.ps1"
    File "/oname=$PLUGINSDIR\runtime-holders.ps1" "${__FILEDIR__}\runtime-holders.ps1"
    File "/oname=$PLUGINSDIR\catalog-prereq.ps1" "${__FILEDIR__}\catalog-prereq.ps1"
    ; The licence pages ask the catalog before the runtime (and its dxr-get)
    ; is installed: the bundle's own copy of the pinned runtime's dxr-get.exe.
    File "/oname=$PLUGINSDIR\catalog-terms.ps1" "${__FILEDIR__}\catalog-terms.ps1"
    File "/oname=$PLUGINSDIR\dxr-get.exe" "${BUNDLE_STAGE}\dxr-get.exe"
    StrCpy $G_ProbeMap ""
    !insertmacro ProbeAdd "DisplayXRMCP"
    !insertmacro ProbeAdd "DisplayXRGaussianSplat"
    !insertmacro ProbeAdd "DisplayXRModelViewer"
    !insertmacro ProbeAdd "DisplayXRMediaPlayer"
    !insertmacro ProbeAdd "DisplayXRAvatar"
    !insertmacro ProbeAdd "DisplayXREarthView"
    !insertmacro ProbeAdd "DisplayXRMarble"
    !insertmacro ProbeAdd "DisplayXRLeiaSR"
    !insertmacro ProbeAdd "DisplayXROpenConversion"
    !insertmacro ProbeAdd "DisplayXRModelBuilder"
!ifdef LEIACONV_EXE
    !insertmacro ProbeAdd "DisplayXRLeiaConversion"
!endif
    Call ProbeContentAll

    ; Runtime is RO so its checkbox state can't be unset; still record
    ; install state to skip a redundant /S re-run.
    !insertmacro DetectComponent "DisplayXR" $G_RuntimeInstalled $G_RuntimeVer "DisplayXR Runtime" 0

    ; Shell — default-checked. Pre-checked when already installed too.
    !insertmacro DetectComponent "DisplayXRShell" $G_ShellInstalled $G_ShellVer "DXR Shell" 0
    ${If} $0 != ""
        !insertmacro SelectSection ${SecShell}
    ${EndIf}

    ; MCP — default-checked. Pre-checked when already installed.
    !insertmacro DetectComponent "DisplayXRMCP" $G_McpInstalled $G_McpVer "DXR MCP Tools" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecMcp}
    ${EndIf}

    ; Gauss demo — default-checked. Pre-checked when already installed.
    !insertmacro DetectComponent "DisplayXRGaussianSplat" $G_GaussInstalled $G_GaussVer "DXR Splat Viewer" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecGauss}
    ${EndIf}

    ; Model viewer demo — default-checked. Pre-checked when already installed.
    !insertmacro DetectComponent "DisplayXRModelViewer" $G_ModelViewerInstalled $G_ModelViewerVer "DXR Model Viewer" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecModelViewer}
    ${EndIf}

    ; Media player demo — default-checked. Pre-checked when already installed.
    !insertmacro DetectComponent "DisplayXRMediaPlayer" $G_MediaPlayerInstalled $G_MediaPlayerVer "DXR Media Player" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecMediaPlayer}
    ${EndIf}

    ; Avatar demo — UNCHECKED by default (Section /o; downloaded when ticked).
    ; Pre-checked when already installed, so it keeps being updated.
    !insertmacro DetectComponent "DisplayXRAvatar" $G_AvatarInstalled $G_AvatarVer "DXR Avatar" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecAvatar}
    ${EndIf}

    ; EarthView demo — UNCHECKED by default (Section /o; downloaded when
    ; ticked). Pre-checked when already installed, so it keeps being updated.
    !insertmacro DetectComponent "DisplayXREarthView" $G_EarthViewInstalled $G_EarthViewVer "DXR EarthView" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecEarthView}
    ${EndIf}

    ; DXR Marble - UNCHECKED by default (Section /o; downloaded when ticked).
    ; Pre-checked when already installed, so it keeps being updated.
    !insertmacro DetectComponent "DisplayXRMarble" $G_MarbleInstalled $G_MarbleVer "DXR Marble" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecMarble}
    ${EndIf}

!ifdef PLAY_VER
    ; DXR Play - UNCHECKED by default (Section /o; downloaded when ticked).
    ; Pre-checked when already installed, so it keeps being updated. ScanContent
    ; 0, as for the browser: its folder holds third-party files.
    !insertmacro DetectComponent "DXRPlay" $G_PlayInstalled $G_PlayVer "DXR Play" 0
    ${If} $0 != ""
        !insertmacro SelectSection ${SecPlay}
    ${EndIf}
!endif

    ; Browser - TICKED by default (David, 2026-12-09; downloaded when ticked,
    ; skipped when current, skipped quietly when offline). ARP key
    ; "DisplayXR Browser" (with the space: browser-pvt
    ; installer/DisplayXRBrowserInstaller.nsi, !define ARP); its DisplayIcon is
    ; chrome.exe, so ProbeComponent also catches a deleted install dir.
    ; ScanContent 0: the zero-filled-file probe is not run over a Chromium tree
    ; (hundreds of third-party files, some of which may legitimately begin and
    ; end in zero pages); a false positive would re-download ~220 MB on every
    ; run. dxr-get's installed marker is Software\DisplayXR\Browser\Version
    ; (the catalog item's registry_version), which the repair path drops.
    !insertmacro DetectComponent "DisplayXR Browser" $G_BrowserInstalled $G_BrowserVer "DXR Browser" 0
    ${If} $0 != ""
        !insertmacro SelectSection ${SecBrowser}
    ${EndIf}

    ; Vendor display plug-in — default-checked like every other component,
    ; pre-checked when already installed. The bundle does NOT look for the
    ; vendor's own platform software (install-order epic, runtime #1803,
    ; B-a): the bundle knows its component list, not vendor paths. A plug-in
    ; without its platform is inert (the runtime keeps using its sim-display
    ; fallback) and becomes active once the platform is installed, in either
    ; order. Gating the default on a vendor path made a silent bundle on a
    ; box without the platform never install the plug-in at all, so
    ; installing the platform afterwards changed nothing.
    !insertmacro DetectComponent "DisplayXRLeiaSR" $G_LeiaInstalled $G_LeiaVer "DXR Leia SR Plug-in" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecLeia}
    ${EndIf}

    ; Open-model conversion provider — default-checked like every other
    ; component, pre-checked when already installed. Inert until a client
    ; asks for a 2D-to-3D task; the model downloads on first use.
    !insertmacro DetectComponent "DisplayXROpenConversion" $G_OpenConvInstalled $G_OpenConvVer "DXR Open Conversion" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecOpenConv}
    ${EndIf}

    ; Model builder — TICKED by default (David, 2026-12-09; downloaded when
    ; ticked, skipped when current, skipped quietly when offline). It builds
    ; nothing by itself: a research model needs the user's own opt-in and
    ; licence acceptance later. Also selected when already installed. Its
    ; installed marker for dxr-get is the ModelBuilders row's Version value,
    ; which its installer drops first and writes back after its files, just
    ; before the ARP values: an ARP key without that value is an install that
    ; did not finish, so it is repaired rather than called current.
    !insertmacro DetectComponent "DisplayXRModelBuilder" $G_ModelBuilderInstalled $G_ModelBuilderVer "DXR Model Builder" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecModelBuilder}
    ${EndIf}
    ${If} $G_ModelBuilderInstalled == 1
        ReadRegStr $1 HKLM "Software\DisplayXR\ModelBuilders\open-model-builder" "Version"
        ${If} $1 != ""
            StrCpy $G_ModelBuilderVer $1
        ${Else}
            StrCpy $G_ModelBuilderInstalled 0
            StrCpy $G_ModelBuilderVer ""
            StrCpy $1 "DXR Model Builder (unfinished install)"
            StrCpy $G_RepairList "$G_RepairList$1, "
        ${EndIf}
    ${EndIf}

!ifdef LEIACONV_EXE
    ; Leia conversion - default-checked with the plug-in it belongs to (every
    ; section starts checked), pre-checked when already installed. Like the
    ; plug-in it is inert without the display maker's own software. Its
    ; installed version is the component's own marker,
    ; HKLM\Software\DisplayXR\Plugins\LeiaConversion "Version" (the ARP
    ; DisplayVersion carries the same value and is the fallback).
    !insertmacro DetectComponent "DisplayXRLeiaConversion" $G_LeiaConvInstalled $G_LeiaConvVer "DXR Leia Conversion" 1
    ${If} $0 != ""
        !insertmacro SelectSection ${SecLeiaConv}
    ${EndIf}
    ${If} $G_LeiaConvInstalled == 1
        ReadRegStr $1 HKLM "Software\DisplayXR\Plugins\LeiaConversion" "Version"
        ${If} $1 != ""
            StrCpy $G_LeiaConvVer $1
        ${EndIf}
    ${EndIf}
!endif
FunctionEnd

!ifdef LEIACONV_EXE
;--------------------------------
; .onSelChange - "DXR Leia Conversion" is a sub-choice of "DXR Leia SR Plug-in".
;
; $0 is the index of the row the user just clicked (a group row for a group
; click). The only state to repair is conversion checked + plug-in unchecked:
;   the user ticked the conversion  -> tick the plug-in it needs;
;   anything else (the plug-in or its group was unticked) -> untick the
;   conversion, which the section then removes if it was installed.
; Never fires in a silent run, where every section keeps its default (checked).
;--------------------------------
Function .onSelChange
    ${If} ${SectionIsSelected} ${SecLeiaConv}
    ${AndIfNot} ${SectionIsSelected} ${SecLeia}
        ${If} $0 == ${SecLeiaConv}
            !insertmacro SelectSection ${SecLeia}
        ${Else}
            !insertmacro UnselectSection ${SecLeiaConv}
        ${EndIf}
    ${EndIf}
FunctionEnd
!endif

Function un.onInit
    SetRegView 64
    SetShellVarContext all
FunctionEnd

;--------------------------------
; Section descriptions — shown as tooltips on hover (SMALLDESC layout).
; The box shows two lines: keep each text under about 90 characters, or its end
; is cut off.
;--------------------------------

LangString DESC_SecRuntime ${LANG_ENGLISH} "Core OpenXR runtime, service, and native compositors. Required by every other component."
LangString DESC_SecShell   ${LANG_ENGLISH} "Spatial workspace + window manager for 3D apps. Multi-app layouts, chrome, file picker."
LangString DESC_SecMcp     ${LANG_ENGLISH} "Claude / AI control adapter for DisplayXR. Required for the displayxr-mcp Tools experience."
LangString DESC_SecModelBuilder ${LANG_ENGLISH} "Research preview, non-commercial. Builds 2D-to-3D models on this PC when you ask for one."
LangString DESC_SecOpenConv ${LANG_ENGLISH} "Turns 2D photos and video into 3D with open models. Works without a Leia display."
!ifdef LEIACONV_EXE
LangString DESC_SecLeiaConv ${LANG_ENGLISH} "2D-to-3D conversion for Leia SR displays. Fetches the Leia conversion runtime if needed."
!endif
LangString DESC_SecLeia    ${LANG_ENGLISH} "Needed for Leia SR 3D displays. Harmless on other PCs: it stays inactive."
LangString DESC_SecGauss   ${LANG_ENGLISH} "Sample 3D scene viewer (Gaussian splatting renderer). Standalone DisplayXR app."
LangString DESC_SecModelViewer ${LANG_ENGLISH} "glTF 2.0 PBR model viewer (.glb/.gltf). Standalone DisplayXR app."
LangString DESC_SecMediaPlayer ${LANG_ENGLISH} "Stereo 3D photo/video media player. Standalone DisplayXR app."
LangString DESC_SecAvatar    ${LANG_ENGLISH} "See-through 3D avatar over the live screen. Downloaded during setup."
LangString DESC_SecBrowser   ${LANG_ENGLISH} "Web browser that shows 3D inside web pages. Downloaded during setup (about 220 MB)."
LangString DESC_SecEarthView ${LANG_ENGLISH} "3D cities from Google. Needs a Google Map Tiles API key. Downloaded during setup."
LangString DESC_SecMarble    ${LANG_ENGLISH} "Marble maze: tilt the board with the mouse or a gamepad. Downloaded during setup."
!ifdef PLAY_VER
LangString DESC_SecPlay      ${LANG_ENGLISH} "Shows PC games from your Steam library in 3D. Few tested so far. Downloaded during setup."
!endif

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
    !insertmacro MUI_DESCRIPTION_TEXT ${SecRuntime} $(DESC_SecRuntime)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecShell}   $(DESC_SecShell)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecMcp}     $(DESC_SecMcp)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecLeia}    $(DESC_SecLeia)
!ifdef LEIACONV_EXE
    !insertmacro MUI_DESCRIPTION_TEXT ${SecLeiaConv} $(DESC_SecLeiaConv)
!endif
    !insertmacro MUI_DESCRIPTION_TEXT ${SecOpenConv} $(DESC_SecOpenConv)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecModelBuilder} $(DESC_SecModelBuilder)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecGauss}   $(DESC_SecGauss)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecModelViewer} $(DESC_SecModelViewer)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecMediaPlayer} $(DESC_SecMediaPlayer)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecAvatar} $(DESC_SecAvatar)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecEarthView} $(DESC_SecEarthView)
    !insertmacro MUI_DESCRIPTION_TEXT ${SecMarble} $(DESC_SecMarble)
!ifdef PLAY_VER
    !insertmacro MUI_DESCRIPTION_TEXT ${SecPlay} $(DESC_SecPlay)
!endif
    !insertmacro MUI_DESCRIPTION_TEXT ${SecBrowser} $(DESC_SecBrowser)
!insertmacro MUI_FUNCTION_DESCRIPTION_END


;--------------------------------
; Uninstall
;--------------------------------
;
; Exit codes are logged, not acted on: an NSIS uninstaller started without
; `_?=<dir>` copies itself to %TEMP%, relaunches and returns at once, so a 0
; here means "launched", not "finished". The order below therefore does not
; rely on any child having completed before the next one starts.
;
; Vendor plug-ins are removed by THEIR OWN uninstaller, explicitly, below.
; Since install-order epic runtime #1803 the runtime uninstaller no longer
; cascades into plug-in uninstallers nor deletes their registration, so the
; bundle must not rely on it to remove a plug-in.
;
; Walk each child's UninstallString in reverse install order
; (Browser → Marble → EarthView → Avatar → MediaPlayer → ModelViewer → Gauss → Model Builder → Open Conversion → MCP → Leia conversion → Leia SR → Shell → Runtime). Runtime last so its
; DeleteRegKey /ifempty Software\DisplayXR cleanup catches any orphan
; subkeys (per PR DisplayXR/displayxr-runtime#291 fix #4). The chain
; gracefully skips any child whose ARP key is absent — covers
; partial-install scenarios from the Components page.
; DXR Play is deliberately NOT in the chain: it is left installed (see SecPlay).

Section "Uninstall"
    Var /GLOBAL ChildUninstall

    ; -- DXR Browser (installed last, removed first) --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXR Browser" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Browser..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- DXR Marble --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRMarble" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Marble..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- EarthView --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXREarthView" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR EarthView..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- 3D Avatar --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRAvatar" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Avatar..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Stereo Media Player --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRMediaPlayer" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Media Player..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- 3D Model Viewer --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRModelViewer" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Model Viewer..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Gaussian Splat viewer --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRGaussianSplat" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Splat Viewer..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Model Builder (research preview) --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRModelBuilder" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Model Builder..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Open Conversion provider --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXROpenConversion" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Open Conversion..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- MCP Tools --
    ; ARP key names are the children's own ProductName slugs — no hyphens
    ; between "DisplayXR" and the component (the child installers write
    ; "DisplayXRMCP", "DisplayXRLeiaSR", "DisplayXRShell"). A hyphenated
    ; lookup silently misses every child.
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRMCP" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR MCP Tools..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

!ifdef LEIACONV_EXE
    ; -- Leia conversion --
    ; Only in a bundle that chains it: a bundle that never installed the
    ; component leaves a copy the user installed separately alone.
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRLeiaConversion" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Leia Conversion..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}
!endif

    ; -- Leia SR Plug-in --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRLeiaSR" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling Leia SR Plug-in..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Shell --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRShell" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DXR Shell..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; -- Standalone Unity test/sample apps --
    ; These are NOT chained by the bundle; they are installed out-of-band
    ; from the displayxr-unity-test* repos, each registering
    ; Software\DisplayXR\Unity\<name> with an InstallPath and its own
    ; Uninstall.exe underneath. Enumerate the subkeys so every present or
    ; future variant (Test, Test2DUI, TestHDRP, TestTransparent, …) is
    ; removed without hardcoding names — otherwise a bundle uninstall
    ; strands them under $PROGRAMFILES64\DisplayXR\Unity and blocks the
    ; DeleteRegKey /ifempty Software\DisplayXR cleanup below. Uninstall
    ; them before the runtime (they depend on it). Always enumerate index
    ; 0 and force-delete the component key each pass so the loop makes
    ; forward progress even if a child's async /S uninstall lags releasing
    ; the key; $R1 is a hard cap against a stuck key.
    StrCpy $R1 0
    unity_loop:
        EnumRegKey $R0 HKLM "Software\DisplayXR\Unity" 0
        StrCmp $R0 "" unity_done
        ClearErrors
        ReadRegStr $R2 HKLM "Software\DisplayXR\Unity\$R0" "InstallPath"
        ${If} $R2 != ""
        ${AndIf} ${FileExists} "$R2\Uninstall.exe"
            DetailPrint "Uninstalling Unity test app '$R0'..."
            !insertmacro ExecChild '"$R2\Uninstall.exe" /S'
            DetailPrint "  exit code: $0"
        ${EndIf}
        DeleteRegKey HKLM "Software\DisplayXR\Unity\$R0"
        IntOp $R1 $R1 + 1
        IntCmp $R1 64 unity_done unity_loop unity_done
    unity_done:
    RMDir "$PROGRAMFILES64\DisplayXR\Unity"
    DeleteRegKey /ifempty HKLM "Software\DisplayXR\Unity"

    ; -- Runtime --
    ClearErrors
    ReadRegStr $ChildUninstall HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXR" "UninstallString"
    ${If} $ChildUninstall != ""
        DetailPrint "Uninstalling DisplayXR Runtime..."
        !insertmacro ExecChild '$ChildUninstall /S'
        DetailPrint "  exit code: $0"
    ${EndIf}

    ; Tear down our own ARP entry + every cached bundle .exe.
    DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\DisplayXRBundle"
    ; #25: purge ALL cached bundle installers (KEEP=""), not just the current
    ; version — otherwise older copies survive and block the RMDir below.
    !insertmacro PurgeBundleCaches "" UNINSTALL
    ; We are RUNNING from ${BUNDLE_UNINST_FILE}, so Windows holds the file
    ; locked and a plain Delete silently no-ops. /REBOOTOK queues both the
    ; .exe and its now-empty dir for removal on next boot. The ARP key is
    ; already gone above, so the lingering .exe is inert either way.
    Delete /REBOOTOK "${BUNDLE_UNINST_FILE}"
    ; The install logs would otherwise keep the RMDir below from succeeding.
    Delete "${BUNDLE_LOG_FILE}"
    Delete "${BUNDLE_LOG_PREV_FILE}"
    RMDir /REBOOTOK "${BUNDLE_CACHE_DIR}"
    ; The component installers dxr-get downloaded (about 1 GB). The record of accepted
    ; licenses stays, so $APPDATA\DisplayXR usually outlives the uninstall.
    DetailPrint "Removing downloaded installers..."
    !insertmacro PurgeDownloads "$APPDATA\DisplayXR"
    RMDir /REBOOTOK "$APPDATA\DisplayXR"

    ; Catch any orphan parent key the runtime's own /ifempty cleanup
    ; missed. Defensive — runtime already does this, but harmless if
    ; the key is gone or non-empty.
    DeleteRegKey /ifempty HKLM "Software\DisplayXR"

    ; NOTE: no $INSTDIR cleanup here. In an uninstaller NSIS points $INSTDIR
    ; at the uninstaller's OWN dir — now ${BUNDLE_CACHE_DIR}, already swept
    ; above — not the $TEMP staging dir it meant back when the uninstaller
    ; lived there. The install-time staging dir is emptied by each section
    ; and self-cleans with $TEMP.
SectionEnd
