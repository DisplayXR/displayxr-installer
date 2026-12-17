@echo off
:: Build the DisplayXR end-user meta-installer .exe for Windows.
::
:: Reads versions.json, downloads each component's Windows installer
:: from its GitHub Release, and wraps the four .exe files in a single
:: NSIS bundle that chains them via ExecWait /S at install time.
::
:: Output: _out\DisplayXRBundle-<version>.exe
::
:: Mirrors the per-component asset table inline (Windows batch can't
:: source the runtime repo's scripts/lib/components.sh which is bash).
:: Keep the table in sync with that file when components change.

setlocal EnableDelayedExpansion

set "BUNDLE_VERSION="
set "KEEP_STAGE=0"

:parse_args
if "%~1"=="" goto :args_done
if /i "%~1"=="--version" (
    set "BUNDLE_VERSION=%~2"
    shift & shift
    goto :parse_args
)
if /i "%~1"=="--keep-stage" (
    set "KEEP_STAGE=1"
    shift
    goto :parse_args
)
if /i "%~1"=="-h" goto :usage
if /i "%~1"=="--help" goto :usage
echo ERROR: unknown arg '%~1'
exit /b 1

:usage
echo Usage: %~nx0 --version vX.Y.Z [--keep-stage]
echo.
echo Builds _out\DisplayXRBundle-X.Y.Z.exe from the per-component .exe
echo installers pinned in versions.json.
echo.
echo Prerequisites: gh (authenticated), makensis (NSIS 3.x), PowerShell.
exit /b 0

:args_done
if "%BUNDLE_VERSION%"=="" (
    echo ERROR: --version is required ^(e.g. --version v0.1.0^)
    exit /b 1
)
:: Strip leading 'v' from the version string for NSIS PRODUCT_VERSION.
if /i "%BUNDLE_VERSION:~0,1%"=="v" set "BUNDLE_VERSION=%BUNDLE_VERSION:~1%"

:: Determine REPO_ROOT. cmd's %~dp0 is unreliable under
::   cmd /S /C "CALL <temp.cmd>"
:: (the GitHub Actions `shell: cmd` invocation pattern): it returns the
:: caller's CWD instead of the script's own directory. Two sources we
:: can trust:
::   - GITHUB_WORKSPACE is always set on GitHub Actions runners.
::   - %CD% is the repo root for local-dev invocations from the repo
::     root (the documented usage).
:: Using `if defined ... set` (no parenthesized block) avoids the
:: delayed-expansion pitfall with %VAR% inside parens.
set "REPO_ROOT="
if defined GITHUB_WORKSPACE set "REPO_ROOT=%GITHUB_WORKSPACE%"
if "%REPO_ROOT%"=="" set "REPO_ROOT=%CD%"
set "VERSIONS_JSON=%REPO_ROOT%\versions.json"
set "STAGE=%REPO_ROOT%\_stage"
set "OUT_DIR=%REPO_ROOT%\_out"

if not exist "%VERSIONS_JSON%" (
    echo ERROR: versions.json not found at %VERSIONS_JSON%
    echo        Run scripts\build-bundle.bat from the repo root.
    exit /b 1
)

:: Wipe stage; preserve _out for prior artifacts.
if exist "%STAGE%" rmdir /s /q "%STAGE%"
mkdir "%STAGE%" 2>nul
mkdir "%OUT_DIR%" 2>nul

:: --- Component table (mirrors displayxr-runtime/scripts/lib/components.sh) ---
:: Keep in lockstep with that file. Columns: REPO, EXE_WINDOWS glob.

set "COMPONENT_REPO_runtime=DisplayXR/displayxr-runtime"
set "COMPONENT_EXE_runtime=DisplayXRSetup-*.exe"

set "COMPONENT_REPO_shell=DisplayXR/displayxr-shell-releases"
set "COMPONENT_EXE_shell=DisplayXRShellSetup-*.exe"

set "COMPONENT_REPO_leia_plugin=DisplayXR/displayxr-leia-plugin"
set "COMPONENT_EXE_leia_plugin=DisplayXRLeiaSRSetup-*.exe"

set "COMPONENT_REPO_mcp_tools=DisplayXR/displayxr-mcp"
set "COMPONENT_EXE_mcp_tools=DisplayXRMCPSetup-*.exe"

:: Open-model conversion provider (ADR-053 P4): registers
:: HKLM\Software\DisplayXR\ConversionProviders\open-conversion.
set "COMPONENT_REPO_conversion_open=DisplayXR/displayxr-conversion-open"
set "COMPONENT_EXE_conversion_open=DisplayXROpenConversionSetup-*.exe"

:: Leia conversion provider (2D-to-3D conversion from the display maker):
:: registers HKLM\Software\DisplayXR\ConversionProviders\leia-conversion.
:: Chained ONLY when the pinned Leia SR plug-in no longer carries the provider
:: itself - see the gate below and scripts\leia_conversion_gate.ps1.
set "COMPONENT_REPO_leia_conversion=DisplayXR/displayxr-leia-conversion"
set "COMPONENT_EXE_leia_conversion=DisplayXRLeiaConversionSetup-*.exe"

set "COMPONENT_REPO_gauss_demo=DisplayXR/displayxr-demo-gaussiansplat"
set "COMPONENT_EXE_gauss_demo=DisplayXRGaussianSplatSetup-*.exe"

set "COMPONENT_REPO_modelviewer_demo=DisplayXR/displayxr-demo-modelviewer"
set "COMPONENT_EXE_modelviewer_demo=DisplayXRModelViewerSetup-*.exe"

set "COMPONENT_REPO_mediaplayer_demo=DisplayXR/displayxr-demo-mediaplayer"
set "COMPONENT_EXE_mediaplayer_demo=DisplayXRMediaPlayerSetup-*.exe"

:: avatar_demo, earthview_demo and marble_demo are NOT downloaded or embedded: the bundle
:: offers them unticked and fetches them through the runtime's dxr-get when
:: ticked (CatalogInstall in the .nsi; catalog items `avatar`, `earthview`, `marble`).
:: Only their pins are read below, for the "already installed - update?" gate.
:: model_builder (DXR Model Builder, a research item: catalog id
:: `open-conversion-model-builder`) is wired the same way: unticked, fetched by
:: dxr-get only when ticked. Its tags are model-builder-vX.Y.Z.
:: browser (DXR Browser, catalog id `browser`) is wired the same way, TICKED by
:: default (David, 2026-12-09): a ~220 MB download fetched by dxr-get, never
:: embedded. Its tags are vX.Y.Z (preview-X.Y.Z before v1.0.0).
:: play (DXR Play, catalog id `dxr-play`) is wired like avatar_demo: unticked,
:: fetched by dxr-get only when ticked. OPTIONAL pin: versions.json has no play
:: field until its first release adds it, and until then the bundle has no row.
:: scripts\check_bundle_coverage.ps1 checks this wiring ($CatalogOnWindows).

:: --- Read pins from versions.json ---
:: Per PR DisplayXR/displayxr-runtime#291 fix #1: use function-call form
:: for ConvertFrom-Json, NOT a pipe inside `for /f`. cmd's re-quoting of
:: paths-with-spaces inside `for /f usebackq` breaks the pipe form.

call :read_pin runtime     RUNTIME_TAG
call :read_pin shell       SHELL_TAG
call :read_pin leia_plugin LEIA_TAG
call :read_pin mcp_tools   MCP_TAG
call :read_pin conversion_open OPENCONV_TAG
call :read_pin leia_conversion LEIACONV_TAG
call :read_pin gauss_demo  GAUSS_TAG
call :read_pin modelviewer_demo MODELVIEWER_TAG
call :read_pin mediaplayer_demo MEDIAPLAYER_TAG
call :read_pin avatar_demo AVATAR_TAG
call :read_pin earthview_demo EARTHVIEW_TAG
call :read_pin marble_demo MARBLE_TAG
call :read_pin model_builder MODELBUILDER_TAG
call :read_pin browser     BROWSER_TAG
call :read_pin play        PLAY_TAG

if "%RUNTIME_TAG%"=="" ( echo ERROR: versions.json missing 'runtime' pin & exit /b 1 )
if "%SHELL_TAG%"==""   ( echo ERROR: versions.json missing 'shell' pin & exit /b 1 )
if "%LEIA_TAG%"==""    ( echo ERROR: versions.json missing 'leia_plugin' pin & exit /b 1 )
if "%MCP_TAG%"==""     ( echo ERROR: versions.json missing 'mcp_tools' pin & exit /b 1 )
if "%OPENCONV_TAG%"=="" ( echo ERROR: versions.json missing 'conversion_open' pin & exit /b 1 )
if "%GAUSS_TAG%"==""   ( echo ERROR: versions.json missing 'gauss_demo' pin & exit /b 1 )
if "%MODELVIEWER_TAG%"=="" ( echo ERROR: versions.json missing 'modelviewer_demo' pin & exit /b 1 )
if "%MEDIAPLAYER_TAG%"=="" ( echo ERROR: versions.json missing 'mediaplayer_demo' pin & exit /b 1 )
if "%AVATAR_TAG%"=="" ( echo ERROR: versions.json missing 'avatar_demo' pin & exit /b 1 )
if "%EARTHVIEW_TAG%"=="" ( echo ERROR: versions.json missing 'earthview_demo' pin & exit /b 1 )
if "%MARBLE_TAG%"=="" ( echo ERROR: versions.json missing 'marble_demo' pin & exit /b 1 )
if "%MODELBUILDER_TAG%"=="" ( echo ERROR: versions.json missing 'model_builder' pin & exit /b 1 )
if "%BROWSER_TAG%"=="" ( echo ERROR: versions.json missing 'browser' pin & exit /b 1 )

:: --- Leia conversion gate ---
:: leia_plugin >= 2.24.0 (the first plug-in release WITHOUT the conversion
:: provider): chain leia_conversion, and require it - without it a display that
:: had conversion loses it on upgrade.
:: leia_plugin older: do NOT chain it - that plug-in installer still writes the
:: provider registration itself and would take it back from the component.
:: The rule (and the version) is in scripts\leia_conversion_gate.ps1; the .nsi
:: refuses to compile the component in next to an older plug-in.
set "LEIACONV_CHAIN="
for /f "usebackq delims=" %%i in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%REPO_ROOT%\scripts\leia_conversion_gate.ps1" -PluginTag "%LEIA_TAG%"`) do set "LEIACONV_CHAIN=%%i"
if /i "%LEIACONV_CHAIN%"=="chain" goto :leiaconv_gate_done
if /i "%LEIACONV_CHAIN%"=="skip"  goto :leiaconv_gate_done
echo ERROR: cannot decide whether to chain leia_conversion ^(leia_plugin pin '%LEIA_TAG%', gate said '%LEIACONV_CHAIN%'^)
exit /b 1
:leiaconv_gate_done
if /i "%LEIACONV_CHAIN%"=="chain" if "%LEIACONV_TAG%"=="" ( echo ERROR: leia_plugin %LEIA_TAG% no longer carries the conversion provider, so the bundle must chain leia_conversion - but versions.json has no 'leia_conversion' pin & exit /b 1 )

:: --- Bare versions for the NSI version-compare gate (#346) ---
:: Strip the leading 'v' from each pin so it matches the 3-part DisplayVersion
:: each component writes to its ARP key (e.g. v1.5.3 -> 1.5.3). The bundle NSI
:: feeds these to ${VersionCompare} so an in-place update only re-runs a
:: sub-installer when the pinned version is strictly newer than installed.
set "RUNTIME_VER=%RUNTIME_TAG%"
set "SHELL_VER=%SHELL_TAG%"
set "LEIA_VER=%LEIA_TAG%"
set "MCP_VER=%MCP_TAG%"
set "OPENCONV_VER=%OPENCONV_TAG%"
set "LEIACONV_VER=%LEIACONV_TAG%"
set "GAUSS_VER=%GAUSS_TAG%"
set "MODELVIEWER_VER=%MODELVIEWER_TAG%"
set "MEDIAPLAYER_VER=%MEDIAPLAYER_TAG%"
set "AVATAR_VER=%AVATAR_TAG%"
set "EARTHVIEW_VER=%EARTHVIEW_TAG%"
set "MARBLE_VER=%MARBLE_TAG%"
set "PLAY_VER=%PLAY_TAG%"
:: model_builder tags carry their own prefix (model-builder-v1.2.0 -> 1.2.0).
set "MODELBUILDER_VER=%MODELBUILDER_TAG:model-builder-=%"
:: browser tags were preview-X.Y.Z before v1.0.0 (browser-pvt#120); strip either shape.
set "BROWSER_VER=%BROWSER_TAG:preview-=%"
if /i "%RUNTIME_VER:~0,1%"=="v" set "RUNTIME_VER=%RUNTIME_VER:~1%"
if /i "%SHELL_VER:~0,1%"=="v"   set "SHELL_VER=%SHELL_VER:~1%"
if /i "%LEIA_VER:~0,1%"=="v"    set "LEIA_VER=%LEIA_VER:~1%"
if /i "%MCP_VER:~0,1%"=="v"     set "MCP_VER=%MCP_VER:~1%"
if /i "%OPENCONV_VER:~0,1%"=="v" set "OPENCONV_VER=%OPENCONV_VER:~1%"
if not "%LEIACONV_VER%"=="" if /i "%LEIACONV_VER:~0,1%"=="v" set "LEIACONV_VER=%LEIACONV_VER:~1%"
if /i "%GAUSS_VER:~0,1%"=="v"   set "GAUSS_VER=%GAUSS_VER:~1%"
if /i "%MODELVIEWER_VER:~0,1%"=="v" set "MODELVIEWER_VER=%MODELVIEWER_VER:~1%"
if /i "%MEDIAPLAYER_VER:~0,1%"=="v" set "MEDIAPLAYER_VER=%MEDIAPLAYER_VER:~1%"
if /i "%AVATAR_VER:~0,1%"=="v" set "AVATAR_VER=%AVATAR_VER:~1%"
if /i "%EARTHVIEW_VER:~0,1%"=="v" set "EARTHVIEW_VER=%EARTHVIEW_VER:~1%"
if /i "%MARBLE_VER:~0,1%"=="v" set "MARBLE_VER=%MARBLE_VER:~1%"
if /i "%MODELBUILDER_VER:~0,1%"=="v" set "MODELBUILDER_VER=%MODELBUILDER_VER:~1%"
if /i "%BROWSER_VER:~0,1%"=="v" set "BROWSER_VER=%BROWSER_VER:~1%"
:: The play pin is optional. cmd cannot even PARSE a %VAR:~0,1% of an empty
:: variable on an if line, so jump over the line instead of guarding it inline.
if "%PLAY_TAG%"=="" goto :play_ver_done
if /i "%PLAY_VER:~0,1%"=="v" set "PLAY_VER=%PLAY_VER:~1%"
:play_ver_done

echo ==^> DisplayXR bundle build
echo     bundle:      v%BUNDLE_VERSION%
echo     runtime:     %RUNTIME_TAG%
echo     shell:       %SHELL_TAG%
echo     leia_plugin: %LEIA_TAG%
echo     mcp_tools:   %MCP_TAG%
echo     conversion_open: %OPENCONV_TAG%
if /i "%LEIACONV_CHAIN%"=="chain" echo     leia_conversion: %LEIACONV_TAG%
if /i "%LEIACONV_CHAIN%"=="skip"  echo     leia_conversion: not chained ^(leia_plugin %LEIA_TAG% still carries the conversion provider^)
echo     gauss_demo:  %GAUSS_TAG%
echo     modelviewer: %MODELVIEWER_TAG%
echo     mediaplayer: %MEDIAPLAYER_TAG%
echo     avatar:      %AVATAR_TAG%
echo     earthview:   %EARTHVIEW_TAG%
echo     marble:      %MARBLE_TAG%
echo     model_builder: %MODELBUILDER_TAG% ^(optional, downloaded when ticked^)
echo     browser:     %BROWSER_TAG% ^(optional, downloaded when ticked^)
if not "%PLAY_TAG%"=="" echo     play:        %PLAY_TAG% ^(optional, downloaded when ticked^)
if "%PLAY_TAG%"=="" echo     play:        no pin yet, so no DXR Play row in this bundle

:: --- Download each component's installer into _stage\<name>\ ---
call :download_component runtime     %RUNTIME_TAG% || exit /b 1
call :download_component shell       %SHELL_TAG%   || exit /b 1
call :download_component leia_plugin %LEIA_TAG%    || exit /b 1
call :download_component mcp_tools   %MCP_TAG%     || exit /b 1
call :download_component conversion_open %OPENCONV_TAG% || exit /b 1
if /i "%LEIACONV_CHAIN%"=="chain" call :download_component leia_conversion %LEIACONV_TAG% || exit /b 1
call :download_component gauss_demo  %GAUSS_TAG%   || exit /b 1
call :download_component modelviewer_demo %MODELVIEWER_TAG% || exit /b 1
call :download_component mediaplayer_demo %MEDIAPLAYER_TAG% || exit /b 1

:: --- Capture the actual downloaded filenames (globs may match different builds) ---
call :find_exe runtime     RUNTIME_EXE_FILE || exit /b 1
call :find_exe shell       SHELL_EXE_FILE   || exit /b 1
call :find_exe leia_plugin LEIA_EXE_FILE    || exit /b 1
call :find_exe mcp_tools   MCP_EXE_FILE     || exit /b 1
call :find_exe conversion_open OPENCONV_EXE_FILE || exit /b 1
set "LEIACONV_EXE_FILE="
if /i "%LEIACONV_CHAIN%"=="chain" call :find_exe leia_conversion LEIACONV_EXE_FILE || exit /b 1
call :find_exe gauss_demo  GAUSS_EXE_FILE   || exit /b 1
call :find_exe modelviewer_demo MODELVIEWER_EXE_FILE || exit /b 1
call :find_exe mediaplayer_demo MEDIAPLAYER_EXE_FILE || exit /b 1

:: Copy all .exe files into _stage\bundle\ where NSIS expects them.
set "BUNDLE_STAGE=%STAGE%\bundle"
mkdir "%BUNDLE_STAGE%" 2>nul
copy /Y "%STAGE%\runtime\%RUNTIME_EXE_FILE%"        "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\shell\%SHELL_EXE_FILE%"            "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\leia_plugin\%LEIA_EXE_FILE%"       "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\mcp_tools\%MCP_EXE_FILE%"          "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\conversion_open\%OPENCONV_EXE_FILE%" "%BUNDLE_STAGE%\" >nul || exit /b 1
if /i "%LEIACONV_CHAIN%"=="chain" copy /Y "%STAGE%\leia_conversion\%LEIACONV_EXE_FILE%" "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\gauss_demo\%GAUSS_EXE_FILE%"       "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\modelviewer_demo\%MODELVIEWER_EXE_FILE%" "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%STAGE%\mediaplayer_demo\%MEDIAPLAYER_EXE_FILE%" "%BUNDLE_STAGE%\" >nul || exit /b 1
copy /Y "%REPO_ROOT%\LICENSE"                       "%BUNDLE_STAGE%\" >nul || exit /b 1

:: dxr-get.exe of the pinned runtime release (a standalone asset of every
:: runtime release). The bundle runs its own copy BEFORE the install page to
:: ask the catalog whether a display-maker runtime would be installed and needs
:: its licence accepted, and to show that licence: the runtime child, and the
:: dxr-get it lays down, only run during the install (DisplayXRBundleInstaller.nsi,
:: "Third-party licences"). Required: without it the pages cannot be shown.
echo ==^> [dxr-get @ %RUNTIME_TAG%] downloading from %COMPONENT_REPO_runtime%
del /q "%BUNDLE_STAGE%\dxr-get.exe" 2>nul
gh release download "%RUNTIME_TAG%" --repo "%COMPONENT_REPO_runtime%" --pattern "dxr-get.exe" --dir "%BUNDLE_STAGE%"
if errorlevel 1 (
    echo ERROR: gh release download failed for dxr-get.exe ^(runtime %RUNTIME_TAG%^)
    exit /b 1
)
if not exist "%BUNDLE_STAGE%\dxr-get.exe" (
    echo ERROR: runtime release %RUNTIME_TAG% has no dxr-get.exe asset
    exit /b 1
)

:: --- Invoke makensis ---
echo ==^> makensis -^> %OUT_DIR%\DisplayXRBundle-%BUNDLE_VERSION%.exe

:: Leia conversion: its two defines are passed only when the gate chained it.
:: Without LEIACONV_EXE the .nsi compiles the section out entirely.
set "LEIACONV_DEFS="
if /i "%LEIACONV_CHAIN%"=="chain" set LEIACONV_DEFS="/DLEIACONV_EXE=%LEIACONV_EXE_FILE%" "/DLEIACONV_VER=%LEIACONV_VER%"
:: Without PLAY_VER the .nsi compiles the DXR Play row out entirely.
set "PLAY_DEFS="
if not "%PLAY_VER%"=="" set PLAY_DEFS="/DPLAY_VER=%PLAY_VER%"

:: Quote every /D value so makensis doesn't tokenize on whitespace when
:: BUNDLE_STAGE / OUT_DIR contains a space (e.g. dev machines under
:: C:\Users\<name with space>\...). CI's GITHUB_WORKSPACE is space-free
:: so this only surfaces on local runs.
makensis ^
    "/DBUNDLE_VERSION=%BUNDLE_VERSION%" ^
    "/DRUNTIME_EXE=%RUNTIME_EXE_FILE%" ^
    "/DSHELL_EXE=%SHELL_EXE_FILE%" ^
    "/DLEIA_EXE=%LEIA_EXE_FILE%" ^
    "/DMCP_EXE=%MCP_EXE_FILE%" ^
    "/DOPENCONV_EXE=%OPENCONV_EXE_FILE%" ^
    %LEIACONV_DEFS% ^
    "/DGAUSS_EXE=%GAUSS_EXE_FILE%" ^
    "/DMODELVIEWER_EXE=%MODELVIEWER_EXE_FILE%" ^
    "/DMEDIAPLAYER_EXE=%MEDIAPLAYER_EXE_FILE%" ^
    "/DRUNTIME_VER=%RUNTIME_VER%" ^
    "/DSHELL_VER=%SHELL_VER%" ^
    "/DLEIA_VER=%LEIA_VER%" ^
    "/DMCP_VER=%MCP_VER%" ^
    "/DOPENCONV_VER=%OPENCONV_VER%" ^
    "/DGAUSS_VER=%GAUSS_VER%" ^
    "/DMODELVIEWER_VER=%MODELVIEWER_VER%" ^
    "/DMEDIAPLAYER_VER=%MEDIAPLAYER_VER%" ^
    "/DAVATAR_VER=%AVATAR_VER%" ^
    "/DEARTHVIEW_VER=%EARTHVIEW_VER%" ^
    "/DMARBLE_VER=%MARBLE_VER%" ^
    "/DMODELBUILDER_VER=%MODELBUILDER_VER%" ^
    "/DBROWSER_VER=%BROWSER_VER%" ^
    %PLAY_DEFS% ^
    "/DBUNDLE_STAGE=%BUNDLE_STAGE%" ^
    "/DOUTPUT_DIR=%OUT_DIR%" ^
    "%REPO_ROOT%\installer\windows\DisplayXRBundleInstaller.nsi"
if errorlevel 1 (
    echo ERROR: makensis failed
    exit /b 1
)

if "%KEEP_STAGE%"=="0" rmdir /s /q "%STAGE%"

echo ==^> Done. Output: %OUT_DIR%\DisplayXRBundle-%BUNDLE_VERSION%.exe
exit /b 0


:: ============================================================
:: Helpers
:: ============================================================

:read_pin
:: %1 = key name (e.g. runtime, shell)
:: %2 = output variable name
:: Per PR #291 fix #1: ConvertFrom-Json (Get-Content ...) — NOT a pipe.
set "_RP_KEY=%~1"
set "_RP_VAR=%~2"
set "%_RP_VAR%="
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "$d = ConvertFrom-Json (Get-Content -Raw '%VERSIONS_JSON%'); $v = $d.%_RP_KEY%; if ($v) { Write-Output $v }"`) do set "%_RP_VAR%=%%i"
exit /b 0


:download_component
:: %1 = component name (runtime, shell, leia_plugin, mcp_tools, conversion_open, ...)
:: %2 = tag (e.g. v1.4.2)
set "_DC_NAME=%~1"
set "_DC_TAG=%~2"
call set "_DC_REPO=%%COMPONENT_REPO_%_DC_NAME%%%"
call set "_DC_GLOB=%%COMPONENT_EXE_%_DC_NAME%%%"
set "_DC_DIR=%STAGE%\%_DC_NAME%"
mkdir "%_DC_DIR%" 2>nul

echo ==^> [%_DC_NAME% @ %_DC_TAG%] downloading from %_DC_REPO% ^(pattern: %_DC_GLOB%^)
gh release download "%_DC_TAG%" --repo "%_DC_REPO%" --pattern "%_DC_GLOB%" --dir "%_DC_DIR%"
if errorlevel 1 (
    echo ERROR: gh release download failed for %_DC_NAME%
    exit /b 1
)
exit /b 0


:find_exe
:: %1 = component name
:: %2 = output variable name (filename only, not full path)
:: Resolves the wildcard to a real filename and sets the output variable.
set "_FE_NAME=%~1"
set "_FE_VAR=%~2"
set "%_FE_VAR%="
for %%f in ("%STAGE%\%_FE_NAME%\*.exe") do set "%_FE_VAR%=%%~nxf"
if "!%_FE_VAR%!"=="" (
    echo ERROR: no .exe landed for %_FE_NAME% in %STAGE%\%_FE_NAME%\
    exit /b 1
)
exit /b 0
