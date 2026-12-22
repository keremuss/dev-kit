$DevKurFinalStatuses = @('Installed', 'AlreadyCurrent', 'NeedsReboot', 'Failed', 'Stopped')
$DevKurStoreUrl = 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' # App Installer

function Select-DevKurVisible([object[]]$Catalog, [string]$Query) {
    $text = $Query.Trim()
    $Catalog | Where-Object {
        $_.name.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $_.id.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0
    }
}

function Confirm-DevKur([string]$Text) {
    [Windows.MessageBox]::Show($Text, 'DevKur', 'YesNo', 'Question') -eq 'Yes'
}

function Show-DevKurMessage([string]$Text) { [void][Windows.MessageBox]::Show($Text, 'DevKur', 'OK', 'Information') }

# DevKur runs as administrator; explorer.exe hands the address to the normal desktop, so the browser does not.
function Open-DevKurUrl([string]$Url) { Start-Process explorer.exe -ArgumentList "`"$Url`"" }

function Set-DevKurClipboard([string]$Text) { [Windows.Clipboard]::SetText($Text) }

function Set-DevKurShown($Control, [bool]$Shown) { $Control.Visibility = if ($Shown) { 'Visible' } else { 'Collapsed' } }

function New-DevKurRow($App) {
    $status = New-Object Windows.Controls.TextBlock -Property @{ FontSize = 12; Margin = '24,0,0,0'; TextWrapping = 'Wrap' }
    $check = New-Object Windows.Controls.CheckBox -Property @{ Content = $App.name; Tag = $App.id; VerticalContentAlignment = 'Center'; Padding = '6,0,0,0' }
    [Windows.Automation.AutomationProperties]::SetName($check, $App.name)
    $check.Add_Click({ Invoke-DevKurAction $this 'Toggle' })
    $root = New-Object Windows.Controls.StackPanel -Property @{ Margin = '0,5,0,5' }
    [void]$root.Children.Add($check)
    [void]$root.Children.Add($status)
    @{ Root = $root; Check = $check; Status = $status; App = $App }
}

# Builds the window without showing it. Handlers find their state through Window.Tag.
function New-DevKurWindow([object[]]$Catalog) {
    $window = [Windows.Markup.XamlReader]::Parse($DevKurXaml)
    $ui = @{
        Window = $window; Catalog = $Catalog; Rows = @{}; Groups = @{}; Timer = $null
        State  = @{
            Selected = New-Object System.Collections.Generic.HashSet[string]
            Phase = 'Idle'; Results = @{}; RunIds = @()
            Control = [hashtable]::Synchronized(@{ StopRequested = $false })
            Queue = New-Object System.Collections.Concurrent.ConcurrentQueue[object]
            Tasks = New-Object System.Collections.Generic.List[object]
            WingetPath = ''; SetupFailed = $false; LogPath = ''; SaveUser = ''
        }
    }
    foreach ($name in 'TaglineText', 'UserNameLabel', 'UserNameBox', 'LoadButton', 'SearchLabel', 'SearchBox', 'EmptyText', 'CatalogPanel', 'CountText',
        'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton', 'StatusText', 'LicenseText') {
        $ui[$name] = $window.FindName($name)
    }
    $window.Tag = $ui

    $ui.TaglineText.Text = Get-DevKurText 'tagline'
    $ui.UserNameLabel.Text = Get-DevKurText 'userName'
    $ui.SearchLabel.Text = Get-DevKurText 'search'
    $ui.EmptyText.Text = Get-DevKurText 'noMatch'
    $ui.LicenseText.Text = Get-DevKurText 'license'
    $ui.LoadButton.Content = Get-DevKurText 'load'
    $ui.ClearButton.Content = Get-DevKurText 'clear'
    $ui.InstallButton.Content = Get-DevKurText 'install'
    $ui.RetryButton.Content = Get-DevKurText 'retry'
    $ui.LogButton.Content = Get-DevKurText 'log'
    [Windows.Automation.AutomationProperties]::SetName($ui.UserNameBox, $ui.UserNameLabel.Text)
    [Windows.Automation.AutomationProperties]::SetName($ui.SearchBox, $ui.SearchLabel.Text)

    foreach ($category in $DevKurCategories) {
        $group = New-Object Windows.Controls.StackPanel -Property @{ Width = 200; Margin = '0,0,12,16' }
        [void]$group.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = Get-DevKurText "category.$category"; FontWeight = 'SemiBold'; Margin = '0,0,0,6' }))
        foreach ($app in $Catalog | Where-Object category -EQ $category) {
            $row = New-DevKurRow $app
            $ui.Rows[$app.id] = $row
            [void]$group.Children.Add($row.Root)
        }
        $ui.Groups[$category] = $group
        [void]$ui.CatalogPanel.Children.Add($group)
    }

    $ui.LoadButton.Add_Click({ Invoke-DevKurAction $this 'Load' })
    $ui.ClearButton.Add_Click({ Invoke-DevKurAction $this 'Clear' })
    $ui.SaveButton.Add_Click({ Invoke-DevKurAction $this 'Save' })
    $ui.InstallButton.Add_Click({ Invoke-DevKurAction $this 'Install' })
    $ui.StopButton.Add_Click({ Invoke-DevKurAction $this 'Stop' })
    $ui.RetryButton.Add_Click({ Invoke-DevKurAction $this 'Retry' })
    $ui.LogButton.Add_Click({ Invoke-DevKurAction $this 'Log' })
    $ui.SearchBox.Add_TextChanged({ Invoke-DevKurAction $this 'Search' })
    $ui.UserNameBox.Add_TextChanged({ Invoke-DevKurAction $this 'UserName' })
    $ui.UserNameBox.Add_KeyDown({ if ($_.Key -eq 'Return') { Invoke-DevKurAction $this 'Load' } })
    $window.Add_Closing({ if (-not (Test-DevKurMayClose $this.Tag)) { $_.Cancel = $true } })

    Update-DevKurUi $ui
    $ui
}

function Update-DevKurUi([hashtable]$Ui) {
    $state = $Ui.State
    $idle = $state.Phase -in 'Idle', 'Done'
    $any = $state.Selected.Count -gt 0
    $failed = @($state.Results.Values | Where-Object Status -EQ 'Failed').Count -gt 0

    $Ui.CountText.Text = Get-DevKurText 'count' $state.Selected.Count
    $Ui.UserNameBox.IsEnabled = $idle
    $Ui.LoadButton.IsEnabled = $idle
    $Ui.ClearButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.Content = Get-DevKurText $(if ($state.SaveUser) { 'saveContinue' } else { 'save' })
    $Ui.InstallButton.IsEnabled = $idle -and $any -and [bool]$state.WingetPath
    $Ui.StopButton.IsEnabled = -not $state.Control.StopRequested
    $Ui.StopButton.Content = Get-DevKurText $(if ($state.Control.StopRequested) { 'stopping' } else { 'stop' })
    foreach ($name in 'LoadButton', 'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton') {
        [Windows.Automation.AutomationProperties]::SetName($Ui[$name], $Ui[$name].Content)
    }
    Set-DevKurShown $Ui.StopButton ($state.Phase -eq 'Installing')
    Set-DevKurShown $Ui.RetryButton ($idle -and ($state.SetupFailed -or $failed))
    Set-DevKurShown $Ui.LogButton ($state.LogPath -and ($state.Results.Count -gt 0 -or $state.SetupFailed))

    foreach ($id in $Ui.Rows.Keys) {
        $row = $Ui.Rows[$id]
        $row.Check.IsChecked = $state.Selected.Contains($id)
        $row.Check.IsEnabled = $idle
        $result = $state.Results[$id]
        $row.Status.Text = if (-not $result) { if ($row.App.note) { Get-DevKurText "note.$($row.App.note)" } else { '' } }
        elseif ($result.Reason) { Get-DevKurText "reason.$($result.Reason)" }
        else { Get-DevKurText "status.$($result.Status)" }
        $row.Status.Foreground = switch ($result.Status) {
            'Failed' { '#A3261B' }
            { $_ -in 'Installed', 'AlreadyCurrent' } { '#14663F' }
            default { '#4C5751' }
        }
        Set-DevKurShown $row.Status ([bool]$row.Status.Text)
    }
}

function Update-DevKurFilter([hashtable]$Ui) {
    $visible = @(Select-DevKurVisible $Ui.Catalog $Ui.SearchBox.Text)
    foreach ($row in $Ui.Rows.Values) { Set-DevKurShown $row.Root ($visible.id -contains $row.App.id) }
    foreach ($category in $DevKurCategories) { Set-DevKurShown $Ui.Groups[$category] ($visible.category -contains $category) }
    Set-DevKurShown $Ui.EmptyText ($visible.Count -eq 0)
}

function Start-DevKurInstall([hashtable]$Ui, [string[]]$Ids) {
    $state = $Ui.State
    $apps = @($Ui.Catalog | Where-Object { $Ids -contains $_.id })
    $state.RunIds = @($apps.id)
    $state.Results = @{}
    $state.Control.StopRequested = $false
    $state.Phase = 'Installing'
    $Ui.StatusText.Text = Get-DevKurText 'progress' 0, $apps.Count
    Start-DevKurTask $Ui 'Invoke-DevKurInstallTask' @{ Apps = $apps; WingetPath = $state.WingetPath; LogPath = $state.LogPath; Control = $state.Control }
}

function Start-DevKurPrepare([hashtable]$Ui) {
    $Ui.State.SetupFailed = $false
    $Ui.StatusText.Text = Get-DevKurText 'preparing'
    Start-DevKurTask $Ui 'Invoke-DevKurPrepareTask'
}

# Every button and box ends up here, so an error is always logged and shown, never lost.
function Invoke-DevKurAction($Source, [string]$Action) {
    $ui = [Windows.Window]::GetWindow($Source).Tag
    $state = $ui.State
    $idle = $state.Phase -in 'Idle', 'Done'
    try {
        switch ($Action) {
            'Toggle' { if ($Source.IsChecked) { [void]$state.Selected.Add($Source.Tag) } else { [void]$state.Selected.Remove($Source.Tag) } }
            'Search' { Update-DevKurFilter $ui; return }
            'UserName' { $state.SaveUser = '' }
            'Clear' { if ($idle) { $state.Selected.Clear() } }
            'Load' {
                if (-not $idle) { return }
                $state.Phase = 'Loading'
                $ui.StatusText.Text = Get-DevKurText 'loading'
                Start-DevKurTask $ui 'Invoke-DevKurLoadTask' @{ UserName = $ui.UserNameBox.Text; Catalog = $ui.Catalog }
            }
            'Save' {
                if (-not $idle -or $state.Selected.Count -eq 0) { return }
                $name = Resolve-DevKurUserName $ui.UserNameBox.Text
                if (-not $state.SaveUser -and -not (Confirm-DevKur (Get-DevKurText 'savePublic'))) { return }
                $state.Phase = 'Loading'
                $ui.StatusText.Text = Get-DevKurText 'saveChecking'
                Start-DevKurTask $ui 'Invoke-DevKurSaveTask' @{ UserName = $name }
            }
            'Install' { if ($idle -and $state.Selected.Count -and $state.WingetPath) { Start-DevKurInstall $ui @($state.Selected) } }
            'Stop' { $state.Control.StopRequested = $true }
            'Retry' {
                if (-not $idle) { return }
                if ($state.SetupFailed) { Start-DevKurPrepare $ui }
                else { Start-DevKurInstall $ui @($state.Results.Keys | Where-Object { $state.Results[$_].Status -eq 'Failed' }) }
            }
            'Log' { Start-Process notepad.exe -ArgumentList "`"$($state.LogPath)`"" }
        }
    }
    catch { Show-DevKurError $ui $_.Exception.Message }
    Update-DevKurUi $ui
}

# Known codes get their own text; anything else is logged in full and shown in plain words.
function Show-DevKurError([hashtable]$Ui, [string]$Message) {
    $code = if ($Message -cin 'InvalidUserName', 'InvalidList', 'ListNotFound', 'Network', 'WingetMissing', 'Clipboard') { $Message } else { 'Unexpected' }
    if ($Ui.State.LogPath) { Write-DevKurLog $Ui.State.LogPath $(if ($code -eq 'Unexpected') { 'ERROR' } else { 'WARN' }) $Message }
    $Ui.StatusText.Text = Get-DevKurText "error.$code"
}

function Open-DevKurSavePage([hashtable]$Ui, [string]$State, [string]$UserName) {
    $ids = @($Ui.Catalog | Where-Object { $Ui.State.Selected.Contains($_.id) } | ForEach-Object id)
    $json = ConvertTo-DevKurList $ids
    if ($State -eq 'HasFile') { try { Set-DevKurClipboard $json } catch { throw 'Clipboard' } }
    Open-DevKurUrl (Get-DevKurSaveUrl $UserName $State $json)
    $Ui.State.SaveUser = if ($State -eq 'NoRepo') { $UserName } else { '' }
    $Ui.StatusText.Text = Get-DevKurText "save$State"
}

function Complete-DevKurInstall([hashtable]$Ui) {
    $results = @($Ui.State.Results.Values)
    $failed = @($results | Where-Object Status -EQ 'Failed').Count
    $stopped = @($results | Where-Object Status -EQ 'Stopped').Count
    $text = Get-DevKurText 'summary' ($results.Count - $failed - $stopped), $failed, $stopped
    if (@($results | Where-Object Status -EQ 'NeedsReboot').Count) { $text += ' ' + (Get-DevKurText 'summaryReboot') }
    $Ui.StatusText.Text = $text
    $Ui.State.Phase = 'Done'
}

function Receive-DevKurEvent([hashtable]$Ui, $Message) {
    $state = $Ui.State
    switch ($Message.Type) {
        'Setup' {
            Write-DevKurLog $state.LogPath INFO $Message.Message
            $Ui.StatusText.Text = Get-DevKurText 'preparing.repair'
        }
        'Ready' {
            $state.WingetPath = $Message.Path
            if ($state.Phase -eq 'Idle') { $Ui.StatusText.Text = Get-DevKurText 'ready' }
        }
        'SetupFailed' {
            $state.SetupFailed = $true
            Show-DevKurError $Ui 'WingetMissing'
            if (Confirm-DevKur (Get-DevKurText 'wingetMissing')) { Open-DevKurUrl $DevKurStoreUrl }
        }
        'Loaded' {
            $state.Phase = 'Idle'
            $state.Selected.Clear()
            foreach ($id in $Message.List.Selected) { [void]$state.Selected.Add($id) }
            $Ui.StatusText.Text = if ($Message.List.Skipped.Count) { Get-DevKurText 'loadedSkipped' $state.Selected.Count, ($Message.List.Skipped -join ', ') }
            else { Get-DevKurText 'loaded' $state.Selected.Count }
        }
        'ListFailed' { $state.Phase = 'Idle'; Show-DevKurError $Ui $Message.Error }
        'SaveState' { $state.Phase = 'Idle'; Open-DevKurSavePage $Ui $Message.State $Message.UserName }
        'Offline' { $state.Phase = 'Idle'; $Ui.StatusText.Text = Get-DevKurText 'offline' }
        'App' {
            $state.Results[$Message.Event.AppId] = $Message.Event
            $done = @($state.Results.Values | Where-Object { $_.Status -in $DevKurFinalStatuses }).Count
            $Ui.StatusText.Text = Get-DevKurText 'progress' $done, $state.RunIds.Count
        }
        'Finished' { Complete-DevKurInstall $Ui }
        'Crashed' { $state.Phase = 'Idle'; Show-DevKurError $Ui "Background task crashed: $($Message.Error)" }
    }
}

function Receive-DevKurEvents([hashtable]$Ui) {
    $message = $null
    $changed = $false
    while ($Ui.State.Queue.TryDequeue([ref]$message)) {
        $changed = $true
        try { Receive-DevKurEvent $Ui $message } catch { Show-DevKurError $Ui $_.Exception.Message }
    }
    if ($changed) { Update-DevKurUi $Ui }
    Clear-DevKurTasks $Ui
}

function Start-DevKurTimer([hashtable]$Ui) {
    $Ui.Timer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(100); Tag = $Ui }
    $Ui.Timer.Add_Tick({ Receive-DevKurEvents $this.Tag })
    $Ui.Timer.Start()
}

function Stop-DevKurUi([hashtable]$Ui) {
    if ($Ui.Timer) { $Ui.Timer.Stop() }
    Clear-DevKurTasks $Ui
}

function Test-DevKurMayClose([hashtable]$Ui) {
    if ($Ui.State.Phase -ne 'Installing') { return $true }
    if (-not (Confirm-DevKur (Get-DevKurText 'closeWhileInstalling'))) { return $false }
    $Ui.State.Control.StopRequested = $true
    $true
}
