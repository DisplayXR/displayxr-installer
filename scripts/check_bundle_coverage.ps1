<#
.SYNOPSIS
    Drift guard: every component pinned in versions.json must be chained by
    BOTH bundle build scripts (Windows build-bundle.bat + macOS build-bundle.sh).

.DESCRIPTION
    The bundle gap that shipped in v0.15.0 — mediaplayer_demo was pinned in
    versions.json (auto-mirrored by the runtime's versions-bump flow) but the
    bundle's build scripts + NSI never consumed it, so it was silently dropped
    from the installer. Adding a pin to versions.json does NOT auto-wire it
    into the bundle; this check makes that omission fail CI instead of
    shipping a bundle that's missing a component.

    Windows  — every component key must have a COMPONENT_REPO_<key>= entry in
               build-bundle.bat.
    macOS    — every component key must have a `process_component <key>` call
               in build-bundle.sh. process_component itself gracefully skips a
               component whose runtime components.sh table has no macOS .pkg
               glob, so calling it unconditionally is safe; what we guard
               against is forgetting to call it at all.

    Not every pin is a bundle component. Membership in versions.json means
    "the dev orchestrator can install this as a released asset", which is a
    wider set than "the meta-bundle chains this" - so a pin may be
    deliberately unbundled. Those are named in $IntentionallyUnbundled below
    with the reason, and reported as skipped rather than passed over in
    silence. An unlisted pin still fails, which is the point of the guard.

    One pin is CONDITIONALLY bundled: leia_conversion (the Leia conversion
    component). The rule is scripts/leia_conversion_gate.ps1:

      leia_plugin >= the gate version  -> it MUST be chained (it is treated
                                          like any other component below);
      leia_plugin <  the gate version  -> it must NOT be chained (reported as
                                          skipped, with the reason).

    The state flips when the runtime mirrors a new leia_plugin pin into
    versions.json - a commit no PR in this repo reviews. So the wiring is
    checked in BOTH states: the build scripts and the .nsi must already carry
    the gated component, and the three copies of the gate version (the .ps1,
    scripts/lib/leia-conversion-gate.sh, LEIACONV_MIN_LEIA_VER in the .nsi)
    must be equal. Otherwise the day the plug-in pin moves, the bundle would
    quietly ship without the component.

    Windows has a second way to chain a component: DOWNLOAD-ON-TICK. A pin in
    $CatalogOnWindows is not embedded in the .exe; its section (ticked or not
    by default, per component) runs, when ticked, the installed runtime's
    dxr-get to fetch it
    from the signed DisplayXR Catalog (CatalogDemoSection / CatalogInstall in
    the .nsi). For those the check is: the .nsi calls CatalogDemoSection with
    that catalog id, and build-bundle.bat does NOT download it (embedding it as
    well would defeat the point and is what the .nsi's !error forbids).

    Exit 0 when every component is chained on both platforms; exit 1 (listing
    the orphans per platform) otherwise.
#>

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$versionsPath = Join-Path $repoRoot 'versions.json'
$batPath = Join-Path $repoRoot 'scripts/build-bundle.bat'
$shPath  = Join-Path $repoRoot 'scripts/build-bundle.sh'
$linuxPath   = Join-Path $repoRoot 'scripts/build-bundle-linux.sh'
$gateShPath  = Join-Path $repoRoot 'scripts/lib/leia-conversion-gate.sh'
$nsiPath     = Join-Path $repoRoot 'installer/windows/DisplayXRBundleInstaller.nsi'

# Defines $LeiaConversionMinPlugin and Test-LeiaConversionChained.
. (Join-Path $PSScriptRoot 'leia_conversion_gate.ps1')

if (-not (Test-Path $versionsPath)) { Write-Error "versions.json not found at $versionsPath"; exit 1 }
if (-not (Test-Path $batPath))      { Write-Error "build-bundle.bat not found at $batPath"; exit 1 }
if (-not (Test-Path $shPath))       { Write-Error "build-bundle.sh not found at $shPath"; exit 1 }

$versions = Get-Content -Raw $versionsPath | ConvertFrom-Json
$bat = Get-Content -Raw $batPath
$sh  = Get-Content -Raw $shPath
foreach ($p in @($linuxPath, $gateShPath, $nsiPath)) {
    if (-not (Test-Path $p)) { Write-Error "$p not found"; exit 1 }
}
$linux  = Get-Content -Raw $linuxPath
$gateSh = Get-Content -Raw $gateShPath
$nsi    = Get-Content -Raw $nsiPath

# Pins that are deliberately NOT chained by the bundle. Being in versions.json
# only means setup-displayxr can install the component from a released asset;
# enrolment in DisplayXRBundle-*.exe is a separate decision. Keep the reason
# next to the entry - a bare allowlist decays into "someone silenced the guard
# once, and nobody remembers why".
$IntentionallyUnbundled = @{
      cnsdk_services = 'Android only, and not installable by setup-displayxr at all: it pins the pair of CNSDK display-service APKs on the PRIVATE repo LeiaInc/CNSDK, fetched with LEIALOFT_GITHUB_TOKEN by build-android-bundle.yml to assemble the Android tablet bundle. The desktop bundle is Windows/macOS installers and has no Android lane to chain it into. This is the pin that made versions.json membership mean "desktop orchestrator installs it OR a platform bundle pins it".'
    camera_app = 'Android only. DXR Camera, DisplayXR/displayxr-camera: the 3D photo and video app for a device with a stereo camera pair. It ships one Android APK and no desktop installer, so there is nothing for the desktop bundle or setup-displayxr to chain. build-android-bundle.yml puts it in the Android tablet bundle and the Android installer app installs it by default (David, 2026-12-06).'
    marble_demo = 'Android only. DXR Marble, DisplayXR/displayxr-demo-marble: a tilt-controlled marble maze. It ships one Android APK and no desktop installer, so there is nothing for the desktop bundle or setup-displayxr to chain. build-android-bundle.yml puts it in the Android tablet bundle and the Android installer app installs it by default (David, 2026-12-14). Remove this entry when a desktop installer exists and the bundle chains it.'
    leia_conversion = "CONDITIONAL, and not chained by this bundle: the pinned Leia SR plug-in (leia_plugin) is older than v$LeiaConversionMinPlugin and still carries the conversion provider itself, so its installer would take the provider registration back from the component (Windows) and the two packages conflict (Linux). The component is wired into every build script behind scripts/leia_conversion_gate.ps1 and is chained - and required - from the first bundle whose leia_plugin pin is >= v$LeiaConversionMinPlugin. Until then: setup-displayxr --with leia-conversion. It needs the display maker's conversion runtime, which has its own installer and is never fetched by DisplayXR."
    tracking_open = 'NOT RELEASED YET (listed ahead of the key: the first release whose versions-bump dispatch reaches the runtime ADDS it to versions.json and mirrors it here in the same run). Open camera tracking provider, DisplayXR/displayxr-tracking-open: one binary registered as the viewer-tracking provider open-tracking and the hands input provider open-tracking-hands. Opt-in (setup-displayxr --with open-tracking): it opens a camera, so it must never ride a default install. Windows and Linux: offered from the signed catalog (item open-tracking), never embedded. macOS: productbuild cannot download, so build-bundle.sh embeds the released .pkg as an UNTICKED choice once the key exists (extract_tracking_open; ticked only where the provider is already on disk, greyed out where no runtime new enough for its preinstall is installed yet). It stays in this table because the Windows bundle does not chain it.'
    ultraleap = 'NOT RELEASED YET (same as the entry above: listed ahead of the key). Ultraleap hands input provider, DisplayXR/displayxr-ultraleap, moved out of the runtime trunk. Opt-in (setup-displayxr --with ultraleap): it needs the Ultraleap tracking software and a camera, and a build installs only on the one runtime release it was built at (runtime ADR-063), so a bundle that pins a newer runtime could not install it anyway. Offered from the signed catalog, with its exact runtime range, never embedded by default.'
}

# Chained on Windows by download-on-tick (not embedded): versions.json field ->
# catalog item id (displayxr-runtime scripts/gen_catalog.py, V2_ITEMS). Still
# embedded on macOS (productbuild cannot download), so the macOS check below
# applies to them unchanged. David, 2026-11-30: Avatar and EarthView stay
# available but are unticked by default, and fetched only when ticked.
$CatalogOnWindows = @{
    avatar_demo    = 'avatar'
    earthview_demo = 'earthview'
    # David, 2026-12-04: the model builder is a download-on-tick row too
    # (ticked by default since 2026-12-09, quiet skip when offline). It is a
    # research item (catalog research: true): dxr-get never installs it unless
    # it is named, and ticking the row is what names it.
    model_builder  = 'open-conversion-model-builder'
    # David, 2026-12-09: the DXR Browser is now OFFERED by the Windows bundle,
    # TICKED by default (quiet skip when offline, like the model builder). This
    # reverses browser-pvt#120 D4, which kept the browser out of the default
    # install ("opt-in only", setup-displayxr --with browser): it used to be in
    # $IntentionallyUnbundled for that reason. Downloaded by dxr-get (~220 MB),
    # never embedded in the .exe.
    browser        = 'browser'
    # DXR Play: unticked, downloaded when ticked. Listed ahead of the key: its
    # first release's versions-bump ADDS `play` to versions.json and mirrors it
    # here. Until then the row compiles out (no PLAY_VER).
    play           = 'dxr-play'
}

# Download-on-tick pins with no macOS .pkg, so build-bundle.sh has nothing to
# chain: the macOS check is skipped for these (and only these), with the reason.
# Every other $CatalogOnWindows pin is still embedded on macOS and checked there.
$NotOnMacOS = @{
    play = 'DXR Play is a Windows app: there is no macOS build.'
    browser = 'Not chained by the macOS bundle (yet): the browser ships macOS as a .dmg (DisplayXR-Browser-X.Y.Z-mac-arm64.dmg), not a .pkg, so productbuild has no component package to embed, and a productbuild bundle cannot download. Users install it from the browser release. Windows-only in the bundle as of David, 2026-12-09.'
    model_builder = 'Windows and Linux only: the model builder (displayxr-conversion-open, model-builder-vX.Y.Z) ships DisplayXRModelBuilderSetup-*.exe and a Linux .deb/tarball, no macOS .pkg. The Linux tarball does not carry it either (unticked there means not in the tarball).'
}

# leia_conversion is unbundled only while the gate says "skip". Once the
# plug-in pin reaches the gate version it leaves the table and is held to the
# same "chained by both build scripts" check as every other component.
$leiaPluginPin = $versions.leia_plugin
if (-not $leiaPluginPin) { Write-Error "versions.json has no 'leia_plugin' pin"; exit 1 }
$leiaConvChained = Test-LeiaConversionChained $leiaPluginPin
if ($leiaConvChained) {
    $IntentionallyUnbundled.Remove('leia_conversion')
    if (-not $versions.leia_conversion) {
        Write-Host "ERROR: leia_plugin $leiaPluginPin no longer carries the conversion provider, so the bundle must chain leia_conversion - but versions.json has no 'leia_conversion' pin." -ForegroundColor Red
        exit 1
    }
    Write-Host "GATE: leia_plugin $leiaPluginPin >= v$LeiaConversionMinPlugin - leia_conversion MUST be chained."
} else {
    Write-Host "GATE: leia_plugin $leiaPluginPin < v$LeiaConversionMinPlugin - leia_conversion must NOT be chained."
}

# Every property except the JSON-schema pointer is a pinned component.
$allPins    = $versions.PSObject.Properties.Name | Where-Object { $_ -ne '$schema' }
$components = $allPins | Where-Object { -not $IntentionallyUnbundled.ContainsKey($_) }
$skipped    = @($allPins | Where-Object { $IntentionallyUnbundled.ContainsKey($_) })

foreach ($s in $skipped) {
    Write-Host "SKIP: '$s' is pinned but intentionally unbundled - $($IntentionallyUnbundled[$s])"
}

$winOrphans = @()
$macOrphans = @()
# A catalog row listed ahead of its pin must exist already, or the first release
# that adds the key would turn this check red on main.
foreach ($c in $CatalogOnWindows.Keys) {
    if ($allPins -contains $c) { continue }  # checked below
    if ($nsi -notmatch ('(?m)^\s*!insertmacro\s+CatalogDemoSection\s+\$\{\w+\}\s+"[^"]+"\s+"' + [regex]::Escape($CatalogOnWindows[$c]) + '"')) {
        $winOrphans += "$c (no pin yet, and no CatalogDemoSection for catalog id '$($CatalogOnWindows[$c])' in the .nsi)"
    } else {
        Write-Host "AHEAD: '$c' has no pin yet; its download-on-tick row is in place and compiles out until it has one."
    }
}
foreach ($c in $components) {
    if ($CatalogOnWindows.ContainsKey($c)) {
        $id = $CatalogOnWindows[$c]
        if ($nsi -notmatch ('(?m)^\s*!insertmacro\s+CatalogDemoSection\s+\$\{\w+\}\s+"[^"]+"\s+"' + [regex]::Escape($id) + '"')) {
            $winOrphans += "$c (no CatalogDemoSection for catalog id '$id' in the .nsi)"
        }
        if ($bat -match [regex]::Escape("COMPONENT_REPO_$c=")) {
            $winOrphans += "$c (download-on-tick, but build-bundle.bat also embeds it)"
        }
        if ($NotOnMacOS.ContainsKey($c)) {
            Write-Host "SKIP (macOS): '$c' - $($NotOnMacOS[$c])"
        } elseif ($sh -notmatch ("process_component\s+" + [regex]::Escape($c) + "\b")) {
            $macOrphans += $c
        }
        continue
    }
    if ($bat -notmatch [regex]::Escape("COMPONENT_REPO_$c=")) { $winOrphans += $c }
    if ($sh  -notmatch ("process_component\s+" + [regex]::Escape($c) + "\b")) { $macOrphans += $c }
}

$failed = $false

# --- leia_conversion wiring, checked in both gate states ---------------------
$wiring = @()
if ($bat -notmatch [regex]::Escape('COMPONENT_REPO_leia_conversion='))   { $wiring += 'build-bundle.bat has no COMPONENT_REPO_leia_conversion= entry' }
if ($bat -notmatch [regex]::Escape('leia_conversion_gate.ps1'))          { $wiring += 'build-bundle.bat does not call scripts\leia_conversion_gate.ps1' }
if ($bat -notmatch [regex]::Escape('/DLEIACONV_EXE='))                   { $wiring += 'build-bundle.bat never passes /DLEIACONV_EXE to makensis' }
if ($sh  -notmatch 'process_component\s+leia_conversion\b')               { $wiring += 'build-bundle.sh has no gated `process_component leia_conversion` call' }
if ($sh  -notmatch [regex]::Escape('leia-conversion-gate.sh'))           { $wiring += 'build-bundle.sh does not source scripts/lib/leia-conversion-gate.sh' }
if ($linux -notmatch [regex]::Escape('leia-conversion-gate.sh'))         { $wiring += 'build-bundle-linux.sh does not source scripts/lib/leia-conversion-gate.sh' }
if ($linux -notmatch 'COMPONENTS\+=\(leia_conversion\)')                 { $wiring += 'build-bundle-linux.sh never adds leia_conversion to COMPONENTS' }
if ($nsi -notmatch '(?m)^\s*Section\s+"[^"]+"\s+SecLeiaConv\s*$')      { $wiring += 'the bundle .nsi has no Leia conversion section (SecLeiaConv)' }
if ($nsi -notmatch '(?m)^!ifdef LEIACONV_EXE')                           { $wiring += 'the bundle .nsi does not gate the section on LEIACONV_EXE' }

# The section must come after the plug-in's: the handover depends on the order.
# Matched by section id, not by the label the user sees (labels are display
# strings: the "DXR <App>" rename changed them, the ids never change).
$mLeia = [regex]::Match($nsi, '(?m)^\s*Section\s+"[^"]+"\s+SecLeia\s*$')
$mConv = [regex]::Match($nsi, '(?m)^\s*Section\s+"[^"]+"\s+SecLeiaConv\s*$')
if (-not $mLeia.Success) { $wiring += 'the bundle .nsi has no Leia SR plug-in section (SecLeia)' }
if ($mLeia.Success -and $mConv.Success -and $mConv.Index -lt $mLeia.Index) { $wiring += 'the Leia conversion section (SecLeiaConv) is declared BEFORE the Leia SR plug-in section (SecLeia) (it must run after it)' }

# One gate version, three copies.
$shMin  = if ($gateSh -match '(?m)^LEIA_CONVERSION_MIN_PLUGIN="([^"]+)"') { $Matches[1] } else { '<missing>' }
$nsiMin = if ($nsi    -match '(?m)^!define LEIACONV_MIN_LEIA_VER "([^"]+)"') { $Matches[1] } else { '<missing>' }
if ($shMin -ne $LeiaConversionMinPlugin -or $nsiMin -ne $LeiaConversionMinPlugin) {
    $wiring += "the gate version differs: leia_conversion_gate.ps1=$LeiaConversionMinPlugin, leia-conversion-gate.sh=$shMin, .nsi LEIACONV_MIN_LEIA_VER=$nsiMin"
}

# User-facing bundle text names the component "DXR Leia Conversion" and its
# prerequisite "the Leia conversion runtime"; the vendor's technology name
# stays out of the installer UI and the Linux bundle's scripts and README.
$tech = 'Neur' + 'D'
foreach ($f in @($nsiPath, $linuxPath) + @(Get-ChildItem (Join-Path $repoRoot 'installer/linux') -File | ForEach-Object { $_.FullName })) {
    if ((Get-Content -Raw $f) -match $tech) { $wiring += "$f names the vendor conversion technology in user-facing bundle text" }
}

if ($wiring.Count -gt 0) {
    $failed = $true
    Write-Host "ERROR: the Leia conversion component is not wired the way the gate needs:" -ForegroundColor Red
    foreach ($w in $wiring) { Write-Host "  - $w" -ForegroundColor Red }
    Write-Host "  See scripts/leia_conversion_gate.ps1 for the rule."
}

if ($winOrphans.Count -gt 0) {
    $failed = $true
    Write-Host "ERROR: versions.json pins components the WINDOWS bundle does not chain:" -ForegroundColor Red
    foreach ($o in $winOrphans) { Write-Host "  - $o" -ForegroundColor Red }
    Write-Host "  Fix: wire into scripts\build-bundle.bat (COMPONENT_REPO_/EXE_, read_pin,"
    Write-Host "  download_component, find_exe, copy, makensis /D) + DisplayXRBundleInstaller.nsi."
}
if ($macOrphans.Count -gt 0) {
    $failed = $true
    Write-Host "ERROR: versions.json pins components the macOS bundle does not chain:" -ForegroundColor Red
    foreach ($o in $macOrphans) { Write-Host "  - $o" -ForegroundColor Red }
    Write-Host "  Fix: add a `process_component <key>` call in scripts\build-bundle.sh"
    Write-Host "  (+ an extract_<key> rule if it ships a macOS .pkg)."
}
if ($failed) {
    Write-Host ""
    Write-Host "...or drop the pin from versions.json if the component is intentionally unbundled."
    exit 1
}

Write-Host "OK: all $($components.Count) bundled versions.json components are chained by both bundle scripts ($($skipped.Count) intentionally unbundled)."
exit 0
