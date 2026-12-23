BeforeAll {
    $tool = "$PSScriptRoot/../tools/Get-ChangedApps.ps1"
    function Save-Catalog($Name, $Apps) {
        $path = Join-Path $TestDrive $Name
        @{ version = 1; apps = @($Apps) } | ConvertTo-Json -Depth 4 | Set-Content $path -Encoding UTF8
        $path
    }
    $old = Save-Catalog 'old.json' @(@{ id = 'a'; wingetId = 'A.A'; name = 'A' }, @{ id = 'b'; wingetId = 'B.1'; name = 'B' })
}

Describe 'Changed apps' {
    It 'lists new apps and apps with another package, not renamed ones' {
        $new = Save-Catalog 'new.json' @(@{ id = 'a'; wingetId = 'A.A'; name = 'Renamed' }, @{ id = 'b'; wingetId = 'B.2'; name = 'B' }, @{ id = 'c'; wingetId = 'C.C'; name = 'C' })
        & $tool -OldPath $old -NewPath $new | Should -BeExactly '["b","c"]'
    }
    It 'prints a list even for one app' {
        $new = Save-Catalog 'one.json' @(@{ id = 'c'; wingetId = 'C.C'; name = 'C' })
        & $tool -OldPath $old -NewPath $new | Should -BeExactly '["c"]'
    }
    It 'prints an empty list when nothing changed' { & $tool -OldPath $old -NewPath $old | Should -BeExactly '[]' }
}
