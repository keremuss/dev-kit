function New-DevKurLog {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory)

    [void](New-Item -ItemType Directory -Force $Directory)
    $path = Join-Path $Directory ('devkur-{0:yyyyMMdd-HHmmss}-{1}.log' -f [DateTime]::UtcNow, $PID)
    [IO.File]::AppendAllText($path, '')
    Get-ChildItem $Directory -Filter 'devkur-*.log' |
        Sort-Object Name -Descending |
        Select-Object -Skip $DevKurKeepLogs |
        Remove-Item -Force -ErrorAction SilentlyContinue
    $path
}

function Hide-DevKurProfile([string]$Text) {
    if (-not $env:USERPROFILE) { return $Text }
    [regex]::Replace($Text, [regex]::Escape($env:USERPROFILE), '%USERPROFILE%', 'IgnoreCase')
}

# One JSON object per line. A full disk must not stop an installation, so write errors become warnings.
function Write-DevKurLog {
    [CmdletBinding()]
    param(
        [string]$Path,
        [ValidateSet('DEBUG', 'INFO', 'WARN', 'ERROR')][string]$Level,
        [string]$Message,
        [hashtable]$Data = @{}
    )

    $row = [ordered]@{
        time    = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
        level   = $Level
        run     = [IO.Path]::GetFileNameWithoutExtension($Path)
        message = Hide-DevKurProfile $Message
    }
    foreach ($key in $Data.Keys) {
        $value = $Data[$key]
        $row[$key] = if ($value -is [string]) { Hide-DevKurProfile $value } else { $value }
    }
    try { [IO.File]::AppendAllText($Path, ($row | ConvertTo-Json -Compress) + "`n") }
    catch { Write-Warning "Log write failed: $($_.Exception.Message)" }
}
