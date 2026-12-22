BeforeAll {
    $env:DEVKUR_NO_START = '1'
    . "$PSScriptRoot/../dist/devkur.ps1"
}

Describe 'Catalog' {
    It 'has 30 apps with unique ids' {
        $c = Get-DevKurCatalog
        $c.Count | Should -Be 30
        ($c.id | Sort-Object -Unique).Count | Should -Be 30
    }
    It 'tracks match wingetId' {
        $tracked = @(Get-DevKurCatalog | Where-Object track)
        $tracked.Count | Should -Be 4
        $tracked | ForEach-Object { "$($_.track.prefix)$($_.track.current)$($_.track.suffix)" | Should -BeExactly $_.wingetId }
    }
    It 'returns a one-app catalog as an array' {
        $c = ConvertFrom-DevKurCatalog '{"version":1,"apps":[{"id":"a","name":"x","category":"tools","wingetId":"A.B"}]}'
        , $c | Should -BeOfType [array]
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
        { ConvertFrom-DevKurCatalog $json } | Should -Throw 'InvalidCatalog*'
    }
}
