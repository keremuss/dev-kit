function Start-DevKit {
    Add-Type -AssemblyName PresentationFramework
    if (-not (Test-DevKitSupported ([Environment]::OSVersion.Version))) { Show-DevKitMessage (Get-DevKitText 'unsupported'); return }
    if (-not (Test-DevKitElevated)) {
        try { Start-DevKitElevated $PSCommandPath }
        catch { Write-Verbose "Elevation failed: $_"; Show-DevKitMessage (Get-DevKitText 'uacDenied') }
        return
    }

    $mutex = Enter-DevKitSingleInstance
    if (-not $mutex) { Show-DevKitMessage (Get-DevKitText 'alreadyRunning'); return }
    $log = $null
    try {
        $origin = Get-Variable DevKitOriginSid -ValueOnly -ErrorAction SilentlyContinue
        if ((Test-DevKitAccountChanged $origin) -and -not (Confirm-DevKit (Get-DevKitText 'accountChanged'))) { return }
        $log = New-DevKitLog (Join-Path $env:LOCALAPPDATA 'DevKit\logs')
        Write-DevKitLog $log INFO 'started' @{ windows = [string][Environment]::OSVersion.Version; powershell = [string]$PSVersionTable.PSVersion }
        $ui = New-DevKitWindow (Get-DevKitCatalog)
        $ui.State.LogPath = $log
        Start-DevKitTimer $ui
        Start-DevKitPrepare $ui
        [void]$ui.Window.ShowDialog()
        Stop-DevKitUi $ui
        Write-DevKitLog $log INFO 'closed'
    }
    catch {
        if ($log) { Write-DevKitLog $log ERROR "$_" @{ stack = $_.ScriptStackTrace } }
        Show-DevKitMessage (Get-DevKitText 'error.Unexpected')
    }
    finally {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}

if (-not $env:DEVKIT_NO_START) { Start-DevKit }
