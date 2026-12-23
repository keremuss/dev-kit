$DevKitCategories = @('editors', 'languages', 'terminal', 'cloud', 'network', 'ai', 'databases', 'daily')

function Test-DevKitAppId([object]$Id) { $Id -is [string] -and $Id -cmatch '\A[a-z0-9][a-z0-9-]{0,39}\z' }

function ConvertFrom-DevKitCatalog {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Json)

    try { $data = $Json | ConvertFrom-Json } catch { throw 'InvalidCatalog: not JSON' }
    if ($data.version -ne 1) { throw 'InvalidCatalog: version' }
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $apps = foreach ($app in $data.apps) {
        if (-not (Test-DevKitAppId $app.id)) { throw "InvalidCatalog: id '$($app.id)'" }
        if (-not $seen.Add($app.id)) { throw "InvalidCatalog: duplicate id '$($app.id)'" }
        if ([string]::IsNullOrWhiteSpace($app.name)) { throw "InvalidCatalog: name of '$($app.id)'" }
        if ($app.category -cnotin $DevKitCategories) { throw "InvalidCatalog: category of '$($app.id)'" }
        # This value reaches a command line, so nothing but identifier characters may pass.
        if ($app.wingetId -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.+_-]{0,127}\z') { throw "InvalidCatalog: wingetId of '$($app.id)'" }
        [pscustomobject]@{
            id = $app.id; name = $app.name; category = $app.category
            wingetId = $app.wingetId; note = [string]$app.note; track = $app.track
        }
    }
    $apps
}

function Get-DevKitCatalog { ConvertFrom-DevKitCatalog $DevKitCatalogJson }
