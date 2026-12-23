BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
    $catalog = Get-DevKitCatalog
    $fake = (Resolve-Path "$PSScriptRoot/fixtures/fake-winget.cmd").Path

    function Invoke-Fake([string[]]$Ids, [int[]]$Codes, [string]$Folder, [string]$Winget = $fake, [int]$Seconds, [int]$Slow = 1800, [scriptblock]$Also, [int[]]$Delays = @(0, 0)) {
        if (-not $Folder) { $Folder = Join-Path $TestDrive ([guid]::NewGuid()) }
        [void](New-Item -ItemType Directory -Force $Folder)
        $env:FAKE_LOG = Join-Path $Folder 'calls.txt'
        $env:FAKE_CODES = Join-Path $Folder 'codes.txt'
        $env:FAKE_SECONDS = if ($Seconds) { $Seconds } else { $null }
        [IO.File]::WriteAllLines($env:FAKE_CODES, [string[]]$Codes)
        $events = New-Object System.Collections.Generic.List[object]
        $control = [hashtable]::Synchronized(@{ StopRequested = $false })
        $log = New-DevKitLog (Join-Path $Folder 'logs')
        $apps = foreach ($id in $Ids) { $catalog | Where-Object id -EQ $id }
        $onEvent = { param($e) $events.Add($e); if ($Also) { & $Also $e $control } }.GetNewClosure()
        Invoke-DevKitInstall -Apps $apps -WingetPath $Winget -LogPath $log -Control $control -OnEvent $onEvent -RetryDelays $Delays -SlowAfterSeconds $Slow
        $final = @{}
        foreach ($e in $events) { $final[$e.AppId] = $e }
        [pscustomobject]@{
            Events = $events; Final = $final; Log = @(Get-Content $log -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json })
            Calls = @(if (Test-Path $env:FAKE_LOG) { Get-Content $env:FAKE_LOG }); Folder = $Folder
        }
    }
}

Describe 'Exit codes' {
    It 'maps <code> to <status>/<reason>, retry <retry>' -ForEach @(
        @{status = 'Installed'; reason = ''; retry = $false; codes = @(0) }
        @{status = 'AlreadyCurrent'; reason = ''; retry = $false; codes = 0x8A15002B, 0x8A15004F, 0x8A150061, 0x8A15010D, 0x8A15010E }
        @{status = 'NeedsReboot'; reason = ''; retry = $false; codes = 0x8A150109, 0x8A15010B }
        @{status = 'Failed'; reason = 'Download'; retry = $true; codes = 0x8A150008, 0x8A15002E, 0x8A150040, 0x8A150045, 0x8A15004B, 0x8A15006D }
        @{status = 'Failed'; reason = 'Network'; retry = $true; codes = @(0x8A150107) }
        @{status = 'Failed'; reason = 'Busy'; retry = $true; codes = @(0x8A150102) }
        @{status = 'Failed'; reason = 'RebootFirst'; retry = $false; codes = @(0x8A15010A) }
        @{status = 'Failed'; reason = 'InUse'; retry = $false; codes = 0x8A150101, 0x8A150103, 0x8A150111 }
        @{status = 'Failed'; reason = 'DiskFull'; retry = $false; codes = @(0x8A150105) }
        @{status = 'Failed'; reason = 'Security'; retry = $false; codes = 0x8A150011, 0x8A15002D, 0x8A150060 }
        @{status = 'Failed'; reason = 'NotFound'; retry = $false; codes = @(0x8A150014) }
        @{status = 'Failed'; reason = 'Policy'; retry = $false; codes = 0x8A15003A, 0x8A15010F }
        @{status = 'Failed'; reason = 'Cancelled'; retry = $false; codes = @(0x8A15010C) }
        @{status = 'Failed'; reason = 'Unknown'; retry = $false; codes = 1, 0x8A150001, -1 }
    ) {
        foreach ($code in $codes) {
            $r = Resolve-DevKitExitCode $code
            "$($r.Status)/$($r.Reason)/$($r.Retry)" | Should -BeExactly "$status/$reason/$retry"
        }
    }
}

Describe 'Install run' {
    It 'passes only the fixed arguments' {
        (Invoke-Fake git 0).Calls | Should -BeExactly 'install --id Git.Git --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity'
    }
    It 'reports waiting, installing and the result in order' {
        (Invoke-Fake git 0).Events.Status | Should -Be 'Waiting', 'Installing', 'Installed'
    }
    It 'continues after a permanent failure' {
        $r = Invoke-Fake git, go 0x8A150011, 0
        $r.Final.git.Reason | Should -Be 'Security'
        $r.Final.go.Status | Should -Be 'Installed'
        $r.Calls.Count | Should -Be 2
    }
    It 'retries a transient failure at most twice' {
        $r = Invoke-Fake git 0x8A150008, 0x8A150008, 0x8A150008, 0
        $r.Final.git.Reason | Should -Be 'Download'
        $r.Calls.Count | Should -Be 3
        @($r.Log | Where-Object code -EQ '0x8A150008').attempt | Should -Be 1, 2, 3
    }
    It 'succeeds when a retry works' {
        $r = Invoke-Fake git 0x8A150008, 0
        $r.Final.git.Status | Should -Be 'Installed'
        $r.Calls.Count | Should -Be 2
    }
    It 'does not start the rest after stop' {
        $r = Invoke-Fake git, go, bun 0, 0, 0 -Also { param($e, $c) if ($e.Status -eq 'Installed') { $c.StopRequested = $true } }
        $r.Final.git.Status | Should -Be 'Installed'
        $r.Final.go.Status | Should -Be 'Stopped'
        $r.Final.bun.Status | Should -Be 'Stopped'
        $r.Calls.Count | Should -Be 1
    }
    It 'does not retry after stop' {
        $r = Invoke-Fake git 0x8A150008, 0 -Delays 30 -Also { param($e, $c) if ($e.Status -eq 'Installing') { $c.StopRequested = $true } }
        $r.Final.git.Status | Should -Be 'Failed'
        $r.Calls.Count | Should -Be 1
    }
    It 'reports Slow and keeps waiting' {
        (Invoke-Fake git 0 -Seconds 4 -Slow 1).Events.Status | Should -Be 'Waiting', 'Installing', 'Slow', 'Installed'
    }
    It 'reports Failed when winget cannot start' {
        $r = Invoke-Fake git, go 0 -Winget (Join-Path $TestDrive 'missing.exe')
        $r.Final.git.Status | Should -Be 'Failed'
        $r.Final.git.Reason | Should -Be 'Unknown'
        $r.Final.go.Status | Should -Be 'Failed'
    }
    It 'works under a path with spaces and Turkish letters' {
        $folder = Join-Path $TestDrive ([char]0xD6 + 'zg' + [char]0xFC + 'r ' + [char]0x15E + 'en')
        $r = Invoke-Fake git 0 -Folder $folder
        $r.Final.git.Status | Should -Be 'Installed'
        ($r.Log.output -join '') | Should -Match 'fake output 0'
    }
    It 'leaves no temporary files' {
        $r = Invoke-Fake git 0
        @(Get-ChildItem (Join-Path $r.Folder 'logs')).Count | Should -Be 1
    }
}
