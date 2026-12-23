BeforeAll {
    $script = "$PSScriptRoot/../tools/Update-CatalogIssue.ps1"
    $gh = (Resolve-Path "$PSScriptRoot/fixtures/fake-gh.cmd").Path
    $found = '{"Missing":["Git.Git"],"NewMajor":[{"Id":"Python.Python.3.15","Next":"Python.Python.3.16"}]}'
    $env:FAKE_LOG = Join-Path $TestDrive 'calls.txt'
    $env:FAKE_ISSUES = Join-Path $TestDrive 'issues.json'
    $body = Join-Path $TestDrive 'body.md'
    function Invoke-Update([string]$Issues, [string]$Audit = $found) {
        Remove-Item $env:FAKE_LOG, $body -ErrorAction SilentlyContinue
        Set-Content $env:FAKE_ISSUES $Issues -Encoding ASCII
        & $script -AuditJson $Audit -GhPath $gh -BodyPath $body
        @(if (Test-Path $env:FAKE_LOG) { Get-Content $env:FAKE_LOG })
    }
}

Describe 'Catalog issue' {
    It 'updates the open issue instead of opening another' {
        $calls = Invoke-Update '[{"number":3,"title":"Other"},{"number":7,"title":"Catalog needs an update"}]'
        $calls[-1] | Should -BeLike 'issue edit 7 --body-file*'
        $calls | Should -Not -BeLike 'issue create*'
        Get-Content $body -Raw | Should -Match 'Git\.Git[\s\S]*Python\.Python\.3\.16'
    }
    It 'opens an issue when there is none' { (Invoke-Update '[]')[-1] | Should -BeLike 'issue create*' }
    It 'stays quiet when nothing was found' { @(Invoke-Update '[]' '{"Missing":[],"NewMajor":[]}').Count | Should -Be 0 }
}
