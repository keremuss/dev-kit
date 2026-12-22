function Resolve-DevKurUserName {
    [CmdletBinding()]
    param([string]$Text)

    $name = $Text.Trim() -replace '\A@', ''
    # GitHub rule: letters, digits and single inner hyphens, 39 characters at most.
    if ($name.Length -gt 39 -or $name -notmatch '\A[a-z0-9]+(-[a-z0-9]+)*\z') { throw 'InvalidUserName' }
    $name
}

function Format-DevKurUntrusted([string]$Text) {
    $clean = [regex]::Replace($Text, '\p{C}', '')
    $clean.Substring(0, [Math]::Min(40, $clean.Length))
}

function ConvertFrom-DevKurList {
    [CmdletBinding()]
    param([string]$Json, [object[]]$Catalog)

    if ([Text.Encoding]::UTF8.GetByteCount($Json) -gt $DevKurMaxListBytes) { throw 'InvalidList' }
    try { $data = $Json.TrimStart([char]0xFEFF) | ConvertFrom-Json } catch { throw 'InvalidList' }
    if ($data -isnot [pscustomobject] -or $data.version -isnot [int] -or $data.version -ne 1) { throw 'InvalidList' }
    if ($data.apps -isnot [array] -or $data.apps.Count -gt $DevKurMaxListApps) { throw 'InvalidList' }

    $selected = New-Object System.Collections.Generic.List[string]
    $skipped = New-Object System.Collections.Generic.List[string]
    foreach ($entry in $data.apps) {
        if ($entry -isnot [string]) { throw 'InvalidList' }
        $app = $Catalog | Where-Object { $_.id -eq $entry.Trim() } | Select-Object -First 1
        if ($app) {
            if (-not $selected.Contains($app.id)) { $selected.Add($app.id) }
        }
        else {
            $shown = Format-DevKurUntrusted $entry
            if (-not $skipped.Contains($shown)) { $skipped.Add($shown) }
        }
    }
    [pscustomobject]@{ Selected = $selected.ToArray(); Skipped = $skipped.ToArray() }
}

function ConvertTo-DevKurList {
    [CmdletBinding()]
    param([string[]]$Ids)
    [ordered]@{ version = 1; apps = @($Ids) } | ConvertTo-Json -Compress
}

# Returns every HTTP status as data; throws 'Network' only when there is no answer.
function Invoke-DevKurHttp {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Url, [int]$TimeoutSeconds = $DevKurHttpTimeoutSeconds)

    $clock = [Diagnostics.Stopwatch]::StartNew()
    $response = $null
    try {
        $request = [Net.WebRequest]::CreateHttp($Url)
        $request.UserAgent = 'DevKur'
        $request.Timeout = $TimeoutSeconds * 1000
        $request.ReadWriteTimeout = $TimeoutSeconds * 1000
        try { $response = $request.GetResponse() }
        catch {
            $webError = $_.Exception.GetBaseException() -as [Net.WebException]
            if (-not $webError -or -not $webError.Response) { throw }
            $response = $webError.Response
        }
        $stream = $response.GetResponseStream()
        $body = New-Object IO.MemoryStream
        $buffer = New-Object byte[] 8192
        $truncated = $false
        while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $body.Write($buffer, 0, $read)
            if ($body.Length -gt $DevKurMaxListBytes) { $truncated = $true; $request.Abort(); break }
            if ($clock.Elapsed.TotalSeconds -gt $TimeoutSeconds) { throw 'too slow' }
        }
        [pscustomobject]@{
            Status    = [int]$response.StatusCode
            Body      = [Text.Encoding]::UTF8.GetString($body.ToArray())
            Truncated = $truncated
        }
    }
    catch { throw 'Network' }
    finally { if ($response) { $response.Dispose() } }
}

function Get-DevKurListUrl([string]$UserName) {
    "https://raw.githubusercontent.com/$UserName/$DevKurListRepo/HEAD/$DevKurListFile"
}

function Get-DevKurRemoteList {
    [CmdletBinding()]
    param([string]$UserName, [object[]]$Catalog)

    $name = Resolve-DevKurUserName $UserName
    $answer = Invoke-DevKurHttp (Get-DevKurListUrl $name)
    if ($answer.Status -eq 404) { throw 'ListNotFound' }
    if ($answer.Status -ne 200) { throw 'Network' }
    if ($answer.Truncated) { throw 'InvalidList' }
    ConvertFrom-DevKurList $answer.Body $Catalog
}

function Test-DevKurUrlExists([string]$Url) {
    switch ((Invoke-DevKurHttp $Url).Status) {
        200 { $true }
        404 { $false }
        default { throw 'Network' }
    }
}

function Get-DevKurRemoteState {
    [CmdletBinding()]
    param([string]$UserName)

    $name = Resolve-DevKurUserName $UserName
    if (-not (Test-DevKurUrlExists "https://github.com/$name/$DevKurListRepo")) { return 'NoRepo' }
    if (Test-DevKurUrlExists (Get-DevKurListUrl $name)) { 'HasFile' } else { 'NoFile' }
}

function Get-DevKurSaveUrl {
    [CmdletBinding()]
    param([string]$UserName, [ValidateSet('NoRepo', 'NoFile', 'HasFile')][string]$State, [string]$Json)

    $name = Resolve-DevKurUserName $UserName
    $repo = "https://github.com/$name/$DevKurListRepo"
    switch ($State) {
        'NoRepo' { "https://github.com/new?name=$DevKurListRepo&visibility=public" }
        'NoFile' { "$repo/new/main?filename=$DevKurListFile&value=$([Uri]::EscapeDataString($Json))" }
        'HasFile' { "$repo/edit/main/$DevKurListFile" }
    }
}
