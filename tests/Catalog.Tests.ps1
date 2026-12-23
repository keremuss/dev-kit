BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
}

Describe 'Catalog' {
    It 'has 30 apps with unique ids' {
        $c = Get-DevKitCatalog
        $c.Count | Should -Be 30
        ($c.id | Sort-Object -Unique).Count | Should -Be 30
    }
    It 'tracks match wingetId' {
        $tracked = @(Get-DevKitCatalog | Where-Object track)
        $tracked.Count | Should -Be 4
        $tracked | ForEach-Object { "$($_.track.prefix)$($_.track.current)$($_.track.suffix)" | Should -BeExactly $_.wingetId }
    }
    It 'fills a missing note with empty text' {
        $c = @(ConvertFrom-DevKitCatalog '{"version":1,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B"}]}')
        $c.Count | Should -Be 1
        $c[0].note | Should -Be ''
    }
    It 'rejects <why>' -ForEach @(
        @{ why = 'bad id'; json = '{"version":1,"apps":[{"id":"A b","name":"x","category":"tools","wingetId":"A.B"}]}' }
        @{ why = 'bad wingetId'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B --override x"}]}' }
        @{ why = 'trailing newline in wingetId'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B\n"}]}' }
        @{ why = 'bad category'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"zzz","wingetId":"A.B"}]}' }
        @{ why = 'missing name'; json = '{"version":1,"apps":[{"id":"a","category":"tools","wingetId":"A.B"}]}' }
        @{ why = 'wrong version'; json = '{"version":2,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B"}]}' }
        @{ why = 'duplicate'; json = '{"version":1,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B"},{"id":"a","name":"y","category":"tools","wingetId":"C.D"}]}' }
    ) {
        { ConvertFrom-DevKitCatalog $json } | Should -Throw 'InvalidCatalog*'
    }
}
