BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
}

Describe 'Catalog' {
    It 'keeps every app of v0.1, so saved lists keep working' {
        $ids = (Get-DevKitCatalog).id
        foreach ($id in ('vscode cursor notepadpp jetbrains-toolbox visual-studio neovim node-lts python go rust java dotnet bun git github-cli github-desktop docker windows-terminal powershell postman bruno 7zip powertoys dbeaver postgresql chrome firefox discord slack figma' -split ' ')) { $ids | Should -Contain $id }
    }
    It 'has apps in every category' {
        $used = (Get-DevKitCatalog).category | Sort-Object -Unique
        $used | Should -Be ('ai', 'cloud', 'daily', 'databases', 'editors', 'languages', 'network', 'terminal')
    }
    It 'fits in one saved list' { @(Get-DevKitCatalog).Count | Should -BeLessOrEqual $DevKitMaxListApps }
    It 'tracks match wingetId' {
        $tracked = @(Get-DevKitCatalog | Where-Object track)
        $tracked.Count | Should -BeGreaterThan 3
        $tracked | ForEach-Object { "$($_.track.prefix)$($_.track.current)$($_.track.suffix)" | Should -BeExactly $_.wingetId }
    }
    It 'fills a missing note with empty text' {
        $c = @(ConvertFrom-DevKitCatalog '{"version":1,"apps":[{"id":"a","name":"x","category":"terminal","wingetId":"A.B"}]}')
        $c.Count | Should -Be 1
        $c[0].note | Should -Be ''
    }
    It 'rejects <why>' -ForEach @(
        @{ why = 'bad id'; json = '{"version":1,"apps":[{"id":"A b","name":"x","category":"terminal","wingetId":"A.B"}]}' }
        @{ why = 'bad wingetId'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"terminal","wingetId":"A.B --override x"}]}' }
        @{ why = 'trailing newline in wingetId'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"terminal","wingetId":"A.B\n"}]}' }
        @{ why = 'bad category'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"zzz","wingetId":"A.B"}]}' }
        @{ why = 'missing name'; json = '{"version":1,"apps":[{"id":"a","category":"terminal","wingetId":"A.B"}]}' }
        @{ why = 'wrong version'; json = '{"version":2,"apps":[{"id":"a","name":"x","category":"terminal","wingetId":"A.B"}]}' }
        @{ why = 'duplicate'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"terminal","wingetId":"A.B"},{"id":"a","name":"y","category":"terminal","wingetId":"C.D"}]}' }
    ) {
        { ConvertFrom-DevKitCatalog $json } | Should -Throw 'InvalidCatalog*'
    }
}
