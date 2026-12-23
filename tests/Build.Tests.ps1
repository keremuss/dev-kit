BeforeAll {
    $dist = (Resolve-Path "$PSScriptRoot/../dist/devkit.ps1").Path
    $bytes = [IO.File]::ReadAllBytes($dist)
}

Describe 'Built file' {
    It 'is pure ASCII without BOM' { @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0 }
    It 'parses' {
        $e = $null
        [void][Management.Automation.Language.Parser]::ParseFile($dist, [ref]$null, [ref]$e)
        $e.Count | Should -Be 0
    }
    It 'builds when started directly with -File' {
        $copy = Join-Path $TestDrive 'direct'
        [void](New-Item -ItemType Directory $copy)
        Copy-Item "$PSScriptRoot/../build.ps1", "$PSScriptRoot/../catalog.json" $copy
        Copy-Item "$PSScriptRoot/../src" $copy -Recurse
        [void](& powershell -NoProfile -ExecutionPolicy Bypass -File "$copy/build.ps1")
        "$copy/dist/devkit.ps1" | Should -Exist
    }
    It 'restarts the same release with administrator rights, not the latest one' {
        $file = Join-Path $TestDrive 'release.ps1'
        [void](& "$PSScriptRoot/../build.ps1" -OutFile $file -Version 'v1.2.0-rc.1')
        $env:DEVKIT_NO_START = '1'
        . $file
        Get-DevKitElevationCommand '' 'S-1-5-21-1' | Should -Match ([regex]::Escape('irm https://github.com/keremuss/dev-kit/releases/download/v1.2.0-rc.1/devkit.ps1 | iex'))
        Add-Type -AssemblyName PresentationFramework
        (New-DevKitWindow (Get-DevKitCatalog)).Window.Title | Should -Be 'DevKit v1.2.0-rc.1'
    }
    It 'refuses a version that is not a release tag' {
        { & "$PSScriptRoot/../build.ps1" -OutFile (Join-Path $TestDrive 'bad.ps1') -Version "v1'; calc" } | Should -Throw 'Not a version tag*'
    }
    It 'refuses non-ASCII source' {
        $copy = Join-Path $TestDrive 'repo'
        [void](New-Item -ItemType Directory $copy)
        Copy-Item "$PSScriptRoot/../build.ps1", "$PSScriptRoot/../catalog.json" $copy
        Copy-Item "$PSScriptRoot/../src" $copy -Recurse
        [IO.File]::WriteAllText("$copy/src/Bad.ps1", '# ' + [char]0x131)
        { & "$copy/build.ps1" } | Should -Throw 'Non-ASCII*'
    }
}
