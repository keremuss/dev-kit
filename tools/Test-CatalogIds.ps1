# Checks every winget id in the catalog and looks for newer major versions. Prints JSON.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$WingetPath, [string]$CatalogPath)

$ErrorActionPreference = 'Stop'
if (-not $CatalogPath) { $CatalogPath = Join-Path (Split-Path $PSScriptRoot) 'catalog.json' }
$notFound = 0x8A150014

function Test-Id([string]$Id) {
    [void](& $WingetPath show --id $Id --exact --source winget --accept-source-agreements --disable-interactivity)
    if ($LASTEXITCODE -eq 0) { return $true }
    if ($LASTEXITCODE -eq $notFound) { return $false }
    throw ('winget failed for {0}: 0x{1:X8}' -f $Id, $LASTEXITCODE)
}

$apps = (Get-Content $CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json).apps
$missing = @(foreach ($app in $apps) { if (-not (Test-Id $app.wingetId)) { $app.wingetId } })
$newMajor = @(foreach ($app in $apps | Where-Object track) {
        $next = "$($app.track.prefix)$($app.track.current + $app.track.step)$($app.track.suffix)"
        if (Test-Id $next) { [pscustomobject]@{ Id = $app.wingetId; Next = $next } }
    })
[pscustomobject]@{ Missing = $missing; NewMajor = $newMajor } | ConvertTo-Json -Depth 3
