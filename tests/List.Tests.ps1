BeforeAll {
    $env:DEVKUR_NO_START = '1'
    . "$PSScriptRoot/../dist/devkur.ps1"
    $catalog = Get-DevKurCatalog
}

Describe 'User name' {
    It 'accepts "<t>"' -ForEach @(@{t = ' @ali '; r = 'ali' }, @{t = 'a-b9'; r = 'a-b9' }) {
        Resolve-DevKurUserName $t | Should -BeExactly $r
    }
    It 'rejects "<_>"' -ForEach '', '-a', 'a-', 'a--b', 'a/b', '../x', 'https://github.com/ali', ('a' * 40) {
        { Resolve-DevKurUserName $_ } | Should -Throw 'InvalidUserName'
    }
}

Describe 'List format' {
    It 'selects known, reports unknown, dedupes, ignores case and BOM' {
        $r = ConvertFrom-DevKurList ([char]0xFEFF + '{"version":1,"apps":["git","GIT","vscode","nope"]}') $catalog
        $r.Selected | Should -Be @('git', 'vscode')
        $r.Skipped | Should -Be @('nope')
    }
    It 'accepts an empty list' {
        $r = ConvertFrom-DevKurList '{"version":1,"apps":[]}' $catalog
        $r.Selected.Count | Should -Be 0
        $r.Skipped.Count | Should -Be 0
    }
    It 'cleans skipped names for display' {
        $r = ConvertFrom-DevKurList ('{"version":1,"apps":["x\n\u202e' + ('y' * 60) + '"]}') $catalog
        $r.Skipped[0] | Should -BeExactly ('x' + ('y' * 39))
    }
    It 'rejects <why>' -ForEach @(
        @{why = 'not json'; j = '<html>' }, @{why = 'empty text'; j = '' }, @{why = 'version'; j = '{"version":2,"apps":[]}' },
        @{why = 'apps missing'; j = '{"version":1}' }, @{why = 'root array'; j = '[1]' },
        @{why = 'apps not array'; j = '{"version":1,"apps":"git"}' }, @{why = 'non-string'; j = '{"version":1,"apps":[{"a":1}]}' },
        @{why = '201 entries'; j = ('{"version":1,"apps":[' + ((1..201 | ForEach-Object { '"a"' }) -join ',') + ']}') },
        @{why = 'over 64 KB'; j = ('{"version":1,"apps":[]}' + ' ' * 65536) }
    ) { { ConvertFrom-DevKurList $j $catalog } | Should -Throw 'InvalidList' }
    It 'round-trips a single app as an array' {
        ConvertTo-DevKurList @('git') | Should -BeExactly '{"version":1,"apps":["git"]}'
    }
}

Describe 'Save url' {
    It 'builds save urls' {
        Get-DevKurSaveUrl ali NoRepo '{}' | Should -BeExactly 'https://github.com/new?name=devkur-list&visibility=public'
        Get-DevKurSaveUrl ali NoFile '{}' | Should -BeExactly 'https://github.com/ali/devkur-list/new/main?filename=devkur.json&value=%7B%7D'
        Get-DevKurSaveUrl ali HasFile '{}' | Should -BeExactly 'https://github.com/ali/devkur-list/edit/main/devkur.json'
    }
}

Describe 'Remote list' {
    It 'reads the list of the given user' {
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = 200; Body = '{"version":1,"apps":["git"]}'; Truncated = $false } } -ParameterFilter { $Url -ceq 'https://raw.githubusercontent.com/ali/devkur-list/HEAD/devkur.json' }
        (Get-DevKurRemoteList '@ali' $catalog).Selected | Should -Be @('git')
    }
    It 'maps status <s> to <e>' -ForEach @(@{s = 404; e = 'ListNotFound' }, @{s = 500; e = 'Network' }, @{s = 429; e = 'Network' }) {
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = $s; Body = ''; Truncated = $false } }
        { Get-DevKurRemoteList ali $catalog } | Should -Throw $e
    }
    It 'rejects a truncated body' {
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = 200; Body = '{"version":1,"apps":[]}'; Truncated = $true } }
        { Get-DevKurRemoteList ali $catalog } | Should -Throw 'InvalidList'
    }
    It 'does not touch the network for a bad name' {
        Mock Invoke-DevKurHttp {}
        { Get-DevKurRemoteList 'a/b' $catalog } | Should -Throw 'InvalidUserName'
        Should -Invoke Invoke-DevKurHttp -Times 0
    }
    It 'reports <want> for repo <repo> and file <file>' -ForEach @(
        @{repo = 404; file = 404; want = 'NoRepo' }, @{repo = 200; file = 404; want = 'NoFile' }, @{repo = 200; file = 200; want = 'HasFile' }
    ) {
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = $repo; Body = ''; Truncated = $false } } -ParameterFilter { $Url -like 'https://github.com/*' }
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = $file; Body = ''; Truncated = $false } } -ParameterFilter { $Url -like 'https://raw*' }
        Get-DevKurRemoteState ali | Should -BeExactly $want
    }
    It 'does not guess the state when GitHub is failing' {
        Mock Invoke-DevKurHttp { [pscustomobject]@{Status = 503; Body = ''; Truncated = $false } }
        { Get-DevKurRemoteState ali } | Should -Throw 'Network'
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
                        if ($path -eq '/missing') { $c.Response.StatusCode = 404 }
                        $text = if ($path -eq '/big') { 'x' * 70000 } else { [char]0x131 + 'ok' }
                        $b = [Text.Encoding]::UTF8.GetBytes($text)
                        $c.Response.OutputStream.Write($b, 0, $b.Length)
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
        $r = Invoke-DevKurHttp "$base/ok"
        $r.Status | Should -Be 200
        $r.Body | Should -BeExactly ([char]0x131 + 'ok')
        $r.Truncated | Should -BeFalse
    }
    It 'returns 404 as a status' { (Invoke-DevKurHttp "$base/missing").Status | Should -Be 404 }
    It 'stops reading an oversized body' { (Invoke-DevKurHttp "$base/big").Truncated | Should -BeTrue }
    It 'times out' { { Invoke-DevKurHttp "$base/hang" -TimeoutSeconds 1 } | Should -Throw 'Network' }
}
