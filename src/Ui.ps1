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
    $root = New-Object Windows.Controls.StackPanel -Property @{ Width = 226; Margin = '0,5,10,5' }
    [void]$root.Children.Add($check)
    [void]$root.Children.Add($status)
    @{ Root = $root; Check = $check; Status = $status; App = $App }
}

# One line of the menu: a view name and how many apps it holds.
function New-DevKitView([string]$View) {
    $count = New-Object Windows.Controls.TextBlock -Property @{ Foreground = '#4C5751'; Margin = '8,0,0,0' }
    [Windows.Controls.DockPanel]::SetDock($count, 'Right')
    $label = New-Object Windows.Controls.TextBlock -Property @{ TextTrimming = 'CharacterEllipsis' }
    $panel = New-Object Windows.Controls.DockPanel
    [void]$panel.Children.Add($count)
    [void]$panel.Children.Add($label)
    $item = New-Object Windows.Controls.ListBoxItem -Property @{ Content = $panel; Tag = $View }
    @{ Item = $item; Label = $label; Count = $count }
}

# Builds the window without showing it. Handlers find their state through Window.Tag.
function New-DevKitWindow([object[]]$Catalog) {
    $window = [Windows.Markup.XamlReader]::Parse($DevKitXaml)
    $ui = @{
        Window = $window; Catalog = $Catalog; Rows = @{}; Groups = @{}; GroupTitles = @{}; Views = @{}; Timer = $null; ShowSignal = $null
        State  = @{
            Selected = New-Object System.Collections.Generic.HashSet[string]
            Phase = 'Idle'; Results = @{}; RunIds = @()
            Control = [hashtable]::Synchronized(@{ StopRequested = $false })
            Queue = New-Object System.Collections.Concurrent.ConcurrentQueue[object]
            Tasks = New-Object System.Collections.Generic.List[object]
            WingetPath = ''; SetupFailed = $false; LogPath = ''; SaveUser = ''
            View = 'all'; ShownIds = @(); Status = @()
        }
    }
    foreach ($name in 'TaglineText', 'UserNameLabel', 'UserNameBox', 'UserNameHint', 'LoadButton', 'SearchLabel', 'SearchBox', 'EmptyText', 'CatalogScroll', 'CatalogPanel', 'CountText',
        'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton', 'StatusText', 'LicenseText', 'CategoryList', 'LanguageButton') {
        $ui[$name] = $window.FindName($name)
    }
    $window.Tag = $ui
    $window.Title = "DevKit $DevKitVersion".Trim()

    foreach ($view in @('all', 'selected') + $DevKitCategories) {
        $ui.Views[$view] = New-DevKitView $view
        [void]$ui.CategoryList.Items.Add($ui.Views[$view].Item)
    }
    $ui.CategoryList.SelectedItem = $ui.Views.all.Item
    foreach ($category in $DevKitCategories) {
        $title = New-Object Windows.Controls.TextBlock -Property @{ FontWeight = 'SemiBold'; Margin = '0,0,0,4' }
        $apps = New-Object Windows.Controls.WrapPanel
        foreach ($app in $Catalog | Where-Object category -EQ $category) {
            $row = New-DevKitRow $app
            $ui.Rows[$app.id] = $row
            [void]$apps.Children.Add($row.Root)
        }
        $group = New-Object Windows.Controls.StackPanel -Property @{ Margin = '0,0,0,16' }
        [void]$group.Children.Add($title)
        [void]$group.Children.Add($apps)
        $ui.Groups[$category] = $group
        $ui.GroupTitles[$category] = $title
        [void]$ui.CatalogPanel.Children.Add($group)
    }

    $ui.LoadButton.Add_Click({ Invoke-DevKitAction $this 'Load' })
    $ui.ClearButton.Add_Click({ Invoke-DevKitAction $this 'Clear' })
    $ui.SaveButton.Add_Click({ Invoke-DevKitAction $this 'Save' })
    $ui.InstallButton.Add_Click({ Invoke-DevKitAction $this 'Install' })
    $ui.StopButton.Add_Click({ Invoke-DevKitAction $this 'Stop' })
    $ui.RetryButton.Add_Click({ Invoke-DevKitAction $this 'Retry' })
    $ui.LogButton.Add_Click({ Invoke-DevKitAction $this 'Log' })
    $ui.LanguageButton.Add_Click({ Invoke-DevKitAction $this 'Language' })
    $ui.CategoryList.Add_SelectionChanged({ Invoke-DevKitAction $this 'View' })
    $ui.SearchBox.Add_TextChanged({ Invoke-DevKitAction $this 'Search' })
    $ui.UserNameBox.Add_TextChanged({ Invoke-DevKitAction $this 'UserName' })
    $ui.UserNameBox.Add_KeyDown({ if ($_.Key -eq 'Return') { Invoke-DevKitAction $this 'Load' } })
    $window.Add_ContentRendered({ Show-DevKitInFront $this.Tag })
    $window.Add_Closing({ if (-not (Test-DevKitMayClose $this.Tag)) { $_.Cancel = $true } })

    Limit-DevKitWindow $window ([Windows.SystemParameters]::WorkArea)
    Set-DevKitTexts $ui
    $ui
}

# A 1920x1080 screen at 150% has only about 680 units of height, less than the default window.
function Limit-DevKitWindow($Window, $Area) {
    $Window.Width = [Math]::Max($Window.MinWidth, [Math]::Min($Window.Width, $Area.Width))
    $Window.Height = [Math]::Max($Window.MinHeight, [Math]::Min($Window.Height, $Area.Height))
}

# Writes every text again, so the language can change while the window is open.
function Set-DevKitTexts([hashtable]$Ui) {
    $Ui.TaglineText.Text = Get-DevKitText 'tagline'
    $Ui.UserNameLabel.Text = Get-DevKitText 'userName'
    $Ui.UserNameHint.Text = Get-DevKitText 'userNameHint'
    $Ui.SearchLabel.Text = Get-DevKitText 'search'
    $Ui.LicenseText.Text = Get-DevKitText 'license'
    $Ui.LanguageButton.Content = Get-DevKitText 'language'
    $Ui.LoadButton.Content = Get-DevKitText 'load'
    $Ui.ClearButton.Content = Get-DevKitText 'clear'
    $Ui.InstallButton.Content = Get-DevKitText 'install'
    $Ui.RetryButton.Content = Get-DevKitText 'retry'
    $Ui.LogButton.Content = Get-DevKitText 'log'
    foreach ($category in $DevKitCategories) { $Ui.GroupTitles[$category].Text = Get-DevKitText "category.$category" }
    foreach ($view in $Ui.Views.Keys) {
        $Ui.Views[$view].Label.Text = Get-DevKitText $(if ($view -in 'all', 'selected') { "view.$view" } else { "category.$view" })
    }
    [Windows.Automation.AutomationProperties]::SetName($Ui.CategoryList, (Get-DevKitText 'categories'))
    [Windows.Automation.AutomationProperties]::SetName($Ui.UserNameBox, $Ui.UserNameLabel.Text)
    [Windows.Automation.AutomationProperties]::SetHelpText($Ui.UserNameBox, $Ui.UserNameHint.Text)
    [Windows.Automation.AutomationProperties]::SetName($Ui.SearchBox, $Ui.SearchLabel.Text)
    Write-DevKitStatus $Ui
    Update-DevKitFilter $Ui
    Update-DevKitUi $Ui
}

# The status line is remembered as keys, not as text, so it survives a language change.
function Set-DevKitStatus([hashtable]$Ui, [string]$Key, [object[]]$Values, [string]$Then) {
    $Ui.State.Status = @(@{ Key = $Key; Values = $Values })
    if ($Then) { $Ui.State.Status += @{ Key = $Then; Values = $null } }
    Write-DevKitStatus $Ui
}

function Write-DevKitStatus([hashtable]$Ui) {
    $Ui.StatusText.Text = @($Ui.State.Status | ForEach-Object { if ($null -ne $_.Values) { Get-DevKitText $_.Key $_.Values } else { Get-DevKitText $_.Key } }) -join ' '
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
    $Ui.Views.all.Count.Text = "$($Ui.Rows.Count)"
    $Ui.Views.selected.Count.Text = "$($state.Selected.Count)"
    foreach ($category in $DevKitCategories) { $Ui.Views[$category].Count.Text = "$(@($Ui.Catalog | Where-Object category -EQ $category).Count)" }
    foreach ($view in $Ui.Views.Values) { [Windows.Automation.AutomationProperties]::SetName($view.Item, "$($view.Label.Text) $($view.Count.Text)") }
    $Ui.UserNameBox.IsEnabled = $idle
    $Ui.LanguageButton.IsEnabled = $idle
    $Ui.LoadButton.IsEnabled = $idle
    $Ui.ClearButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.IsEnabled = $idle -and $any
    $Ui.SaveButton.Content = Get-DevKitText $(if ($state.SaveUser) { 'saveContinue' } else { 'save' })
    $Ui.InstallButton.IsEnabled = $idle -and $any -and [bool]$state.WingetPath
    $Ui.StopButton.IsEnabled = -not $state.Control.StopRequested
    $Ui.StopButton.Content = Get-DevKitText $(if ($state.Control.StopRequested) { 'stopping' } else { 'stop' })
    foreach ($name in 'LoadButton', 'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton', 'LanguageButton') {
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
    $view = $Ui.State.View
    $visible = @(Select-DevKitVisible $Ui.Catalog $Ui.SearchBox.Text | Where-Object {
            $view -eq 'all' -or $_.category -eq $view -or ($view -eq 'selected' -and $Ui.State.ShownIds -contains $_.id)
        })
    foreach ($row in $Ui.Rows.Values) { Set-DevKitShown $row.Root ($visible.id -contains $row.App.id) }
    foreach ($category in $DevKitCategories) { Set-DevKitShown $Ui.Groups[$category] ($visible.category -contains $category) }
    $Ui.EmptyText.Text = Get-DevKitText $(if ($view -eq 'selected') { 'noneSelected' } else { 'noMatch' })
    Set-DevKitShown $Ui.EmptyText ($visible.Count -eq 0)
}

# The selection view keeps what was selected when it opened: an unticked app must not vanish under the mouse.
function Open-DevKitView([hashtable]$Ui, [string]$View) {
    $Ui.State.View = $View
    $Ui.State.ShownIds = @($Ui.State.Selected) + @(if ($Ui.State.Phase -eq 'Installing') { $Ui.State.RunIds })
    # Both controls report the change back; by then the state already matches, so nothing loops.
    if ($View -ne 'all') { $Ui.SearchBox.Text = '' }
    $Ui.CategoryList.SelectedItem = $Ui.Views[$View].Item
    $Ui.CategoryList.ScrollIntoView($Ui.Views[$View].Item)
    $Ui.CatalogScroll.ScrollToTop()
    Update-DevKitFilter $Ui
}

function Start-DevKitInstall([hashtable]$Ui, [string[]]$Ids) {
    $state = $Ui.State
    $apps = @($Ui.Catalog | Where-Object { $Ids -contains $_.id })
    $state.RunIds = @($apps.id)
    $state.Results = @{}
    $state.Control.StopRequested = $false
    $state.Phase = 'Installing'
    Open-DevKitView $Ui 'selected'
    Set-DevKitStatus $Ui 'progress' 0, $apps.Count
    Start-DevKitTask $Ui 'Invoke-DevKitInstallTask' @{ Apps = $apps; WingetPath = $state.WingetPath; LogPath = $state.LogPath; Control = $state.Control }
}

function Start-DevKitPrepare([hashtable]$Ui) {
    $Ui.State.SetupFailed = $false
    Set-DevKitStatus $Ui 'preparing'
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
            'Search' {
                if ($Source.Text.Trim() -and $state.View -ne 'all') { Open-DevKitView $ui 'all' } else { Update-DevKitFilter $ui }
                return
            }
            'View' {
                $view = $Source.SelectedItem.Tag
                if ($view -and $view -ne $state.View) { Open-DevKitView $ui $view }
                return
            }
            'Language' {
                if (-not $idle) { return }
                Set-DevKitLanguage $(if ($script:DevKitLanguage -eq 'tr') { 'en' } else { 'tr' })
                Set-DevKitTexts $ui
            }
            'UserName' { $state.SaveUser = '' }
            'Clear' {
                if (-not $idle) { return }
                $state.Selected.Clear()
                if ($state.View -eq 'selected') { Open-DevKitView $ui 'selected' }
            }
            'Load' {
                if (-not $idle) { return }
                $state.Phase = 'Loading'
                Set-DevKitStatus $ui 'loading'
                Start-DevKitTask $ui 'Invoke-DevKitLoadTask' @{ UserName = $ui.UserNameBox.Text; Catalog = $ui.Catalog }
            }
            'Save' {
                if (-not $idle -or $state.Selected.Count -eq 0) { return }
                $name = Resolve-DevKitUserName $ui.UserNameBox.Text
                if (-not $state.SaveUser -and -not (Confirm-DevKit (Get-DevKitText 'savePublic'))) { return }
                $state.Phase = 'Loading'
                Set-DevKitStatus $ui 'saveChecking'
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
    Set-DevKitStatus $Ui "error.$code"
}

function Open-DevKitSavePage([hashtable]$Ui, [string]$State, [string]$UserName) {
    $ids = @($Ui.Catalog | Where-Object { $Ui.State.Selected.Contains($_.id) } | ForEach-Object id)
    $json = ConvertTo-DevKitList $ids
    $url = Get-DevKitSaveUrl $UserName $State $json
    $text = "save$State"
    if ($url.Length -gt $DevKitMaxUrlLength) { $url = $url -replace '&value=.*\z'; $text = 'saveNoFileLong' }
    if ($State -eq 'HasFile' -or $text -eq 'saveNoFileLong') {
        try { Set-DevKitClipboard $json } catch { throw 'Clipboard' }
        # GitHub cannot fill in an existing file, and the browser will cover the status line.
        Show-DevKitMessage (Get-DevKitText 'pasteList')
    }
    Open-DevKitUrl $url
    $Ui.State.SaveUser = if ($State -eq 'NoRepo') { $UserName } else { '' }
    Set-DevKitStatus $Ui $text
}

function Complete-DevKitInstall([hashtable]$Ui) {
    $results = @($Ui.State.Results.Values)
    $failed = @($results | Where-Object Status -EQ 'Failed').Count
    $stopped = @($results | Where-Object Status -EQ 'Stopped').Count
    $then = if (@($results | Where-Object Status -EQ 'NeedsReboot').Count) { 'summaryReboot' } else { '' }
    Set-DevKitStatus $Ui 'summary' @(($results.Count - $failed - $stopped), $failed, $stopped) $then
    $Ui.State.Phase = 'Done'
}

function Receive-DevKitEvent([hashtable]$Ui, $Message) {
    $state = $Ui.State
    switch ($Message.Type) {
        'Setup' {
            Write-DevKitLog $state.LogPath INFO $Message.Message
            Set-DevKitStatus $Ui 'preparing.repair'
        }
        'Ready' {
            $state.WingetPath = $Message.Path
            if ($state.Phase -eq 'Idle') { Set-DevKitStatus $Ui 'ready' }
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
            Open-DevKitView $Ui 'selected'
            if ($Message.List.Skipped.Count) { Set-DevKitStatus $Ui 'loadedSkipped' $state.Selected.Count, (Format-DevKitSkipped $Message.List.Skipped) }
            else { Set-DevKitStatus $Ui 'loaded' $state.Selected.Count }
        }
        'ListFailed' { $state.Phase = 'Idle'; Show-DevKitError $Ui $Message.Error }
        'SaveState' {
            $state.Phase = 'Idle'
            Write-DevKitLog $state.LogPath INFO "list repository: $($Message.State)"
            Open-DevKitSavePage $Ui $Message.State $Message.UserName
        }
        'Offline' { $state.Phase = 'Idle'; Set-DevKitStatus $Ui 'offline' }
        'App' {
            $state.Results[$Message.Event.AppId] = $Message.Event
            $done = @($state.Results.Values | Where-Object { $_.Status -in $DevKitFinalStatuses }).Count
            Set-DevKitStatus $Ui 'progress' $done, $state.RunIds.Count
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
