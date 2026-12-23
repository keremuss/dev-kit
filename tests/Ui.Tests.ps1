BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
    Add-Type -AssemblyName PresentationFramework
    Set-DevKitLanguage en
    $catalog = Get-DevKitCatalog
    $clickEvent = [Windows.Controls.Primitives.ButtonBase]::ClickEvent

    function New-TestUi([string[]]$Select) {
        $ui = New-DevKitWindow $catalog
        $ui.State.WingetPath = 'winget.exe'
        $ui.State.LogPath = New-DevKitLog (Join-Path $TestDrive 'logs')
        foreach ($id in $Select) { Set-Check $ui $id $true }
        Update-DevKitUi $ui
        $ui
    }
    function Invoke-Click($Control) { $Control.RaiseEvent((New-Object Windows.RoutedEventArgs $clickEvent)) }
    function Set-Check($Ui, $Id, $Value) { $Ui.Rows[$Id].Check.IsChecked = $Value; Invoke-Click $Ui.Rows[$Id].Check }
    function Send-Result($Ui, $Id, $Status, $Reason = '') {
        $Ui.State.Queue.Enqueue(@{ Type = 'App'; Event = [pscustomobject]@{ AppId = $Id; Status = $Status; Reason = $Reason } })
    }
}

Describe 'Window' {
    It 'says where the list is kept, on screen and to screen readers' {
        $ui = New-TestUi
        $ui.UserNameHint.Text | Should -Be (Get-DevKitText 'userNameHint')
        [Windows.Automation.AutomationProperties]::GetHelpText($ui.UserNameBox) | Should -Be $ui.UserNameHint.Text
    }
    It 'creates every named control with an automation name' {
        $ui = New-TestUi
        foreach ($name in 'UserNameBox', 'LoadButton', 'SearchBox', 'CatalogPanel', 'CountText', 'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton', 'StatusText', 'LicenseText') {
            $ui[$name] | Should -Not -BeNullOrEmpty -Because $name
            if ($name -like '*Button' -or $name -like '*Box') {
                [Windows.Automation.AutomationProperties]::GetName($ui[$name]) | Should -Not -BeNullOrEmpty -Because $name
            }
        }
        $ui.Rows.Count | Should -Be @($catalog).Count
        foreach ($row in $ui.Rows.Values) { [Windows.Automation.AutomationProperties]::GetName($row.Check) | Should -Not -BeNullOrEmpty }
    }
    It 'shows the license notice next to Install' { (New-TestUi).LicenseText.Text | Should -Match 'license' }
    It 'warns that a database starts without a password' { (New-TestUi).Rows.mongodb.Status.Text | Should -Be (Get-DevKitText 'note.noPassword') }
    It 'shows the note of an app' { (New-TestUi).Rows.docker.Status.Text | Should -Match 'restart' }
}

Describe 'Opening pages' {
    BeforeEach { Mock Start-Process {} }
    It 'passes a short address straight to the desktop' {
        Open-DevKitUrl 'https://github.com/new?name=devkit-list&visibility=public'
        Should -Invoke Start-Process -Times 1 -ParameterFilter { $FilePath -eq 'explorer.exe' -and $ArgumentList -eq '"https://github.com/new?name=devkit-list&visibility=public"' }
    }
    It 'opens the page for a full list without cutting the address' {
        $temp = $env:TEMP
        try {
            $env:TEMP = "$TestDrive"
            $url = Get-DevKitSaveUrl ali NoFile (ConvertTo-DevKitList $catalog.id)
            Open-DevKitUrl $url
        }
        finally { $env:TEMP = $temp }
        $file = Join-Path $TestDrive 'DevKit-page.url'
        Should -Invoke Start-Process -Times 1 -ParameterFilter { $FilePath -eq 'explorer.exe' -and $ArgumentList -eq "`"$file`"" }
        Get-Content $file | Should -Contain "URL=$url"
    }
}

Describe 'Coming to the front' {
    It 'restores a minimized window when a second start signals it' {
        $name = "Local\DevKitShowTest$PID"
        $ui = New-TestUi
        $ui.ShowSignal = New-DevKitShowSignal $name
        $ui.Window.WindowState = 'Minimized'
        Receive-DevKitEvents $ui
        $ui.Window.WindowState | Should -Be 'Minimized'
        Send-DevKitShowSignal $name | Should -BeTrue
        Receive-DevKitEvents $ui
        $ui.Window.WindowState | Should -Be 'Normal'
        $ui.Window.Topmost | Should -BeFalse
        $ui.ShowSignal.Dispose()
    }
    It 'reports when there is no window to signal' { Send-DevKitShowSignal "Local\DevKitNobody$PID" | Should -BeFalse }
}

Describe 'Selection' {
    It 'disables Install and Save when nothing is selected' {
        $ui = New-TestUi
        $ui.InstallButton.IsEnabled | Should -BeFalse
        $ui.SaveButton.IsEnabled | Should -BeFalse
        Set-Check $ui git $true
        $ui.InstallButton.IsEnabled | Should -BeTrue
        $ui.SaveButton.IsEnabled | Should -BeTrue
        Set-Check $ui git $false
        $ui.InstallButton.IsEnabled | Should -BeFalse
    }
    It 'keeps Install disabled until winget is ready' {
        $ui = New-TestUi git
        $ui.State.WingetPath = ''
        Update-DevKitUi $ui
        $ui.InstallButton.IsEnabled | Should -BeFalse
        $ui.State.Queue.Enqueue(@{ Type = 'Ready'; Path = 'winget.exe' })
        Receive-DevKitEvents $ui
        $ui.InstallButton.IsEnabled | Should -BeTrue
    }
    It 'keeps hidden selections while filtering' {
        $ui = New-TestUi git
        $ui.SearchBox.Text = 'VS code'
        $ui.Rows.git.Root.Visibility | Should -Be 'Collapsed'
        $ui.Rows.vscode.Root.Visibility | Should -Be 'Visible'
        @($ui.State.Selected) | Should -Be 'git'
        $ui.CountText.Text | Should -Match '1'
    }
    It 'says so when nothing matches' {
        $ui = New-TestUi
        $ui.EmptyText.Visibility | Should -Be 'Collapsed'
        $ui.SearchBox.Text = 'zzzz'
        $ui.EmptyText.Visibility | Should -Be 'Visible'
    }
    It 'clears everything' {
        $ui = New-TestUi git, go
        Invoke-Click $ui.ClearButton
        $ui.State.Selected.Count | Should -Be 0
        $ui.Rows.git.Check.IsChecked | Should -BeFalse
    }
}

Describe 'Very long list' {
    It 'is copied instead of being cut in the address' {
        Mock Open-DevKitUrl {}
        Mock Set-DevKitClipboard {}
        Mock Show-DevKitMessage {}
        Mock ConvertTo-DevKitList { 'x' * 2000 }
        $ui = New-TestUi git
        Open-DevKitSavePage $ui 'NoFile' 'ali'
        Should -Invoke Set-DevKitClipboard -Times 1 -Exactly
        Should -Invoke Open-DevKitUrl -Times 1 -ParameterFilter { $Url -eq 'https://github.com/ali/devkit-list/new/main?filename=devkit.json' }
        $ui.StatusText.Text | Should -Be (Get-DevKitText 'saveNoFileLong')
    }
    It 'is not needed for the whole catalog' {
        (Get-DevKitSaveUrl ('a' * 39) NoFile (ConvertTo-DevKitList $catalog.id)).Length | Should -BeLessOrEqual $DevKitMaxUrlLength
    }
}

Describe 'Window size' {
    It 'fits a small screen but never below its minimum' {
        $w = (New-TestUi).Window
        $w.Width = 1120; $w.Height = 720
        Limit-DevKitWindow $w (New-Object Windows.Rect 0, 0, 1280, 680)
        $w.Width, $w.Height | Should -Be 1120, 680
        Limit-DevKitWindow $w (New-Object Windows.Rect 0, 0, 640, 400)
        $w.Width, $w.Height | Should -Be $w.MinWidth, $w.MinHeight
    }
}

Describe 'Category menu' {
    BeforeAll {
        function Select-View($Ui, $View) { $Ui.CategoryList.SelectedItem = $Ui.Views[$View].Item }
        function Get-Shown($Ui) { @($Ui.Rows.Keys | Where-Object { $Ui.Rows[$_].Root.Visibility -eq 'Visible' }) }
    }
    It 'starts with all apps and shows how many each view holds' {
        $ui = New-TestUi git
        $ui.State.View | Should -Be 'all'
        $ui.CategoryList.Items.Count | Should -Be ($DevKitCategories.Count + 2)
        $ui.Views.all.Count.Text | Should -Be "$(@($catalog).Count)"
        $ui.Views.selected.Count.Text | Should -Be '1'
        $ui.Views.editors.Count.Text | Should -Be "$(@($catalog | Where-Object category -EQ 'editors').Count)"
        foreach ($view in $ui.Views.Values) { [Windows.Automation.AutomationProperties]::GetName($view.Item) | Should -Match '\S.*\d' }
    }
    It 'shows one category at a time' {
        $ui = New-TestUi
        Select-View $ui 'editors'
        Get-Shown $ui | Sort-Object | Should -Be (@($catalog | Where-Object category -EQ 'editors').id | Sort-Object)
        $ui.Groups.languages.Visibility | Should -Be 'Collapsed'
        Select-View $ui 'all'
        (Get-Shown $ui).Count | Should -Be @($catalog).Count
    }
    It 'searches the whole catalog, whatever was open' {
        $ui = New-TestUi
        Select-View $ui 'editors'
        $ui.SearchBox.Text = 'docker'
        $ui.State.View | Should -Be 'all'
        $ui.CategoryList.SelectedItem | Should -Be $ui.Views.all.Item
        Get-Shown $ui | Should -Be 'docker'
    }
    It 'choosing a category ends the search' {
        $ui = New-TestUi
        $ui.SearchBox.Text = 'docker'
        Select-View $ui 'editors'
        $ui.SearchBox.Text | Should -Be ''
        $ui.State.View | Should -Be 'editors'
        Get-Shown $ui | Should -Contain 'vscode'
    }
    It 'keeps an unticked app in place until the view is opened again' {
        $ui = New-TestUi git, go
        Select-View $ui 'selected'
        Get-Shown $ui | Sort-Object | Should -Be 'git', 'go'
        Set-Check $ui go $false
        Get-Shown $ui | Sort-Object | Should -Be 'git', 'go'
        $ui.Views.selected.Count.Text | Should -Be '1'
        Select-View $ui 'all'
        Select-View $ui 'selected'
        Get-Shown $ui | Should -Be 'git'
    }
    It 'explains an empty selection' {
        $ui = New-TestUi
        Select-View $ui 'selected'
        $ui.EmptyText.Visibility | Should -Be 'Visible'
        $ui.EmptyText.Text | Should -Be (Get-DevKitText 'noneSelected')
        $ui.SearchBox.Text = 'zzzz'
        $ui.EmptyText.Text | Should -Be (Get-DevKitText 'noMatch')
    }
    It 'clearing empties the selection view' {
        $ui = New-TestUi git
        Select-View $ui 'selected'
        Invoke-Click $ui.ClearButton
        $ui.EmptyText.Visibility | Should -Be 'Visible'
        $ui.Rows.git.Root.Visibility | Should -Be 'Collapsed'
    }
    It 'shows an app that is tried again after it was unticked' {
        Mock Start-DevKitTask {}
        $ui = New-TestUi git, go
        Send-Result $ui git Installed
        Send-Result $ui go Failed Download
        $ui.State.Queue.Enqueue(@{ Type = 'Finished' })
        Receive-DevKitEvents $ui
        Set-Check $ui go $false
        Invoke-Click $ui.RetryButton
        Get-Shown $ui | Should -Contain 'go'
        Select-View $ui 'editors'
        Select-View $ui 'selected'
        Get-Shown $ui | Should -Contain 'go'
    }
    It 'opens the selection when installing starts, and when a list arrives' {
        Mock Start-DevKitTask {}
        $ui = New-TestUi git
        $ui.SearchBox.Text = 'go'
        Invoke-Click $ui.InstallButton
        $ui.State.View | Should -Be 'selected'
        $ui.SearchBox.Text | Should -Be ''
        Get-Shown $ui | Should -Be 'git'
        $ui = New-TestUi
        $ui.State.Queue.Enqueue(@{ Type = 'Loaded'; List = [pscustomobject]@{ Selected = @('go'); Skipped = @() } })
        Receive-DevKitEvents $ui
        $ui.State.View | Should -Be 'selected'
        Get-Shown $ui | Should -Be 'go'
    }
}

Describe 'Language' {
    AfterEach { Set-DevKitLanguage en }
    It 'switches every text at once and keeps the selection' {
        $ui = New-TestUi git
        Set-DevKitStatus $ui 'ready'
        Invoke-Click $ui.LanguageButton
        Get-DevKitText 'install' | Should -Be 'Kur'
        $tr = Read-DevKitStrings tr
        $ui.InstallButton.Content | Should -Be 'Kur'
        $ui.StatusText.Text | Should -Be $tr['ready']
        $ui.CountText.Text | Should -Be ($tr['count'] -f 1)
        $ui.UserNameHint.Text | Should -Be $tr['userNameHint']
        $ui.GroupTitles.editors.Text | Should -Be $tr['category.editors']
        $ui.Views.selected.Label.Text | Should -Be $tr['view.selected']
        [Windows.Automation.AutomationProperties]::GetName($ui.SearchBox) | Should -Be $tr['search']
        $ui.Rows.docker.Status.Text | Should -Be $tr['note.reboot']
        @($ui.State.Selected) | Should -Be 'git'
        Invoke-Click $ui.LanguageButton
        $ui.InstallButton.Content | Should -Be 'Install'
    }
    It 'leaves no English behind in any visible fixed text' {
        $ui = New-TestUi
        $names = 'TaglineText', 'UserNameLabel', 'UserNameHint', 'SearchLabel', 'EmptyText', 'LicenseText', 'CountText'
        $buttons = 'LoadButton', 'ClearButton', 'SaveButton', 'InstallButton', 'StopButton', 'RetryButton', 'LogButton'
        $before = @($names | ForEach-Object { $ui[$_].Text }) + @($buttons | ForEach-Object { $ui[$_].Content })
        Invoke-Click $ui.LanguageButton
        $after = @($names | ForEach-Object { $ui[$_].Text }) + @($buttons | ForEach-Object { $ui[$_].Content })
        for ($i = 0; $i -lt $before.Count; $i++) { $after[$i] | Should -Not -Be $before[$i] }
    }
    It 'translates a finished summary with its restart line' {
        $ui = New-TestUi docker
        $ui.State.RunIds = @('docker')
        Send-Result $ui docker NeedsReboot
        $ui.State.Queue.Enqueue(@{ Type = 'Finished' })
        Receive-DevKitEvents $ui
        Invoke-Click $ui.LanguageButton
        $tr = Read-DevKitStrings tr
        $ui.StatusText.Text | Should -Be (($tr['summary'] -f 1, 0, 0) + ' ' + $tr['summaryReboot'])
        $ui.Rows.docker.Status.Text | Should -Be $tr['status.NeedsReboot']
    }
    It 'is off while an installation runs' {
        Mock Start-DevKitTask {}
        $ui = New-TestUi git
        Invoke-Click $ui.InstallButton
        $ui.LanguageButton.IsEnabled | Should -BeFalse
    }
}

Describe 'Installing' {
    BeforeEach { Mock Start-DevKitTask { & $Function -Queue $Ui.State.Queue @Parameters } }

    It 'locks inputs while installing' {
        Mock Start-DevKitTask {}
        $ui = New-TestUi git
        Invoke-Click $ui.InstallButton
        $ui.State.Phase | Should -Be 'Installing'
        foreach ($name in 'InstallButton', 'LoadButton', 'SaveButton', 'ClearButton', 'UserNameBox') { $ui[$name].IsEnabled | Should -BeFalse -Because $name }
        $ui.Rows.git.Check.IsEnabled | Should -BeFalse
        $ui.StopButton.Visibility | Should -Be 'Visible'
        Invoke-Click $ui.StopButton
        $ui.State.Control.StopRequested | Should -BeTrue
        $ui.StopButton.IsEnabled | Should -BeFalse
    }
    It 'a second Install click starts nothing' {
        Mock Start-DevKitTask {}
        $ui = New-TestUi git
        Invoke-Click $ui.InstallButton
        Invoke-Click $ui.InstallButton
        Should -Invoke Start-DevKitTask -Times 1 -Exactly
    }
    It 'warns and does not start when offline' {
        Mock Test-DevKitOnline { $false }
        Mock Invoke-DevKitInstall {}
        $ui = New-TestUi git
        Invoke-Click $ui.InstallButton
        Receive-DevKitEvents $ui
        Should -Invoke Invoke-DevKitInstall -Times 0
        $ui.State.Phase | Should -Be 'Idle'
        $ui.StatusText.Text | Should -Match 'internet'
        @($ui.State.Selected) | Should -Be 'git'
    }
    It 'shows Retry only when something failed, and retries only that' {
        Mock Test-DevKitOnline { $true }
        Mock Invoke-DevKitInstall {}
        $ui = New-TestUi git, go
        $ui.RetryButton.Visibility | Should -Be 'Collapsed'
        Invoke-Click $ui.InstallButton
        $null = $ui.State.Queue.TryDequeue([ref]$null) # hold back Finished
        Send-Result $ui git Installed
        Send-Result $ui go Failed Download
        $ui.State.Queue.Enqueue(@{ Type = 'Finished' })
        Receive-DevKitEvents $ui
        $ui.State.Phase | Should -Be 'Done'
        $ui.RetryButton.Visibility | Should -Be 'Visible'
        $ui.Rows.go.Status.Text | Should -Match 'download'
        Invoke-Click $ui.RetryButton
        Should -Invoke Invoke-DevKitInstall -Times 1 -Exactly -ParameterFilter { @($Apps).Count -eq 1 -and $Apps[0].id -eq 'go' }
    }
    It 'keeps the password warning after PostgreSQL is installed' {
        $ui = New-TestUi postgresql
        Send-Result $ui postgresql Installed
        Receive-DevKitEvents $ui
        $ui.Rows.postgresql.Status.Text | Should -Match 'Installed.*password'
        Send-Result $ui postgresql Failed Download
        Receive-DevKitEvents $ui
        $ui.Rows.postgresql.Status.Text | Should -Not -Match 'password'
    }
    It 'does not offer Retry when all went well' {
        $ui = New-TestUi git
        $ui.State.Phase = 'Installing'
        Send-Result $ui git Installed
        $ui.State.Queue.Enqueue(@{ Type = 'Finished' })
        Receive-DevKitEvents $ui
        $ui.RetryButton.Visibility | Should -Be 'Collapsed'
        $ui.InstallButton.IsEnabled | Should -BeTrue
    }
    It 'recovers when the background task crashes' {
        $ui = New-TestUi git
        $ui.State.Phase = 'Installing'
        $ui.State.Queue.Enqueue(@{ Type = 'Crashed'; Error = 'secret detail' })
        Receive-DevKitEvents $ui
        $ui.State.Phase | Should -Be 'Idle'
        $ui.StatusText.Text | Should -Not -Match 'secret detail'
        Get-Content $ui.State.LogPath -Raw | Should -Match 'secret detail'
    }
    It 'asks before closing during an install' {
        $ui = New-TestUi git
        $ui.State.Phase = 'Installing'
        Mock Confirm-DevKit { $false }
        Test-DevKitMayClose $ui | Should -BeFalse
        $ui.State.Control.StopRequested | Should -BeFalse
        Mock Confirm-DevKit { $true }
        Test-DevKitMayClose $ui | Should -BeTrue
        $ui.State.Control.StopRequested | Should -BeTrue
        $ui.State.Phase = 'Idle'
        Mock Confirm-DevKit { throw 'must not ask' }
        Test-DevKitMayClose $ui | Should -BeTrue
    }
}

Describe 'Winget setup' {
    It 'offers the store page and another try when setup fails' {
        Mock Start-DevKitTask {}
        Mock Confirm-DevKit { $true }
        Mock Open-DevKitUrl {}
        $ui = New-TestUi git
        $ui.State.WingetPath = ''
        $ui.State.Queue.Enqueue(@{ Type = 'SetupFailed' })
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 1 -ParameterFilter { $Url -like 'ms-windows-store:*9NBLGGH4NNS1' }
        $ui.RetryButton.Visibility | Should -Be 'Visible'
        Invoke-Click $ui.RetryButton
        Should -Invoke Start-DevKitTask -Times 1 -ParameterFilter { $Function -eq 'Invoke-DevKitPrepareTask' }
        $ui.RetryButton.Visibility | Should -Be 'Collapsed'
    }
}

Describe 'My list' {
    BeforeEach {
        Mock Show-DevKitMessage {}
        Mock Start-DevKitTask { & $Function -Queue $Ui.State.Queue @Parameters }
        Mock Confirm-DevKit { $true }
        Mock Open-DevKitUrl {}
        Mock Set-DevKitClipboard {}
    }

    It 'replaces the selection, names skipped apps and starts no install' {
        Mock Get-DevKitRemoteList { [pscustomobject]@{ Selected = @('go'); Skipped = @('oldtool') } }
        Mock Invoke-DevKitInstall {}
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.LoadButton
        Receive-DevKitEvents $ui
        @($ui.State.Selected) | Should -Be 'go'
        $ui.Rows.go.Check.IsChecked | Should -BeTrue
        $ui.Rows.git.Check.IsChecked | Should -BeFalse
        $ui.StatusText.Text | Should -Match 'oldtool'
        Should -Invoke Invoke-DevKitInstall -Times 0
    }
    It 'shortens a long list of skipped apps' {
        Mock Get-DevKitRemoteList { [pscustomobject]@{ Selected = @('go'); Skipped = @(1..200 | ForEach-Object { "unknown$_" }) } }
        $ui = New-TestUi
        Invoke-Click $ui.LoadButton
        Receive-DevKitEvents $ui
        $ui.StatusText.Text | Should -Match 'unknown5 \(\+195\)'
        $ui.StatusText.Text | Should -Not -Match 'unknown6'
    }
    It 'keeps selections when loading fails with <_>' -ForEach 'ListNotFound', 'Network', 'InvalidList', 'InvalidUserName' {
        $code = $_
        Mock Get-DevKitRemoteList { throw $code }
        $ui = New-TestUi git
        Invoke-Click $ui.LoadButton
        Receive-DevKitEvents $ui
        @($ui.State.Selected) | Should -Be 'git'
        $ui.State.Phase | Should -Be 'Idle'
        $ui.StatusText.Text | Should -BeExactly (Get-DevKitText "error.$code")
    }
    It 'does nothing when the public notice is refused' {
        Mock Confirm-DevKit { $false }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Should -Invoke Start-DevKitTask -Times 0
    }
    It 'walks through the first save without asking twice' {
        Mock Get-DevKitRemoteState { 'NoRepo' }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 1 -ParameterFilter { $Url -like 'https://github.com/new?*' }
        $ui.SaveButton.Content | Should -BeExactly (Get-DevKitText 'saveContinue')
        Mock Get-DevKitRemoteState { 'NoFile' }
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 1 -ParameterFilter { $Url -like 'https://github.com/ali/devkit-list/new/main?*git*' }
        Should -Invoke Confirm-DevKit -Times 1 -Exactly
        $ui.SaveButton.Content | Should -BeExactly (Get-DevKitText 'save')
    }
    It 'waits for a repository that GitHub shows late' {
        Mock Start-Sleep {}
        $script:answers = New-Object System.Collections.Generic.Queue[string]
        'NoRepo', 'NoRepo', 'NoFile' | ForEach-Object { $script:answers.Enqueue($_) }
        Mock Get-DevKitRemoteState { $script:answers.Dequeue() }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 1 -Exactly -ParameterFilter { $Url -like 'https://github.com/new?*' }
        Should -Invoke Open-DevKitUrl -Times 1 -Exactly -ParameterFilter { $Url -like '*/ali/devkit-list/new/main?*' }
    }
    It 'never sends the user back to create the repository after they said it is ready' {
        Mock Start-Sleep {}
        Mock Get-DevKitRemoteState { 'NoRepo' }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 1 -Exactly -ParameterFilter { $Url -like 'https://github.com/new?*' }
        Should -Invoke Open-DevKitUrl -Times 1 -Exactly -ParameterFilter { $Url -like '*/ali/devkit-list/new/main?*' }
        Get-Content $ui.State.LogPath -Raw | Should -Match 'list repository: NoFile'
    }
    It 'copies the list and opens the edit page for an existing file' {
        Mock Get-DevKitRemoteState { 'HasFile' }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Set-DevKitClipboard -Times 1 -ParameterFilter { $Text -ceq '{"version":1,"apps":["git"]}' }
        Should -Invoke Open-DevKitUrl -Times 1 -ParameterFilter { $Url -like '*/edit/main/devkit.json' }
        $ui.StatusText.Text | Should -BeExactly (Get-DevKitText 'saveHasFile')
    }
    It 'explains before the page opens that it still shows the old list' {
        $script:order = @()
        Mock Get-DevKitRemoteState { 'HasFile' }
        Mock Show-DevKitMessage { $script:order += $Text }
        Mock Open-DevKitUrl { $script:order += 'page' }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        $script:order | Should -Be (Get-DevKitText 'pasteList'), 'page'
    }
    It 'does not open the edit page when the clipboard is blocked' {
        Mock Get-DevKitRemoteState { 'HasFile' }
        Mock Set-DevKitClipboard { throw 'busy' }
        $ui = New-TestUi git
        $ui.UserNameBox.Text = 'ali'
        Invoke-Click $ui.SaveButton
        Receive-DevKitEvents $ui
        Should -Invoke Open-DevKitUrl -Times 0
        $ui.StatusText.Text | Should -BeExactly (Get-DevKitText 'error.Clipboard')
    }
}

Describe 'Background work' {
    It 'installs through a real runspace while the window stays responsive' {
        function Test-DevKitOnline { $true }
        $env:FAKE_LOG = Join-Path $TestDrive 'calls.txt'
        $env:FAKE_CODES = Join-Path $TestDrive 'codes.txt'
        $env:FAKE_SECONDS = '2'
        Set-Content $env:FAKE_CODES '0' -Encoding ASCII
        $ui = New-TestUi git
        $ui.State.WingetPath = (Resolve-Path "$PSScriptRoot/fixtures/fake-winget.cmd").Path
        Start-DevKitTimer $ui
        Invoke-Click $ui.InstallButton
        $limit = [DateTime]::UtcNow.AddSeconds(30)
        $turns = 0
        while ($ui.State.Phase -ne 'Done' -and [DateTime]::UtcNow -lt $limit) {
            $ui.Window.Dispatcher.Invoke([action] {}, [Windows.Threading.DispatcherPriority]::ApplicationIdle)
            $turns++
            Start-Sleep -Milliseconds 20
        }
        Stop-DevKitUi $ui
        $ui.State.Phase | Should -Be 'Done'
        $ui.State.Results.git.Status | Should -Be 'Installed'
        $turns | Should -BeGreaterThan 20
    }
}
