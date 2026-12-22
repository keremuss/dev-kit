BeforeAll {
    $script = "$PSScriptRoot/../tools/Test-CatalogIds.ps1"
    $fake = (Resolve-Path "$PSScriptRoot/fixtures/fake-winget.cmd").Path
    $file = Join-Path $TestDrive 'catalog.json'
    Set-Content $file '{"version":1,"apps":[{"id":"git","wingetId":"Git.Git"},{"id":"python","wingetId":"Python.Python.3.15","track":{"prefix":"Python.Python.3.","current":15,"suffix":"","step":1}}]}'
    function Invoke-Audit([int[]]$Codes) {
        $env:FAKE_LOG = Join-Path $TestDrive 'calls.txt'
        $env:FAKE_CODES = Join-Path $TestDrive 'codes.txt'
        Remove-Item $env:FAKE_LOG -ErrorAction SilentlyContinue
        [IO.File]::WriteAllLines($env:FAKE_CODES, [string[]]$Codes)
        & $script -WingetPath $fake -CatalogPath $file | ConvertFrom-Json
    }
}

Describe 'Catalog audit' {
    It 'reports a missing id and a new major version' {
        $r = Invoke-Audit 0x8A150014, 0, 0
        $r.Missing | Should -Be 'Git.Git'
        $r.NewMajor.Id | Should -Be 'Python.Python.3.15'
        $r.NewMajor.Next | Should -Be 'Python.Python.3.16'
        Get-Content $env:FAKE_LOG | Select-Object -Last 1 | Should -BeLike 'show --id Python.Python.3.16 --exact *'
    }
    It 'is quiet when all is current' {
        $r = Invoke-Audit 0, 0, 0x8A150014
        @($r.Missing).Count | Should -Be 0
        @($r.NewMajor).Count | Should -Be 0
    }
    It 'fails instead of reporting apps as missing when winget is broken' {
        { Invoke-Audit 0x8A150045, 0, 0 } | Should -Throw '*0x8A150045*'
    }
}
