# Turns the audit result into one open GitHub issue: edits it if it exists, otherwise creates it.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$AuditJson, [string]$GhPath = 'gh', [string]$BodyPath = 'body.md')

$ErrorActionPreference = 'Stop'
$title = 'Catalog needs an update'
$found = $AuditJson | ConvertFrom-Json
if (@($found.Missing).Count + @($found.NewMajor).Count -eq 0) { return }

$lines = @('The weekly audit found catalog entries that need attention.', '')
$lines += $found.Missing | ForEach-Object { "- ``$_`` is no longer in winget" }
$lines += $found.NewMajor | ForEach-Object { "- ``$($_.Id)`` has a newer major version: ``$($_.Next)``" }
Set-Content -LiteralPath $BodyPath -Value $lines -Encoding ASCII

$answer = & $GhPath issue list --state open --limit 200 --json 'number,title'
if ($LASTEXITCODE -ne 0) { throw 'gh issue list failed' }
# Assigned first: Windows PowerShell pipes a JSON array on as one single object.
$issues = $answer | Out-String | ConvertFrom-Json
$open = $issues | Where-Object title -EQ $title | Select-Object -First 1
if ($open) { [void](& $GhPath issue edit $open.number --body-file $BodyPath) }
else { [void](& $GhPath issue create --title $title --body-file $BodyPath) }
if ($LASTEXITCODE -ne 0) { throw 'gh could not save the issue' }
