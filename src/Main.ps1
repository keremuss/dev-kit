function Start-DevKit {
    Add-Type -AssemblyName PresentationFramework
    if (-not (Test-DevKitSupported ([Environment]::OSVersion.Version))) { Show-DevKitMessage (Get-DevKitText 'unsupported'); return }
    $origin = Get-Variable DevKitOriginSid -ValueOnly -ErrorAction SilentlyContinue
    if (-not (Test-DevKitElevated)) {
        # Already restarted once and still no permission (UAC turned off): asking again would loop forever.
        if ($origin) { Show-DevKitMessage (Get-DevKitText 'uacDenied'); return }
        try { Start-DevKitElevated $PSCommandPath }
        catch { Write-Verbose "Elevation failed: $_"; Show-DevKitMessage (Get-DevKitText 'uacDenied') }
        return
    }

    $mutex = Enter-DevKitSingleInstance
    if (-not $mutex) {
        if (-not (Send-DevKitShowSignal)) { Show-DevKitMessage (Get-DevKitText 'alreadyRunning') }
        return
    }
    $log = $null
    $signal = $null
    try {
        if ((Test-DevKitAccountChanged $origin) -and -not (Confirm-DevKit (Get-DevKitText 'accountChanged'))) { return }
        $log = New-DevKitLog (Join-Path $env:LOCALAPPDATA 'DevKit\logs')
        Write-DevKitLog $log INFO 'started' @{ version = $DevKitVersion; windows = [string][Environment]::OSVersion.Version; powershell = [string]$PSVersionTable.PSVersion }
        $ui = New-DevKitWindow (Get-DevKitCatalog)
        $ui.State.LogPath = $log
        $signal = New-DevKitShowSignal
        $ui.ShowSignal = $signal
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
        if ($signal) { $signal.Dispose() }
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}

if (-not $env:DEVKIT_NO_START) { Start-DevKit }
