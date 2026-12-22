# Source: winget-cli doc/windows/package-manager/winget/returnCodes.md
$DevKurExitCodes = @(
    @{ Status = 'Installed'; Reason = ''; Retry = $false; Codes = @(0) }
    @{ Status = 'AlreadyCurrent'; Reason = ''; Retry = $false; Codes = 0x8A15002B, 0x8A15004F, 0x8A150061, 0x8A15010D, 0x8A15010E }
    @{ Status = 'NeedsReboot'; Reason = ''; Retry = $false; Codes = 0x8A150109, 0x8A15010B }
    @{ Status = 'Failed'; Reason = 'Download'; Retry = $true; Codes = 0x8A150008, 0x8A15002E, 0x8A150040, 0x8A150045, 0x8A15004B, 0x8A15006D }
    @{ Status = 'Failed'; Reason = 'Network'; Retry = $true; Codes = @(0x8A150107) }
    @{ Status = 'Failed'; Reason = 'Busy'; Retry = $true; Codes = @(0x8A150102) }
    @{ Status = 'Failed'; Reason = 'RebootFirst'; Retry = $false; Codes = @(0x8A15010A) }
    @{ Status = 'Failed'; Reason = 'InUse'; Retry = $false; Codes = 0x8A150101, 0x8A150103, 0x8A150111 }
    @{ Status = 'Failed'; Reason = 'DiskFull'; Retry = $false; Codes = @(0x8A150105) }
    @{ Status = 'Failed'; Reason = 'Security'; Retry = $false; Codes = 0x8A150011, 0x8A15002D, 0x8A150060 }
    @{ Status = 'Failed'; Reason = 'NotFound'; Retry = $false; Codes = @(0x8A150014) }
    @{ Status = 'Failed'; Reason = 'Policy'; Retry = $false; Codes = 0x8A15003A, 0x8A15010F }
    @{ Status = 'Failed'; Reason = 'Cancelled'; Retry = $false; Codes = @(0x8A15010C) }
)

function Resolve-DevKurExitCode([int]$Code) {
    $row = $DevKurExitCodes | Where-Object { $_.Codes -contains $Code } | Select-Object -First 1
    if (-not $row) { $row = @{ Status = 'Failed'; Reason = 'Unknown'; Retry = $false } }
    [pscustomobject]@{ Status = $row.Status; Reason = $row.Reason; Retry = $row.Retry }
}

function Read-DevKurOutputTail([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    $text = [regex]::Replace([IO.File]::ReadAllText($Path), '[^\S\n]*[\r\n]+\s*', "`n").Trim()
    $text.Substring([Math]::Max(0, $text.Length - 4096))
}

# Runs winget once and returns its exit code. Never kills a running installer.
function Invoke-DevKurWinget {
    [CmdletBinding()]
    param([string]$WingetPath, [string]$WingetId, [string]$LogPath, [int]$SlowAfterSeconds, [scriptblock]$OnSlow)

    $arguments = "install --id $WingetId --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity"
    $out = "$LogPath.out"
    $err = "$LogPath.err"
    try {
        $process = Start-Process -FilePath $WingetPath -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -ErrorAction Stop
        [void]$process.Handle # Windows PowerShell loses ExitCode unless the handle is opened early.
        if (-not $process.WaitForExit($SlowAfterSeconds * 1000)) {
            & $OnSlow
            $process.WaitForExit()
        }
        [pscustomobject]@{ Code = $process.ExitCode; Output = "$(Read-DevKurOutputTail $out)`n$(Read-DevKurOutputTail $err)".Trim() }
    }
    finally { Remove-Item -LiteralPath $out, $err -Force -ErrorAction SilentlyContinue }
}

function Wait-DevKurDelay([int]$Seconds, [hashtable]$Control) {
    if ($Seconds -le 0) { return }
    $until = [DateTime]::UtcNow.AddSeconds($Seconds + (Get-Random -Minimum 0.0 -Maximum 2.0))
    while ([DateTime]::UtcNow -lt $until -and -not $Control.StopRequested) { Start-Sleep -Milliseconds 200 }
}

# Installs one app after another. Results arrive only through OnEvent.
function Invoke-DevKurInstall {
    [CmdletBinding()]
    param(
        [object[]]$Apps, [string]$WingetPath, [string]$LogPath, [hashtable]$Control, [scriptblock]$OnEvent,
        [int[]]$RetryDelays = @(5, 15), [int]$SlowAfterSeconds = 1800
    )

    $report = { param($App, $Status, $Reason) [void](& $OnEvent ([pscustomobject]@{ AppId = $App.id; Status = $Status; Reason = $Reason })) }
    foreach ($app in $Apps) { & $report $app 'Waiting' '' }

    foreach ($app in $Apps) {
        if ($Control.StopRequested) {
            Write-DevKurLog $LogPath INFO 'not started: stopped by user' @{ app = $app.id }
            & $report $app 'Stopped' ''
            continue
        }
        & $report $app 'Installing' ''
        for ($attempt = 1; ; $attempt++) {
            $clock = [Diagnostics.Stopwatch]::StartNew()
            try {
                $run = Invoke-DevKurWinget $WingetPath $app.wingetId $LogPath $SlowAfterSeconds { & $report $app 'Slow' '' }
                $result = Resolve-DevKurExitCode $run.Code
                $level = if ($result.Status -ne 'Failed') { 'INFO' } elseif ($result.Retry) { 'WARN' } else { 'ERROR' }
                Write-DevKurLog $LogPath $level 'winget finished' @{
                    app = $app.id; attempt = $attempt; code = '0x{0:X8}' -f $run.Code; status = $result.Status; reason = $result.Reason
                    seconds = [int]$clock.Elapsed.TotalSeconds; output = $run.Output
                }
            }
            catch {
                $result = [pscustomobject]@{ Status = 'Failed'; Reason = 'Unknown'; Retry = $false }
                Write-DevKurLog $LogPath ERROR 'winget could not run' @{ app = $app.id; attempt = $attempt; error = $_.Exception.Message }
            }
            if (-not $result.Retry -or $attempt -gt $RetryDelays.Count -or $Control.StopRequested) { break }
            Wait-DevKurDelay $RetryDelays[$attempt - 1] $Control
            if ($Control.StopRequested) { break }
        }
        & $report $app $result.Status $result.Reason
    }
}
