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
    It 'refuses non-ASCII source' {
        $copy = Join-Path $TestDrive 'repo'
        [void](New-Item -ItemType Directory $copy)
        Copy-Item "$PSScriptRoot/../build.ps1", "$PSScriptRoot/../catalog.json" $copy
        Copy-Item "$PSScriptRoot/../src" $copy -Recurse
        [IO.File]::WriteAllText("$copy/src/Bad.ps1", '# ' + [char]0x131)
        { & "$copy/build.ps1" } | Should -Throw 'Non-ASCII*'
    }
}
