# Case-insensitive matching follows the user's culture. In Turkish, "I" is not the capital of "i".
BeforeAll {
    $dist = (Resolve-Path "$PSScriptRoot/../dist/devkit.ps1").Path
    # A fresh process, because PowerShell caches compiled patterns together with their culture.
    function Invoke-Turkish([string]$Code) {
        $file = Join-Path $TestDrive "$([guid]::NewGuid()).ps1"
        $text = "[Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'`n`$env:DEVKIT_NO_START = '1'`n. '$dist'`n$Code"
        [IO.File]::WriteAllText($file, $text, [Text.Encoding]::Unicode)
        & powershell -NoProfile -ExecutionPolicy Bypass -File $file
    }
}

Describe 'Turkish culture' {
    It 'accepts user names with a capital I' {
        Invoke-Turkish "'Ismail', 'ALI', 'KIVANC' | ForEach-Object { try { Resolve-DevKitUserName `$_ } catch { `"`$_`" } }" | Should -Be 'Ismail', 'ALI', 'KIVANC'
    }
    It 'rejects letters GitHub does not allow' {
        Invoke-Turkish "try { Resolve-DevKitUserName ([char]0x130 + 'smail') } catch { `"`$_`" }" | Should -Be 'InvalidUserName'
    }
    It 'reads upper-case ids' {
        Invoke-Turkish "(ConvertFrom-DevKitList '{`"version`":1,`"apps`":[`"GITHUB-CLI`"]}' (Get-DevKitCatalog)).Selected" | Should -Be 'github-cli'
    }
    It 'hides the profile folder in any case' {
        Invoke-Turkish "`$env:USERPROFILE = 'C:\Users\Ismail'; Hide-DevKitProfile 'c:\users\ismail\x'" | Should -Be '%USERPROFILE%\x'
    }
}
