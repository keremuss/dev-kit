BeforeAll {
    $env:DEVKIT_NO_START = '1'
    . "$PSScriptRoot/../dist/devkit.ps1"
    $catalog = Get-DevKitCatalog
}

Describe 'User name' {
    It 'accepts "<t>"' -ForEach @(@{t = ' @ali '; r = 'ali' }, @{t = 'a-b9'; r = 'a-b9' }) {
        Resolve-DevKitUserName $t | Should -BeExactly $r
    }
    It 'rejects "<_>"' -ForEach '', '-a', 'a-', 'a--b', 'a/b', '../x', 'https://github.com/ali', ('a' * 40) {
        { Resolve-DevKitUserName $_ } | Should -Throw 'InvalidUserName'
    }
}

Describe 'List format' {
    It 'selects known, reports unknown, dedupes, ignores case and BOM' {
        $r = ConvertFrom-DevKitList ([char]0xFEFF + '{"version":1,"apps":["git","GIT","vscode","nope"]}') $catalog
        $r.Selected | Should -Be @('git', 'vscode')
        $r.Skipped | Should -Be @('nope')
    }
    It 'accepts an empty list' {
        $r = ConvertFrom-DevKitList '{"version":1,"apps":[]}' $catalog
        $r.Selected.Count | Should -Be 0
        $r.Skipped.Count | Should -Be 0
    }
    It 'cleans skipped names for display' {
        $r = ConvertFrom-DevKitList ('{"version":1,"apps":["x\n\u202e' + ('y' * 60) + '"]}') $catalog
        $r.Skipped[0] | Should -BeExactly ('x' + ('y' * 39))
    }
    It 'rejects <why>' -ForEach @(
        @{why = 'not json'; j = '<html>' }, @{why = 'empty text'; j = '' }, @{why = 'version'; j = '{"version":2,"apps":[]}' },
        @{why = 'apps missing'; j = '{"version":1}' }, @{why = 'root array'; j = '[1]' },
        @{why = 'apps not array'; j = '{"version":1,"apps":"git"}' }, @{why = 'non-string'; j = '{"version":1,"apps":[{"a":1}]}' },
        @{why = '201 entries'; j = ('{"version":1,"apps":[' + ((1..201 | ForEach-Object { '"a"' }) -join ',') + ']}') },
        @{why = 'over 64 KB'; j = ('{"version":1,"apps":[]}' + ' ' * 65536) }
    ) { { ConvertFrom-DevKitList $j $catalog } | Should -Throw 'InvalidList' }
    It 'round-trips a single app as an array' {
        ConvertTo-DevKitList @('git') | Should -BeExactly '{"version":1,"apps":["git"]}'
    }
}

Describe 'Save url' {
    It 'builds save urls' {
        Get-DevKitSaveUrl ali NoRepo '{}' | Should -BeExactly 'https://github.com/new?name=devkit-list&visibility=public'
        Get-DevKitSaveUrl ali NoFile '{}' | Should -BeExactly 'https://github.com/ali/devkit-list/new/main?filename=devkit.json&value=%7B%7D'
        Get-DevKitSaveUrl ali HasFile '{}' | Should -BeExactly 'https://github.com/ali/devkit-list/edit/main/devkit.json'
    }
}

Describe 'Remote list' {
    It 'reads the list of the given user' {
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = 200; Body = '{"version":1,"apps":["git"]}'; Truncated = $false } } -ParameterFilter { $Url -ceq 'https://raw.githubusercontent.com/ali/devkit-list/HEAD/devkit.json' }
        (Get-DevKitRemoteList '@ali' $catalog).Selected | Should -Be @('git')
    }
    It 'maps status <s> to <e>' -ForEach @(@{s = 404; e = 'ListNotFound' }, @{s = 500; e = 'Network' }, @{s = 429; e = 'Network' }) {
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = $s; Body = ''; Truncated = $false } }
        { Get-DevKitRemoteList ali $catalog } | Should -Throw $e
    }
    It 'rejects a truncated body' {
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = 200; Body = '{"version":1,"apps":[]}'; Truncated = $true } }
        { Get-DevKitRemoteList ali $catalog } | Should -Throw 'InvalidList'
    }
    It 'does not touch the network for a bad name' {
        Mock Invoke-DevKitHttp {}
        { Get-DevKitRemoteList 'a/b' $catalog } | Should -Throw 'InvalidUserName'
        Should -Invoke Invoke-DevKitHttp -Times 0
    }
    It 'reports <want> for repo <repo> and file <file>' -ForEach @(
        @{repo = 404; file = 404; want = 'NoRepo' }, @{repo = 200; file = 404; want = 'NoFile' }, @{repo = 200; file = 200; want = 'HasFile' }
    ) {
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = $repo; Body = ''; Truncated = $false } } -ParameterFilter { $Url -like 'https://github.com/*' }
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = $file; Body = ''; Truncated = $false } } -ParameterFilter { $Url -like 'https://raw*' }
        Get-DevKitRemoteState ali | Should -BeExactly $want
    }
    It 'does not guess the state when GitHub is failing' {
        Mock Invoke-DevKitHttp { [pscustomobject]@{Status = 503; Body = ''; Truncated = $false } }
        { Get-DevKitRemoteState ali } | Should -Throw 'Network'
    }
}

Describe 'HTTP' {
    BeforeAll {
        $probe = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
        $probe.Start(); $port = $probe.LocalEndpoint.Port; $probe.Stop()
        $listener = New-Object Net.HttpListener
        $listener.Prefixes.Add("http://localhost:$port/")
        $listener.Start()
        $server = [powershell]::Create().AddScript({
                param($l)
                while ($l.IsListening) {
                    try {
                        $c = $l.GetContext()
                        $path = $c.Request.Url.AbsolutePath
                        if ($path -eq '/hang') { continue }
                        if ($path -like '/missing*') { $c.Response.StatusCode = 404 }
                        $text = if ($path -like '*big') { 'x' * 70000 } else { [char]0x131 + 'ok' }
                        $b = [Text.Encoding]::UTF8.GetBytes($text)
                        if ($c.Request.HttpMethod -ne 'HEAD') { $c.Response.OutputStream.Write($b, 0, $b.Length) }
                        $c.Response.Close()
                    }
                    catch { Start-Sleep -Milliseconds 20 }
                }
            }).AddArgument($listener)
        [void]$server.BeginInvoke()
        $base = "http://localhost:$port"
    }
    AfterAll { $listener.Stop(); $server.Dispose() }

    It 'returns status and UTF-8 body' {
        $r = Invoke-DevKitHttp "$base/ok"
        $r.Status | Should -Be 200
        $r.Body | Should -BeExactly ([char]0x131 + 'ok')
        $r.Truncated | Should -BeFalse
    }
    It 'returns 404 as a status' { (Invoke-DevKitHttp "$base/missing").Status | Should -Be 404 }
    It 'stops reading an oversized body' { (Invoke-DevKitHttp "$base/big").Truncated | Should -BeTrue }
    It 'sees that a page is missing even when the error page is large, as on GitHub' {
        Test-DevKitUrlExists "$base/missing-big" | Should -BeFalse
        Test-DevKitUrlExists "$base/ok" | Should -BeTrue
    }
    It 'times out' { { Invoke-DevKitHttp "$base/hang" -TimeoutSeconds 1 } | Should -Throw 'Network' }
}
