BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
}

Describe 'Windows version' {
    It '<v> -> <want>' -ForEach @(@{v = '10.0.17762'; want = $false }, @{v = '6.3.9600'; want = $false }, @{v = '10.0.17763'; want = $true }, @{v = '10.0.26100'; want = $true }) {
        Test-DevKitSupported ([version]$v) | Should -Be $want
    }
}

Describe 'Elevation' {
    It 'builds the remote command' {
        $command = Get-DevKitElevationCommand '' 'S-1-5-21-1'
        $command | Should -Match ([regex]::Escape("`$DevKitOriginSid='S-1-5-21-1'; try { irm https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1 | iex } catch"))
        $command | Should -Not -Match '"'
    }
    It 'escapes quotes in local path' {
        Get-DevKitElevationCommand "C:\o'x\d.ps1" 'S-1-5-21-1' | Should -BeExactly "`$DevKitOriginSid='S-1-5-21-1'; & 'C:\o''x\d.ps1'"
    }
    It 'rejects a malformed sid' {
        { Get-DevKitElevationCommand '' "x'; calc" } | Should -Throw 'InvalidSid'
    }
    It 'detects another account' {
        $mine = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Test-DevKitAccountChanged '' | Should -BeFalse
        Test-DevKitAccountChanged $mine | Should -BeFalse
        Test-DevKitAccountChanged 'S-1-5-21-1' | Should -BeTrue
    }
}

Describe 'Single instance' {
    It 'second instance gets null until the first ends' {
        $name = "Local\DevKitTest$PID"
        $space = [runspacefactory]::CreateRunspace()
        $space.ThreadOptions = 'ReuseThread' # The owning thread must stay alive, or the mutex counts as abandoned.
        $space.Open()
        $other = [powershell]::Create()
        $other.Runspace = $space
        [void]$other.AddScript({ param($n) $m = New-Object Threading.Mutex($false, $n); [void]$m.WaitOne(); $m })
        [void]$other.AddArgument($name)
        $held = $other.Invoke()[0]
        Enter-DevKitSingleInstance $name | Should -BeNullOrEmpty
        $other.Runspace.Close(); $other.Dispose(); $held.Dispose()
        $mine = Enter-DevKitSingleInstance "$name-free"
        $mine | Should -BeOfType [Threading.Mutex]
        $mine.ReleaseMutex(); $mine.Dispose()
    }
}

Describe 'winget setup' {
    BeforeEach { $script:steps = New-Object System.Collections.Generic.List[string] }

    It 'returns existing winget without repairing' {
        Mock Find-DevKitWinget { 'C:\winget.exe' }
        Mock Register-DevKitWinget {}
        Mock Repair-DevKitWinget {}
        Initialize-DevKitWinget {} | Should -BeExactly 'C:\winget.exe'
        Should -Invoke Register-DevKitWinget -Times 0
        Should -Invoke Repair-DevKitWinget -Times 0
    }
    It 'stops after registering when that is enough' {
        Mock Find-DevKitWinget { if ($script:steps.Count) { 'C:\winget.exe' } }
        Mock Register-DevKitWinget { $script:steps.Add('register') }
        Mock Repair-DevKitWinget { $script:steps.Add('repair') }
        Initialize-DevKitWinget {} | Should -BeExactly 'C:\winget.exe'
        $script:steps | Should -Be 'register'
    }
    It 'tries register, then repair, then throws WingetMissing' {
        Mock Find-DevKitWinget {}
        Mock Register-DevKitWinget { $script:steps.Add('register'); throw 'no package' }
        Mock Repair-DevKitWinget { $script:steps.Add('repair'); throw 'no network' }
        $script:notes = New-Object System.Collections.Generic.List[string]
        { Initialize-DevKitWinget { param($m) $script:notes.Add($m) } } | Should -Throw 'WingetMissing'
        $script:steps | Should -Be 'register', 'repair'
        ($script:notes -join '|') | Should -Match 'no package.*no network'
    }
    It 'winget <v> usable: <ok>' -ForEach @(@{v = 'v1.2.10271'; ok = $false }, @{v = 'v1.3.2691'; ok = $false }, @{v = 'v1.4.10173'; ok = $true }, @{v = 'v1.30.320'; ok = $true }, @{v = 'v1.29.1-preview'; ok = $true }) {
        $path = Join-Path $TestDrive "winget-$v.cmd"
        Set-Content $path "@echo $v" -Encoding ASCII
        Mock Get-Command { [pscustomobject]@{ Source = $path } } -ParameterFilter { $Name -eq 'winget.exe' }
        $local = $env:LOCALAPPDATA
        try { $env:LOCALAPPDATA = "$TestDrive"; $found = Find-DevKitWinget } finally { $env:LOCALAPPDATA = $local }
        [bool]$found | Should -Be $ok
    }
    It 'finds the real winget on this machine' {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Set-ItResult -Skipped -Because 'winget is not installed here' }
        Find-DevKitWinget | Should -Match 'winget'
    }
}
