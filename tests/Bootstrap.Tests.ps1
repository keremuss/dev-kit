BeforeAll {
    $env:DEVKUR_NO_START = '1'
    . "$PSScriptRoot/../dist/devkur.ps1"
}

Describe 'Windows version' {
    It '<v> -> <want>' -ForEach @(@{v = '10.0.17762'; want = $false }, @{v = '6.3.9600'; want = $false }, @{v = '10.0.17763'; want = $true }, @{v = '10.0.26100'; want = $true }) {
        Test-DevKurSupported ([version]$v) | Should -Be $want
    }
}

Describe 'Elevation' {
    It 'builds the remote command' {
        $command = Get-DevKurElevationCommand '' 'S-1-5-21-1'
        $command | Should -Match ([regex]::Escape("`$DevKurOriginSid='S-1-5-21-1'; try { irm https://github.com/keremuss/dev-kit/releases/latest/download/devkur.ps1 | iex } catch"))
        $command | Should -Not -Match '"'
    }
    It 'escapes quotes in local path' {
        Get-DevKurElevationCommand "C:\o'x\d.ps1" 'S-1-5-21-1' | Should -BeExactly "`$DevKurOriginSid='S-1-5-21-1'; & 'C:\o''x\d.ps1'"
    }
    It 'rejects a malformed sid' {
        { Get-DevKurElevationCommand '' "x'; calc" } | Should -Throw 'InvalidSid'
    }
    It 'detects another account' {
        $mine = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Test-DevKurAccountChanged '' | Should -BeFalse
        Test-DevKurAccountChanged $mine | Should -BeFalse
        Test-DevKurAccountChanged 'S-1-5-21-1' | Should -BeTrue
    }
}

Describe 'Single instance' {
    It 'second instance gets null until the first ends' {
        $name = "Local\DevKurTest$PID"
        $space = [runspacefactory]::CreateRunspace()
        $space.ThreadOptions = 'ReuseThread' # The owning thread must stay alive, or the mutex counts as abandoned.
        $space.Open()
        $other = [powershell]::Create()
        $other.Runspace = $space
        [void]$other.AddScript({ param($n) $m = New-Object Threading.Mutex($false, $n); [void]$m.WaitOne(); $m })
        [void]$other.AddArgument($name)
        $held = $other.Invoke()[0]
        Enter-DevKurSingleInstance $name | Should -BeNullOrEmpty
        $other.Runspace.Close(); $other.Dispose(); $held.Dispose()
        $mine = Enter-DevKurSingleInstance "$name-free"
        $mine | Should -BeOfType [Threading.Mutex]
        $mine.ReleaseMutex(); $mine.Dispose()
    }
}

Describe 'winget setup' {
    BeforeEach { $script:steps = New-Object System.Collections.Generic.List[string] }

    It 'returns existing winget without repairing' {
        Mock Find-DevKurWinget { 'C:\winget.exe' }
        Mock Register-DevKurWinget {}
        Mock Repair-DevKurWinget {}
        Initialize-DevKurWinget {} | Should -BeExactly 'C:\winget.exe'
        Should -Invoke Register-DevKurWinget -Times 0
        Should -Invoke Repair-DevKurWinget -Times 0
    }
    It 'stops after registering when that is enough' {
        Mock Find-DevKurWinget { if ($script:steps.Count) { 'C:\winget.exe' } }
        Mock Register-DevKurWinget { $script:steps.Add('register') }
        Mock Repair-DevKurWinget { $script:steps.Add('repair') }
        Initialize-DevKurWinget {} | Should -BeExactly 'C:\winget.exe'
        $script:steps | Should -Be 'register'
    }
    It 'tries register, then repair, then throws WingetMissing' {
        Mock Find-DevKurWinget {}
        Mock Register-DevKurWinget { $script:steps.Add('register'); throw 'no package' }
        Mock Repair-DevKurWinget { $script:steps.Add('repair'); throw 'no network' }
        $script:notes = New-Object System.Collections.Generic.List[string]
        { Initialize-DevKurWinget { param($m) $script:notes.Add($m) } } | Should -Throw 'WingetMissing'
        $script:steps | Should -Be 'register', 'repair'
        ($script:notes -join '|') | Should -Match 'no package.*no network'
    }
    It 'finds the real winget on this machine' {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Set-ItResult -Skipped -Because 'winget is not installed here' }
        Find-DevKurWinget | Should -Match 'winget'
    }
}
