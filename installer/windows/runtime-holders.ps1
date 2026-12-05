# runtime-holders.ps1 -- which programs hold the installed DisplayXRClient.dll,
# and (with -Close) close them.
#
# Called by the bundle's RuntimeHolderPreflight (DisplayXRBundleInstaller.nsi)
# before the install chain starts. A program that has the runtime DLL loaded
# blocks the runtime update; the preflight names it, and since installer#127 it
# also offers to close it instead of leaving the user to go and find it.
#
# Must run under 64-bit PowerShell: a 32-bit one cannot read a 64-bit process's
# module list and would find nothing, silently. The caller picks Sysnative.
#
# Left out on purpose (the chain handles them itself, see the preflight's
# comment): the service, the shell, the service's two satellites, and browsers'
# WebXR utility processes (XRDeviceService).
#
# A holder is reported and closed by its ROOT: the topmost ancestor running the
# same executable. For a browser the process that maps the DLL is a child (the
# GPU process); killing only that one makes the browser respawn it, and it owns
# no window to close. The root is the process the user knows.
#
# In:  -Dll <full path to the installed DisplayXRClient.dll>
#      -Close   ask each root to close its windows, wait up to -WaitSec, then
#               end what is left by PID tree. Never by image name: "chrome.exe"
#               is also the user's own Chrome.
# Out: one line per root, "  - <product name> (<exe>, PID <n>)"; nothing when
#      the DLL is free. With -Close the lines are the roots still holding it
#      afterwards. Exit 0 either way: this probe must never be the reason an
#      install breaks.

param(
    [Parameter(Mandatory = $true)][string]$Dll,
    [switch]$Close,
    [int]$WaitSec = 8
)

$ErrorActionPreference = 'SilentlyContinue'

function Get-HolderRoots {
    $info = @{}
    Get-CimInstance Win32_Process | ForEach-Object { $info[[int]$_.ProcessId] = $_ }

    $roots = @{}
    Get-Process | Where-Object {
        $_.Id -ne $PID -and
        $_.Name -notmatch '^displayxr-(service|shell|conversion-host|tracking-host)$' -and
        -not ([string]$info[$_.Id].CommandLine).Contains('XRDeviceService') -and
        ($_.Modules | Where-Object { $_.FileName -eq $Dll })
    } | ForEach-Object {
        $id  = $_.Id
        $exe = [string]$info[$id].ExecutablePath
        # Walk up while the parent runs the same executable. Bounded, and the
        # parent must be older than the child: a parent PID can be reused by an
        # unrelated process after the real parent exits.
        for ($i = 0; $i -lt 32 -and $exe; $i++) {
            $parent = $info[[int]$info[$id].ParentProcessId]
            if (-not $parent) { break }
            if ([string]$parent.ExecutablePath -ne $exe) { break }
            if ($parent.CreationDate -gt $info[$id].CreationDate) { break }
            $id = [int]$parent.ProcessId
        }
        $roots[$id] = $exe
    }

    foreach ($id in ($roots.Keys | Sort-Object)) {
        $p = Get-Process -Id $id
        if (-not $p) { continue }
        $label = ''
        if ($roots[$id]) { $label = [string](Get-Item -LiteralPath $roots[$id]).VersionInfo.FileDescription }
        if (-not $label) { $label = $p.Name }
        [pscustomobject]@{ Id = $id; Process = $p; Line = "  - $label ($($p.Name), PID $id)" }
    }
}

if ($Close) {
    $targets = @(Get-HolderRoots)
    if ($targets.Count -gt 0) {
        # Ask politely first, so a program can save state and exit cleanly.
        # CloseMainWindow closes ONE window; repeat until the process is gone
        # or the time is up (a browser with several windows needs several).
        $deadline = (Get-Date).AddSeconds($WaitSec)
        do {
            $alive = 0
            foreach ($t in $targets) {
                $t.Process.Refresh()
                if ($t.Process.HasExited) { continue }
                $alive++
                if ($t.Process.MainWindowHandle -ne [IntPtr]::Zero) { [void]$t.Process.CloseMainWindow() }
            }
            if ($alive -gt 0) { Start-Sleep -Milliseconds 500 }
        } while ($alive -gt 0 -and (Get-Date) -lt $deadline)

        foreach ($t in $targets) {
            $t.Process.Refresh()
            if (-not $t.Process.HasExited) {
                & "$env:SystemRoot\System32\taskkill.exe" /PID $t.Id /T /F 2>&1 | Out-Null
            }
        }
        Start-Sleep -Milliseconds 1000   # let the ended processes release the DLL
    }
}

Get-HolderRoots | ForEach-Object { $_.Line }
exit 0
