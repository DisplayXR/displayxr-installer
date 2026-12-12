# catalog-prereq.ps1 -- ask the DisplayXR Catalog (dxr-get list --json) whether
# a display-maker runtime that a catalog item needs should be fetched.
#
# Called by the bundle's LeiaSRViaCatalog and LeiaConvRuntimeViaCatalog
# (DisplayXRBundleInstaller.nsi). The query used to be inlined there as a
# `powershell -Command "..."` string; NSIS strings are capped at 1024 chars
# (NSIS_MAX_STRLEN in the stock makensis CI uses), and once the
# leia-conversion query grew past that the command was cut short, PowerShell
# failed to parse it ("Missing ]"), and the decision silently never ran
# (bundle v2.9.57). A script file has no such cap, and lint.yml now fails any
# exec string in the .nsi that gets near it.
#
# In:  -DxrGet      full path to dxr-get.exe
#      -DetectItem  catalog item whose `detected` answers "is the display here"
#      -Item        catalog item that carries the prerequisite
#      -Prereq      the prerequisite's name in that item
# Out: one line, "|"-separated:
#        <decision>|<detected>|<met>|<installable>|<action>|<dxr-get exit>|
#        <needs_acceptance>|<terms_sha256>|<terms_url>
#      The last three are the prerequisite's licence (dxr-get.md, "Third-party
#      licence acceptance"): needs_acceptance True when its installer would run
#      and that exact text is not accepted on this machine; the hash is 64 lower
#      hex digits; the URL is https. An empty one is "-" (WordFind in the .nsi
#      must not see two "|" in a row). The licence pages
#      (LicencePage in the .nsi) read them; the install-time callers ignore them.
#      decision = offline | noitem | nodisplay | noprereq | present |
#                 notinstallable | fetch
#      or, when the check itself could not be made:
#        error|<why>
#      Exit 0 with a decision, 2 with "error".

param(
    [Parameter(Mandatory = $true)][string]$DxrGet,
    [Parameter(Mandatory = $true)][string]$DetectItem,
    [Parameter(Mandatory = $true)][string]$Item,
    [Parameter(Mandatory = $true)][string]$Prereq
)

function Out-Error([string]$Why) {
    $Why = ($Why -replace '[\r\n|]+', ' ').Trim()
    Write-Output ('error|' + $Why)
    exit 2
}

try {
    $ErrorActionPreference = 'SilentlyContinue'
    $o = & $DxrGet list --json --no-runtime 2>$null | Out-String
    $x = $LASTEXITCODE
    $j = $o | ConvertFrom-Json
    # {"offline":true} and {"items":[...]} are documents; a bare list is rows. An
    # array's .offline or .items would enumerate its rows (and read as true).
    $offline = ($x -eq 10 -or $x -eq 11 -or ($j -and $j -isnot [array] -and $j.offline))
    if (-not $offline -and -not $j) {
        Out-Error ("dxr-get list --json gave no JSON document (exit $x)")
    }
    $rows = if ($j -isnot [array] -and $j.items) { $j.items } else { $j }
    $s = $rows | Where-Object { $_.id -eq $DetectItem } | Select-Object -First 1
    $i = $rows | Where-Object { $_.id -eq $Item } | Select-Object -First 1
    $p = $i.prerequisites | Where-Object { $_.name -eq $Prereq } | Select-Object -First 1
    $d = if ($offline) { 'offline' }
         elseif (-not $i) { 'noitem' }
         elseif ($s.detected -ne 'high') { 'nodisplay' }
         elseif (-not $p) { 'noprereq' }
         elseif ($p.met) { 'present' }
         elseif (-not $p.installable) { 'notinstallable' }
         else { 'fetch' }
    $na = [string]$p.needs_acceptance
    $sha = ([string]$p.terms_sha256).ToLowerInvariant()
    if (-not $na) { $na = '-' }
    if ($sha -notmatch '^[0-9a-f]{64}$') { $sha = '-' }
    $url = [string]$p.terms_url
    if ($url -notmatch '^https://[\x21-\x7E]+$' -or $url -match '[|"]') { $url = '-' }
    Write-Output ($d + '|' + [string]$s.detected + '|' + [string]$p.met + '|' + [string]$p.installable + '|' + [string]$p.action + '|' + [string]$x + '|' + $na + '|' + $sha + '|' + $url)
    exit 0
} catch {
    Out-Error ('the catalog query threw: ' + $_.Exception.Message)
}
