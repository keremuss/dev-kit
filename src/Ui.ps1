$DevKitFinalStatuses = @('Installed', 'AlreadyCurrent', 'NeedsReboot', 'Failed', 'Stopped')
$DevKitStoreUrl = 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' # App Installer

function Select-DevKitVisible([object[]]$Catalog, [string]$Query) {
    $text = $Query.Trim()
    $Catalog | Where-Object {
        $_.name.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $_.id.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0
    }
}

function Confirm-DevKit([string]$Text) {
    [Windows.MessageBox]::Show($Text, 'DevKit', 'YesNo', 'Question') -eq 'Yes'
}

function Show-DevKitMessage([string]$Text) { [void][Windows.MessageBox]::Show($Text, 'DevKit', 'OK', 'Information') }

# DevKit runs as administrator; explorer.exe hands the address to the normal desktop, so the browser does not.
# It cuts addresses at about 260 characters, so a long one travels inside a shortcut file.
function Open-DevKitUrl([string]$Url) {
    $target = $Url
    if ($Url.Length -gt 200) {
        $target = Join-Path $env:TEMP 'DevKit-page.url'
        [IO.File]::WriteAllLines($target, [string[]]('[InternetShortcut]', "URL=$Url"), [Text.Encoding]::ASCII)
    }
    Start-Process explorer.exe -ArgumentList "`"$target`""
}

function Set-DevKitClipboard([string]$Text) { [Windows.Clipboard]::SetText($Text) }

function Set-DevKitShown($Control, [bool]$Shown) { $Control.Visibility = if ($Shown) { 'Visible' } else { 'Collapsed' } }

function New-DevKitRow($App) {
    $status = New-Object Windows.Controls.TextBlock -Property @{ FontSize = 12; Margin = '24,0,0,0'; TextWrapping = 'Wrap' }
    $check = New-Object Windows.Controls.CheckBox -Property @{ Content = $App.name; Tag = $App.id; VerticalContentAlignment = 'Center'; Padding = '6,0,0,0' }
    [Windows.Automation.AutomationProperties]::SetName($check, $App.name)
    $check.Add_Click({ Invoke-DevKitAction $this 'Toggle' })
    $root = New-Object Windows.Controls.StackPanel -Property @{ Margin = '0,5,0,5' }
    [void]$root.Children.Add($check)
    [void]$root.Children.Add($status)
    @{ Root = $root; Check = $check; Status = $status; App = $App }
}

# Builds the window without showing it. Handlers find their state through Window.Tag.
function New-DevKitWindow([object[]]$Catalog) {
    $window = [Windows.Markup.XamlReader]::Parse($DevKitXaml)
    $ui = @{
        Window = $window; Catalog = $Catalog; Rows = @{}; Groups = @{}; Timer = $null; ShowSignal = $null
        State  = @{
            Selected = New-Object System.Collections.Generic.HashSet[string]
            Phase = 'Idle'; Results = @{}; RunIds = @()
            Control = [hashtable]::Synchronized(@{ StopRequested = $false })
            Queue = New-Object System.Collections.Concurrent.ConcurrentQueue[object]
            Tasks = New-Object System.Collections.Generic.List[object]
            WingetPath = ''; SetupFailed = $false; LogPath = ''; SaveUser = ''
        }
    }
    foreach ($name in 'TaglineText', 'UserNameLabel', 'UserNameBox', 'UserNameHint', 'LoadButton', 'SearchLabel', 'SearchBox', 'EmptyText', 'CatalogPanel', 'CountText',
        'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton', 'StatusText', 'LicenseText') {
        $ui[$name] = $window.FindName($name)
    }
    $window.Tag = $ui

    $ui.TaglineText.Text = Get-DevKitText 'tagline'
    $ui.UserNameLabel.Text = Get-DevKitText 'userName'
    $ui.UserNameHint.Text = Get-DevKitText 'userNameHint'
    $ui.SearchLabel.Text = Get-DevKitText 'search'
    $ui.EmptyText.Text = Get-DevKitText 'noMatch'
    $ui.LicenseText.Text = Get-DevKitText 'license'
    $ui.LoadButton.Content = Get-DevKitText 'load'
    $ui.ClearButton.Content = Get-DevKitText 'clear'
    $ui.InstallButton.Content = Get-DevKitText 'install'
    $ui.RetryButton.Content = Get-DevKitText 'retry'
    $ui.LogButton.Content = Get-DevKitText 'log'
    [Windows.Automation.AutomationProperties]::SetName($ui.UserNameBox, $ui.UserNameLabel.Text)
    [Windows.Automation.AutomationProperties]::SetHelpText($ui.UserNameBox, $ui.UserNameHint.Text)
    [Windows.Automation.AutomationProperties]::SetName($ui.SearchBox, $ui.SearchLabel.Text)

    foreach ($category in $DevKitCategories) {
        $group = New-Object Windows.Controls.StackPanel -Property @{ Width = 200; Margin = '0,0,12,16' }
        [void]$group.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = Get-DevKitText "category.$category"; FontWeight = 'SemiBold'; Margin = '0,0,0,6' }))
        foreach ($app in $Catalog | Where-Object category -EQ $category) {
            $row = New-DevKitRow $app
            $ui.Rows[$app.id] = $row
            [void]$group.Children.Add($row.Root)
        }
        $ui.Groups[$category] = $group
        [void]$ui.CatalogPanel.Children.Add($group)
    }

    $ui.LoadButton.Add_Click({ Invoke-DevKitAction $this 'Load' })
    $ui.ClearButton.Add_Click({ Invoke-DevKitAction $this 'Clear' })
    $ui.SaveButton.Add_Click({ Invoke-DevKitAction $this 'Save' })
    $ui.InstallButton.Add_Click({ Invoke-DevKitAction $this 'Install' })
    $ui.StopButton.Add_Click({ Invoke-DevKitAction $this 'Stop' })
    $ui.RetryButton.Add_Click({ Invoke-DevKitAction $this 'Retry' })
    $ui.LogButton.Add_Click({ Invoke-DevKitAction $this 'Log' })
    $ui.SearchBox.Add_TextChanged({ Invoke-DevKitAction $this 'Search' })
    $ui.UserNameBox.Add_TextChanged({ Invoke-DevKitAction $this 'UserName' })
    $ui.UserNameBox.Add_KeyDown({ if ($_.Key -eq 'Return') { Invoke-DevKitAction $this 'Load' } })
    $window.Add_ContentRendered({ Show-DevKitInFront $this.Tag })
    $window.Add_Closing({ if (-not (Test-DevKitMayClose $this.Tag)) { $_.Cancel = $true } })

    Update-DevKitUi $ui
    $ui
}

function Get-DevKitRowText($App, $Result) {
    $note = if ($App.note) { Get-DevKitText "note.$($App.note)" } else { '' }
    if (-not $Result) { return $note }
    if ($Result.Reason) { return Get-DevKitText "reason.$($Result.Reason)" }
    $text = Get-DevKitText "status.$($Result.Status)"
    # A fresh install still needs its note; a pending restart already says so itself.
    $repeats = $App.note -eq 'reboot' -and $Result.Status -eq 'NeedsReboot'
    if ($note -and -not $repeats -and $Result.Status -in 'Installed', 'NeedsReboot') { "$text. $note" } else { $text }
}

# Other people's lists can hold hundreds of unknown names; the full text would push the buttons away.
function Format-DevKitSkipped([string[]]$Names) {
    $text = ($Names | Select-Object -First 5) -join ', '
    if ($Names.Count -gt 5) { $text += " (+$($Names.Count - 5))" }
    $text
}

function Update-DevKitUi([hashtable]$Ui) {
    $state = $Ui.State
    $idle = $state.Phase -in 'Idle', 'Done'
    $any = $state.Selected.Count -gt 0
    $failed = @($state.Results.Values | Where-Object Status -EQ 'Failed').Count -gt 0

    $Ui.CountText.Text = Get-DevKitText 'count' $state.Selected.Count
    $Ui.UserNameBox.IsEnabled = $idle
    $Ui.LoadButton.IsEnabled = $idle
    $Ui.ClearButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.Content = Get-DevKitText $(if ($state.SaveUser) { 'saveContinue' } else { 'save' })
    $Ui.InstallButton.IsEnabled = $idle -and $any -and [bool]$state.WingetPath
    $Ui.StopButton.IsEnabled = -not $state.Control.StopRequested
    $Ui.StopButton.Content = Get-DevKitText $(if ($state.Control.StopRequested) { 'stopping' } else { 'stop' })
    foreach ($name in 'LoadButton', 'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton') {
        [Windows.Automation.AutomationProperties]::SetName($Ui[$name], $Ui[$name].Content)
    }
    Set-DevKitShown $Ui.StopButton ($state.Phase -eq 'Installing')
    Set-DevKitShown $Ui.RetryButton ($idle -and ($state.SetupFailed -or $failed))
    Set-DevKitShown $Ui.LogButton ($state.LogPath -and ($state.Results.Count -gt 0 -or $state.SetupFailed))

    foreach ($id in $Ui.Rows.Keys) {
        $row = $Ui.Rows[$id]
        $row.Check.IsChecked = $state.Selected.Contains($id)
        $row.Check.IsEnabled = $idle
        $result = $state.Results[$id]
        $row.Status.Text = Get-DevKitRowText $row.App $result
        $row.Status.Foreground = switch ($result.Status) {
            'Failed' { '#A3261B' }
            { $_ -in 'Installed', 'AlreadyCurrent' } { '#14663F' }
            default { '#4C5751' }
        }
        Set-DevKitShown $row.Status ([bool]$row.Status.Text)
    }
}

function Update-DevKitFilter([hashtable]$Ui) {
    $visible = @(Select-DevKitVisible $Ui.Catalog $Ui.SearchBox.Text)
    foreach ($row in $Ui.Rows.Values) { Set-DevKitShown $row.Root ($visible.id -contains $row.App.id) }
    foreach ($category in $DevKitCategories) { Set-DevKitShown $Ui.Groups[$category] ($visible.category -contains $category) }
    Set-DevKitShown $Ui.EmptyText ($visible.Count -eq 0)
}

function Start-DevKitInstall([hashtable]$Ui, [string[]]$Ids) {
    $state = $Ui.State
    $apps = @($Ui.Catalog | Where-Object { $Ids -contains $_.id })
    $state.RunIds = @($apps.id)
    $state.Results = @{}
    $state.Control.StopRequested = $false
    $state.Phase = 'Installing'
    $Ui.StatusText.Text = Get-DevKitText 'progress' 0, $apps.Count
    Start-DevKitTask $Ui 'Invoke-DevKitInstallTask' @{ Apps = $apps; WingetPath = $state.WingetPath; LogPath = $state.LogPath; Control = $state.Control }
}

function Start-DevKitPrepare([hashtable]$Ui) {
    $Ui.State.SetupFailed = $false
    $Ui.StatusText.Text = Get-DevKitText 'preparing'
    Start-DevKitTask $Ui 'Invoke-DevKitPrepareTask'
}

# Every button and box ends up here, so an error is always logged and shown, never lost.
function Invoke-DevKitAction($Source, [string]$Action) {
    $ui = [Windows.Window]::GetWindow($Source).Tag
    $state = $ui.State
    $idle = $state.Phase -in 'Idle', 'Done'
    try {
        switch ($Action) {
            'Toggle' { if ($Source.IsChecked) { [void]$state.Selected.Add($Source.Tag) } else { [void]$state.Selected.Remove($Source.Tag) } }
            'Search' { Update-DevKitFilter $ui; return }
            'UserName' { $state.SaveUser = '' }
            'Clear' { if ($idle) { $state.Selected.Clear() } }
            'Load' {
                if (-not $idle) { return }
                $state.Phase = 'Loading'
                $ui.StatusText.Text = Get-DevKitText 'loading'
                Start-DevKitTask $ui 'Invoke-DevKitLoadTask' @{ UserName = $ui.UserNameBox.Text; Catalog = $ui.Catalog }
            }
            'Save' {
                if (-not $idle -or $state.Selected.Count -eq 0) { return }
                $name = Resolve-DevKitUserName $ui.UserNameBox.Text
                if (-not $state.SaveUser -and -not (Confirm-DevKit (Get-DevKitText 'savePublic'))) { return }
                $state.Phase = 'Loading'
                $ui.StatusText.Text = Get-DevKitText 'saveChecking'
                Start-DevKitTask $ui 'Invoke-DevKitSaveTask' @{ UserName = $name; Created = [bool]$state.SaveUser }
            }
            'Install' { if ($idle -and $state.Selected.Count -and $state.WingetPath) { Start-DevKitInstall $ui @($state.Selected) } }
            'Stop' { $state.Control.StopRequested = $true }
            'Retry' {
                if (-not $idle) { return }
                if ($state.SetupFailed) { Start-DevKitPrepare $ui }
                else { Start-DevKitInstall $ui @($state.Results.Keys | Where-Object { $state.Results[$_].Status -eq 'Failed' }) }
            }
            'Log' { Start-Process notepad.exe -ArgumentList "`"$($state.LogPath)`"" }
        }
    }
    catch { Show-DevKitError $ui $_.Exception.Message }
    Update-DevKitUi $ui
}

# Known codes get their own text; anything else is logged in full and shown in plain words.
function Show-DevKitError([hashtable]$Ui, [string]$Message) {
    $code = if ($Message -cin 'InvalidUserName', 'InvalidList', 'ListNotFound', 'Network', 'WingetMissing', 'Clipboard') { $Message } else { 'Unexpected' }
    if ($Ui.State.LogPath) { Write-DevKitLog $Ui.State.LogPath $(if ($code -eq 'Unexpected') { 'ERROR' } else { 'WARN' }) $Message }
    $Ui.StatusText.Text = Get-DevKitText "error.$code"
}

function Open-DevKitSavePage([hashtable]$Ui, [string]$State, [string]$UserName) {
    $ids = @($Ui.Catalog | Where-Object { $Ui.State.Selected.Contains($_.id) } | ForEach-Object id)
    $json = ConvertTo-DevKitList $ids
    if ($State -eq 'HasFile') { try { Set-DevKitClipboard $json } catch { throw 'Clipboard' } }
    Open-DevKitUrl (Get-DevKitSaveUrl $UserName $State $json)
    $Ui.State.SaveUser = if ($State -eq 'NoRepo') { $UserName } else { '' }
    $Ui.StatusText.Text = Get-DevKitText "save$State"
}

function Complete-DevKitInstall([hashtable]$Ui) {
    $results = @($Ui.State.Results.Values)
    $failed = @($results | Where-Object Status -EQ 'Failed').Count
    $stopped = @($results | Where-Object Status -EQ 'Stopped').Count
    $text = Get-DevKitText 'summary' ($results.Count - $failed - $stopped), $failed, $stopped
    if (@($results | Where-Object Status -EQ 'NeedsReboot').Count) { $text += ' ' + (Get-DevKitText 'summaryReboot') }
    $Ui.StatusText.Text = $text
    $Ui.State.Phase = 'Done'
}

function Receive-DevKitEvent([hashtable]$Ui, $Message) {
    $state = $Ui.State
    switch ($Message.Type) {
        'Setup' {
            Write-DevKitLog $state.LogPath INFO $Message.Message
            $Ui.StatusText.Text = Get-DevKitText 'preparing.repair'
        }
        'Ready' {
            $state.WingetPath = $Message.Path
            if ($state.Phase -eq 'Idle') { $Ui.StatusText.Text = Get-DevKitText 'ready' }
        }
        'SetupFailed' {
            $state.SetupFailed = $true
            Show-DevKitError $Ui 'WingetMissing'
            if (Confirm-DevKit (Get-DevKitText 'wingetMissing')) { Open-DevKitUrl $DevKitStoreUrl }
        }
        'Loaded' {
            $state.Phase = 'Idle'
            $state.Selected.Clear()
            foreach ($id in $Message.List.Selected) { [void]$state.Selected.Add($id) }
            $Ui.StatusText.Text = if ($Message.List.Skipped.Count) { Get-DevKitText 'loadedSkipped' $state.Selected.Count, (Format-DevKitSkipped $Message.List.Skipped) }
            else { Get-DevKitText 'loaded' $state.Selected.Count }
        }
        'ListFailed' { $state.Phase = 'Idle'; Show-DevKitError $Ui $Message.Error }
        'SaveState' {
            $state.Phase = 'Idle'
            Write-DevKitLog $state.LogPath INFO "list repository: $($Message.State)"
            Open-DevKitSavePage $Ui $Message.State $Message.UserName
        }
        'Offline' { $state.Phase = 'Idle'; $Ui.StatusText.Text = Get-DevKitText 'offline' }
        'App' {
            $state.Results[$Message.Event.AppId] = $Message.Event
            $done = @($state.Results.Values | Where-Object { $_.Status -in $DevKitFinalStatuses }).Count
            $Ui.StatusText.Text = Get-DevKitText 'progress' $done, $state.RunIds.Count
        }
        'Finished' { Complete-DevKitInstall $Ui }
        'Crashed' { $state.Phase = 'Idle'; Show-DevKitError $Ui "Background task crashed: $($Message.Error)" }
    }
}

# The start console is hidden, so Windows opens the window behind the others. A short Topmost lifts it.
function Show-DevKitInFront([hashtable]$Ui) {
    if ($Ui.Window.WindowState -eq 'Minimized') { $Ui.Window.WindowState = 'Normal' }
    $Ui.Window.Topmost = $true
    [void]$Ui.Window.Activate()
    $Ui.Window.Topmost = $false
}

function Receive-DevKitEvents([hashtable]$Ui) {
    if ($Ui.ShowSignal -and $Ui.ShowSignal.WaitOne(0)) { Show-DevKitInFront $Ui }
    $message = $null
    $changed = $false
    while ($Ui.State.Queue.TryDequeue([ref]$message)) {
        $changed = $true
        try { Receive-DevKitEvent $Ui $message } catch { Show-DevKitError $Ui $_.Exception.Message }
    }
    if ($changed) { Update-DevKitUi $Ui }
    Clear-DevKitTasks $Ui
}

function Start-DevKitTimer([hashtable]$Ui) {
    $Ui.Timer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(100); Tag = $Ui }
    $Ui.Timer.Add_Tick({ Receive-DevKitEvents $this.Tag })
    $Ui.Timer.Start()
}

function Stop-DevKitUi([hashtable]$Ui) {
    if ($Ui.Timer) { $Ui.Timer.Stop() }
    Clear-DevKitTasks $Ui
}

function Test-DevKitMayClose([hashtable]$Ui) {
    if ($Ui.State.Phase -ne 'Installing') { return $true }
    if (-not (Confirm-DevKit (Get-DevKitText 'closeWhileInstalling'))) { return $false }
    $Ui.State.Control.StopRequested = $true
    $true
}
