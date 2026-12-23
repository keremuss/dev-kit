BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
}

Describe 'Log' {
    It 'keeps the newest 10 logs' {
        $dir = Join-Path $TestDrive 'logs'
        [void](New-Item -ItemType Directory $dir)
        1..12 | ForEach-Object { Set-Content (Join-Path $dir ('devkit-20200101-0000{0:00}-1.log' -f $_)) 'x' }
        Set-Content (Join-Path $dir 'notes.txt') 'mine'
        $new = New-DevKitLog $dir
        $left = @(Get-ChildItem $dir -Filter 'devkit-*.log')
        $left.Count | Should -Be 10
        $left.FullName | Should -Contain $new
        $left.Name | Should -Not -Contain 'devkit-20200101-000003-1.log'
        Join-Path $dir 'notes.txt' | Should -Exist
    }
    It 'writes one JSON object per line with UTC time and run id' {
        $path = New-DevKitLog (Join-Path $TestDrive 'json')
        Write-DevKitLog $path INFO 'first' @{ app = 'git' }
        Write-DevKitLog $path ERROR "two`nlines"
        $rows = @(Get-Content $path -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json })
        $rows.Count | Should -Be 2
        $rows[0].app | Should -Be 'git'
        $rows[0].run | Should -Be ([IO.Path]::GetFileNameWithoutExtension($path))
        $rows[1].level | Should -Be 'ERROR'
        (Get-Content $path -TotalCount 1) | Should -Match '"time":"\d{4}-\d\d-\d\dT[\d:.]+Z"'
    }
    It 'hides the user profile path' {
        $path = New-DevKitLog (Join-Path $TestDrive 'pii')
        Write-DevKitLog $path INFO "in $env:USERPROFILE\x" @{ output = "$env:USERPROFILE\y" }
        $row = Get-Content $path | ConvertFrom-Json
        $row.message | Should -BeExactly 'in %USERPROFILE%\x'
        $row.output | Should -BeExactly '%USERPROFILE%\y'
    }
}
