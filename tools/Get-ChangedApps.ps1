# Prints the ids that are new or install another package, as a JSON list for a workflow matrix.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OldPath, [Parameter(Mandatory)][string]$NewPath)

$ErrorActionPreference = 'Stop'
$known = @{}
foreach ($app in (Get-Content $OldPath -Raw -Encoding UTF8 | ConvertFrom-Json).apps) { $known[$app.id] = $app.wingetId }
$changed = @((Get-Content $NewPath -Raw -Encoding UTF8 | ConvertFrom-Json).apps | Where-Object { $known[$_.id] -cne $_.wingetId } | ForEach-Object id)
ConvertTo-Json -InputObject $changed -Compress
