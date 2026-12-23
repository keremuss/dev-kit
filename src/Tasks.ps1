# Background work. Each *Task function runs in its own runspace and talks to the window only through $Queue.

function Test-DevKitOnline {
    # The host winget downloads its package list from. Any HTTP answer means the network works.
    try { [void](Invoke-DevKitHttp 'https://cdn.winget.microsoft.com/' -TimeoutSeconds 5); $true } catch { $false }
}

function Invoke-DevKitPrepareTask($Queue) {
    try {
        $path = Initialize-DevKitWinget { param($Message) $Queue.Enqueue(@{ Type = 'Setup'; Message = $Message }) }
        $Queue.Enqueue(@{ Type = 'Ready'; Path = $path })
    }
    catch { $Queue.Enqueue(@{ Type = 'SetupFailed' }) }
}

function Invoke-DevKitLoadTask($Queue, [string]$UserName, [object[]]$Catalog) {
    try { $Queue.Enqueue(@{ Type = 'Loaded'; List = Get-DevKitRemoteList $UserName $Catalog }) }
    catch { $Queue.Enqueue(@{ Type = 'ListFailed'; Error = $_.Exception.Message }) }
}

# $Created: the user says the repository exists. GitHub can show a new one some seconds late, so wait for it,
# then believe the user: sending them back to create it again would be a dead end.
function Invoke-DevKitSaveTask($Queue, [string]$UserName, [bool]$Created) {
    try {
        $state = Get-DevKitRemoteState $UserName
        for ($try = 1; $Created -and $state -eq 'NoRepo' -and $try -le 5; $try++) {
            Start-Sleep -Seconds 2
            $state = Get-DevKitRemoteState $UserName
        }
        if ($Created -and $state -eq 'NoRepo') { $state = 'NoFile' }
        $Queue.Enqueue(@{ Type = 'SaveState'; State = $state; UserName = $UserName })
    }
    catch { $Queue.Enqueue(@{ Type = 'ListFailed'; Error = $_.Exception.Message }) }
}

function Invoke-DevKitInstallTask($Queue, [object[]]$Apps, [string]$WingetPath, [string]$LogPath, [hashtable]$Control) {
    if (-not (Test-DevKitOnline)) { $Queue.Enqueue(@{ Type = 'Offline' }); return }
    Invoke-DevKitInstall -Apps $Apps -WingetPath $WingetPath -LogPath $LogPath -Control $Control -OnEvent {
        param($AppEvent) $Queue.Enqueue(@{ Type = 'App'; Event = $AppEvent })
    }
    $Queue.Enqueue(@{ Type = 'Finished' })
}

function Start-DevKitTask($Ui, [string]$Function, [hashtable]$Parameters = @{}) {
    $session = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    foreach ($item in Get-ChildItem Function:\*DevKit*) {
        $session.Commands.Add((New-Object Management.Automation.Runspaces.SessionStateFunctionEntry $item.Name, $item.Definition))
    }
    foreach ($item in Get-Variable DevKit*) {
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

function Clear-DevKitTasks($Ui) {
    foreach ($task in @($Ui.State.Tasks | Where-Object { $_.Handle.IsCompleted })) {
        $task.Shell.Runspace.Dispose()
        $task.Shell.Dispose()
        [void]$Ui.State.Tasks.Remove($task)
    }
}
