# Background work. Each *Task function runs in its own runspace and talks to the window only through $Queue.

function Test-DevKurOnline {
    # The host winget downloads its package list from. Any HTTP answer means the network works.
    try { [void](Invoke-DevKurHttp 'https://cdn.winget.microsoft.com/' -TimeoutSeconds 5); $true } catch { $false }
}

function Invoke-DevKurPrepareTask($Queue) {
    try {
        $path = Initialize-DevKurWinget { param($Message) $Queue.Enqueue(@{ Type = 'Setup'; Message = $Message }) }
        $Queue.Enqueue(@{ Type = 'Ready'; Path = $path })
    }
    catch { $Queue.Enqueue(@{ Type = 'SetupFailed' }) }
}

function Invoke-DevKurLoadTask($Queue, [string]$UserName, [object[]]$Catalog) {
    try { $Queue.Enqueue(@{ Type = 'Loaded'; List = Get-DevKurRemoteList $UserName $Catalog }) }
    catch { $Queue.Enqueue(@{ Type = 'ListFailed'; Error = $_.Exception.Message }) }
}

function Invoke-DevKurSaveTask($Queue, [string]$UserName) {
    try { $Queue.Enqueue(@{ Type = 'SaveState'; State = Get-DevKurRemoteState $UserName; UserName = $UserName }) }
    catch { $Queue.Enqueue(@{ Type = 'ListFailed'; Error = $_.Exception.Message }) }
}

function Invoke-DevKurInstallTask($Queue, [object[]]$Apps, [string]$WingetPath, [string]$LogPath, [hashtable]$Control) {
    if (-not (Test-DevKurOnline)) { $Queue.Enqueue(@{ Type = 'Offline' }); return }
    Invoke-DevKurInstall -Apps $Apps -WingetPath $WingetPath -LogPath $LogPath -Control $Control -OnEvent {
        param($AppEvent) $Queue.Enqueue(@{ Type = 'App'; Event = $AppEvent })
    }
    $Queue.Enqueue(@{ Type = 'Finished' })
}

function Start-DevKurTask($Ui, [string]$Function, [hashtable]$Parameters = @{}) {
    $session = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($item in Get-ChildItem Function:\*DevKur*) {
        $session.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry $item.Name, $item.Definition))
    }
    foreach ($item in Get-Variable DevKur*) {
        $session.Variables.Add((New-Object Management.Automation.Runspaces.SessionStateVariableEntry $item.Name, $item.Value, ''))
    }
    $space = [runspacefactory]::CreateRunspace($session)
    $space.Open()
    $shell = [powershell]::Create()
    $shell.Runspace = $space
    [void]$shell.AddScript({
            param($Function, $Queue, $Parameters)
            try { & $Function -Queue $Queue @Parameters }
            catch { $Queue.Enqueue(@{ Type = 'Crashed'; Error = "$_ $($_.ScriptStackTrace)" }) }
        }).AddArgument($Function).AddArgument($Ui.State.Queue).AddArgument($Parameters)
    $Ui.State.Tasks.Add([pscustomobject]@{ Shell = $shell; Handle = $shell.BeginInvoke() })
}

function Clear-DevKurTasks($Ui) {
    foreach ($task in @($Ui.State.Tasks | Where-Object { $_.Handle.IsCompleted })) {
        $task.Shell.Runspace.Dispose()
        $task.Shell.Dispose()
        [void]$Ui.State.Tasks.Remove($task)
    }
}
