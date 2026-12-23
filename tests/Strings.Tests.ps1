BeforeDiscovery {
    $keys = @(
        'Waiting', 'Installing', 'Slow', 'Installed', 'AlreadyCurrent', 'NeedsReboot', 'Failed', 'Stopped' | ForEach-Object { "status.$_" }
        'Download', 'Network', 'Busy', 'RebootFirst', 'InUse', 'DiskFull', 'Security', 'NotFound', 'Policy', 'Cancelled', 'Unknown' | ForEach-Object { "reason.$_" }
        'editors', 'languages', 'terminal', 'cloud', 'network', 'ai', 'databases', 'daily' | ForEach-Object { "category.$_" }
        'reboot', 'defaultPassword', 'noPassword' | ForEach-Object { "note.$_" }
        'InvalidUserName', 'InvalidList', 'ListNotFound', 'Network', 'WingetMissing', 'Clipboard', 'Unexpected' | ForEach-Object { "error.$_" }
    )
}
BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
    $tr = Read-DevKitStrings tr
    $en = Read-DevKitStrings en
}

Describe 'Strings' {
    It 'has the same keys in tr and en' { ($tr.Keys | Sort-Object) | Should -Be ($en.Keys | Sort-Object) }
    It 'uses the same placeholders in tr and en' {
        foreach ($key in $en.Keys) {
            $a = [regex]::Matches($tr[$key], '\{\d\}').Value | Sort-Object -Unique
            $b = [regex]::Matches($en[$key], '\{\d\}').Value | Sort-Object -Unique
            "$key $a" | Should -Be "$key $b"
        }
    }
    It 'has <_>' -ForEach $keys { $en[$_] | Should -Not -BeNullOrEmpty }
    It 'covers every installer reason and catalog note' {
        $DevKitExitCodes | Where-Object Reason | ForEach-Object { $en.ContainsKey("reason.$($_.Reason)") | Should -BeTrue }
        Get-DevKitCatalog | Where-Object note | ForEach-Object { $en.ContainsKey("note.$($_.note)") | Should -BeTrue }
    }
    It 'has every key the code asks for' {
        $asked = [regex]::Matches([IO.File]::ReadAllText("$PSScriptRoot/../dist/devkit.ps1"), "Get-DevKitText '([\w.]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
        $asked.Count | Should -BeGreaterThan 10
        foreach ($key in $asked) { $en.ContainsKey($key) | Should -BeTrue -Because $key }
    }
    It 'survives the ASCII build' { $tr['install'] | Should -BeExactly 'Kur'; $tr['category.editors'] | Should -BeExactly ('Edit' + [char]0xF6 + 'rler') }
    It 'throws on a missing key' { { Get-DevKitText 'no.such.key' } | Should -Throw '*no.such.key*' }
    It 'fills values' { Set-DevKitLanguage en; Get-DevKitText 'count' 3 | Should -Match '3' }
    It 'picks <want> for <culture>' -ForEach @(@{culture = 'tr-TR'; want = 'tr' }, @{culture = 'de-DE'; want = 'en' }) {
        Resolve-DevKitLanguage $culture | Should -Be $want
    }
}
