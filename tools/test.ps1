# Builds once, then runs each test file in its own process, several at a time.
# TestRegistry is off: parallel runs would fight over the registry key that Pester creates for it.
# -Name takes one or more names: -Name Catalog,Build
[CmdletBinding()]
param([string]$Name = '*')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
& (Join-Path $root 'build.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) "devkit-tests-$PID"
[void](New-Item -ItemType Directory -Force $work)
$maxParallel = [Math]::Max(2, [int]([Environment]::ProcessorCount / 2))
$runs = @()
$failed = 0
try {
    foreach ($file in $Name.Split(',') | ForEach-Object { Get-ChildItem (Join-Path $root 'tests') -Filter "$_.Tests.ps1" }) {
        while (@($runs | Where-Object { -not $_.Process.HasExited }).Count -ge $maxParallel) { Start-Sleep -Milliseconds 100 }
        $log = Join-Path $work "$($file.BaseName).log"
        $command = "`$ProgressPreference='SilentlyContinue'; Import-Module Pester -MinimumVersion 5.5.0 -MaximumVersion 5.99.99; " +
            "`$c = New-PesterConfiguration; `$c.Run.Path = '$($file.FullName.Replace("'", "''"))'; `$c.Run.PassThru = `$true; `$c.TestRegistry.Enabled = `$false; `$c.Output.Verbosity = 'Detailed'; `$c.Output.RenderMode = 'Plaintext'; `$r = Invoke-Pester -Configuration `$c; " +
            "if (`$r.Result -ne 'Passed' -or `$r.TotalCount -eq 0) { exit 1 }"
        $runner = Join-Path $work "$($file.BaseName).ps1"
        [IO.File]::WriteAllText($runner, $command, [Text.Encoding]::Unicode)
        $process = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$runner`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError "$log.err"
        [void]$process.Handle
        $runs += [pscustomobject]@{ Name = $file.BaseName; Process = $process; Log = $log }
    }
    if (-not $runs) { throw "No test files match '$Name'" }
    foreach ($run in $runs) {
        $run.Process.WaitForExit()
        $lines = Get-Content $run.Log
        if ($run.Process.ExitCode -ne 0) {
            $failed++
            $lines
            Get-Content "$($run.Log).err" | Select-Object -First 20
        }
        $summary = $lines | Where-Object { $_ -match 'Tests Passed:' } | Select-Object -Last 1
        Write-Output "$($run.Name): exit $($run.Process.ExitCode) $summary"
    }
}
finally {
    $runs | Where-Object { -not $_.Process.HasExited } | ForEach-Object { $_.Process.Kill() }
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output "Test files: $($runs.Count), failed: $failed"
if ($failed) { exit 1 }
