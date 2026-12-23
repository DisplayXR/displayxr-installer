# Compiles PurgeDownloads.nsh into a small exe and runs it on real folders.
$ErrorActionPreference = 'Stop'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("purge-dl-" + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$exe = Join-Path $tmp 'test.exe'
& makensis /V2 "/DOUT=$exe" (Join-Path $PSScriptRoot 'purge_downloads_test.nsi')
if ($LASTEXITCODE) { throw "makensis failed ($LASTEXITCODE)" }

$sha = '840d2c3a5103fdbdac5e7865c738893ad7f516a041d582729215640756024b25'
$ours = @("$sha-LeiaSR Runtime-1.0.exe", "$sha-a.exe.part", (('0' * 64) + '-b.msi'))
$notOurs = @('readme.txt', 'some-file.exe', "$sha", (('g' * 64) + '-c.exe'),
             ($sha.Substring(1) + '-short.exe'), ($sha + '0-long.exe'), ($sha.ToUpper().Replace('0', '1') + '-upper.exe'))

function New-Root([string]$name) {
    $r = Join-Path $tmp $name
    New-Item -ItemType Directory "$r\Downloads", "$r\Catalog\AcceptedTerms", "$r\Models" | Out-Null
    Set-Content "$r\Catalog\AcceptedTerms\$sha.txt" 'license'
    Set-Content "$r\Models\$sha-model.onnx" 'model'
    $r
}
function Add-Files([string]$dir, [string[]]$names) { foreach ($n in $names) { Set-Content -LiteralPath "$dir\$n" 'x' } }
function Invoke-Purge([string]$root) {
    $p = Start-Process $exe -ArgumentList "/ROOT=$root" -Wait -PassThru
    if ($p.ExitCode) { throw "exit code $($p.ExitCode) for $root" }
}
function Assert([bool]$ok, [string]$what) { if (-not $ok) { throw "FAILED: $what" }; "ok: $what" }
function Assert-RecordKept([string]$r) {
    Assert (Test-Path "$r\Catalog\AcceptedTerms\$sha.txt") 'the record of accepted licenses stays'
    Assert (Test-Path "$r\Models\$sha-model.onnx") 'model files stay'
}

try {
    $r = New-Root 'only-ours'; Add-Files "$r\Downloads" $ours; Invoke-Purge $r
    Assert (-not (Test-Path "$r\Downloads")) 'our downloads and their folder are gone'
    Assert-RecordKept $r

    $r = New-Root 'mixed'; Add-Files "$r\Downloads" ($ours + $notOurs)
    New-Item -ItemType Directory "$r\Downloads\$sha-dir" | Out-Null; Set-Content "$r\Downloads\$sha-dir\in.txt" 'x'
    Invoke-Purge $r
    foreach ($n in $ours) { Assert (-not (Test-Path -LiteralPath "$r\Downloads\$n")) "deleted: $n" }
    foreach ($n in $notOurs) { Assert (Test-Path -LiteralPath "$r\Downloads\$n") "kept: $n" }
    Assert (Test-Path "$r\Downloads\$sha-dir\in.txt") 'a folder is never entered'

    # Downloads, or the DisplayXR folder itself, is a junction to somebody's files.
    $victim = Join-Path $tmp 'victim'; New-Item -ItemType Directory "$victim\Downloads" | Out-Null
    Add-Files $victim $ours; Add-Files "$victim\Downloads" $ours
    $r = New-Root 'junction'; Remove-Item "$r\Downloads"
    New-Item -ItemType Junction -Path "$r\Downloads" -Target $victim | Out-Null; Invoke-Purge $r
    Assert (Test-Path -LiteralPath "$victim\$($ours[0])") 'a junction at Downloads is not followed'
    $j = Join-Path $tmp 'rootlink'; New-Item -ItemType Junction -Path $j -Target $victim | Out-Null; Invoke-Purge $j
    Assert (Test-Path -LiteralPath "$victim\Downloads\$($ours[0])") 'a junction at the DisplayXR folder is not followed'

    Invoke-Purge (Join-Path $tmp 'does-not-exist')
    'All checks passed.'
} finally {
    foreach ($l in 'junction\Downloads', 'rootlink') { $p = Join-Path $tmp $l; if (Test-Path $p) { [IO.Directory]::Delete($p) } }
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
