# Really installs one catalog app with DevKit's own code. Meant for a throwaway machine, such as a CI runner.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Id)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
& "$root/build.ps1"
$env:DEVKIT_NO_START = '1'
. "$root/dist/devkit.ps1"

function Get-Footprint {
    Get-CimInstance Win32_Service | ForEach-Object { "service $($_.Name) ($($_.State), $($_.StartName))" }
    Get-NetTCPConnection -State Listen | ForEach-Object { "port $($_.LocalAddress):$($_.LocalPort)" } | Sort-Object -Unique
}

$app = @(Get-DevKitCatalog | Where-Object id -CEQ $Id)
if ($app.Count -ne 1) { throw "Not in the catalog: $Id" }
$winget = Initialize-DevKitWinget { param($m) Write-Information $m -InformationAction Continue }
$log = New-DevKitLog (Join-Path ([IO.Path]::GetTempPath()) 'devkit-real-install')
# CI machines come with some of the apps. Remove those first, or the installation proves nothing.
& $winget list --id $app[0].wingetId --exact --accept-source-agreements --disable-interactivity | Out-Null
if ($LASTEXITCODE -eq 0) {
    & $winget uninstall --id $app[0].wingetId --exact --silent --accept-source-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw 'The copy that came with this machine could not be removed.' }
}
$before = @(Get-Footprint)
$events = New-Object System.Collections.Generic.List[object]
Invoke-DevKitInstall -Apps $app -WingetPath $winget -LogPath $log -Control @{ StopRequested = $false } -OnEvent { param($e) $events.Add($e) }
Get-Content $log
# A server that starts by itself may need a password note in the catalog.
Get-Footprint | Where-Object { $before -notcontains $_ -and $_ -match "^port|$([regex]::Escape($Id))|sql|maria|mongo" } | ForEach-Object { "NEW $_" }
$last = $events[$events.Count - 1]
"RESULT $Id $($last.Status) $($last.Reason)"
if ($last.Status -notin 'Installed', 'NeedsReboot') { exit 1 }
exit 0 # Otherwise the exit code of 'winget list' above would count as the result.
