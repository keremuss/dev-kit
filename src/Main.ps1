function Start-DevKur {
    Add-Type -AssemblyName PresentationFramework
    if (-not (Test-DevKurSupported ([Environment]::OSVersion.Version))) { Show-DevKurMessage (Get-DevKurText 'unsupported'); return }
    if (-not (Test-DevKurElevated)) {
        try { Start-DevKurElevated $PSCommandPath }
        catch { Write-Verbose "Elevation failed: $_"; Show-DevKurMessage (Get-DevKurText 'uacDenied') }
        return
    }

    $mutex = Enter-DevKurSingleInstance
    if (-not $mutex) { Show-DevKurMessage (Get-DevKurText 'alreadyRunning'); return }
    $log = $null
    try {
        $origin = Get-Variable DevKurOriginSid -ValueOnly -ErrorAction SilentlyContinue
        if ((Test-DevKurAccountChanged $origin) -and -not (Confirm-DevKur (Get-DevKurText 'accountChanged'))) { return }
        $log = New-DevKurLog (Join-Path $env:LOCALAPPDATA 'DevKur\logs')
        Write-DevKurLog $log INFO 'started' @{ windows = [string][Environment]::OSVersion.Version; powershell = [string]$PSVersionTable.PSVersion }
        $ui = New-DevKurWindow (Get-DevKurCatalog)
        $ui.State.LogPath = $log
        Start-DevKurTimer $ui
        Start-DevKurPrepare $ui
        [void]$ui.Window.ShowDialog()
        Stop-DevKurUi $ui
        Write-DevKurLog $log INFO 'closed'
    }
    catch {
        if ($log) { Write-DevKurLog $log ERROR "$_" @{ stack = $_.ScriptStackTrace } }
        Show-DevKurMessage (Get-DevKurText 'error.Unexpected')
    }
    finally {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}

if (-not $env:DEVKUR_NO_START) { Start-DevKur }
