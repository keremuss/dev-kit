function Test-DevKitSupported([version]$Os) { $Os -ge [version]'10.0.17763' }

function Test-DevKitElevated {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-DevKitSid { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }

# Text for the elevated powershell -Command. Contains no double quotes, so it can be wrapped in them.
function Get-DevKitElevationCommand {
    [CmdletBinding()]
    param([string]$ScriptPath, [string]$OriginSid)

    if ($OriginSid -notmatch '\AS-1-[0-9-]+\z') { throw 'InvalidSid' }
    $run = if ($ScriptPath) { "& '$($ScriptPath.Replace("'", "''"))'" } else {
        # The elevated console is hidden, so a failed download needs its own message.
        "try { irm $DevKitScriptUrl | iex } catch { Add-Type -AssemblyName PresentationFramework; [void][Windows.MessageBox]::Show([string]`$_, 'DevKit') }"
    }
    "`$DevKitOriginSid='$OriginSid'; $run"
}

function Start-DevKitElevated([string]$ScriptPath) {
    $command = Get-DevKitElevationCommand $ScriptPath (Get-DevKitSid)
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ErrorAction Stop -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -Command `"$command`""
}

# True when the permission prompt was answered with a different account than the one that started DevKit.
function Test-DevKitAccountChanged([string]$OriginSid) { [bool]$OriginSid -and $OriginSid -ne (Get-DevKitSid) }

function Enter-DevKitSingleInstance([string]$Name = 'Global\DevKit') {
    try { $mutex = New-Object Threading.Mutex($false, $Name) }
    catch [UnauthorizedAccessException] { return $null } # Held by another account.
    try { $owned = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $owned = $true } # The previous copy crashed.
    if ($owned) { return $mutex }
    $mutex.Dispose()
    $null
}

# A second start uses this signal to ask the open window to come forward.
function New-DevKitShowSignal([string]$Name = 'Global\DevKitShow') {
    New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, $Name)
}

function Send-DevKitShowSignal([string]$Name = 'Global\DevKitShow') {
    try { $signal = [Threading.EventWaitHandle]::OpenExisting($Name) } catch { return $false } # Not there, or another account's.
    try { $signal.Set() } finally { $signal.Dispose() }
}

# Versions before 1.4 do not know --disable-interactivity, so every install would fail.
function Find-DevKitWinget {
    $candidates = @(Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | ForEach-Object Source)
    $candidates += Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    foreach ($path in $candidates) {
        try {
            $version = & $path --version 2>$null
            if ($LASTEXITCODE -eq 0 -and "$version" -match '^v(\d+\.\d+)' -and [version]$Matches[1] -ge [version]'1.4') { return $path }
        }
        catch { Write-Verbose "winget is not usable at ${path}: $_" }
    }
}

function Register-DevKitWinget {
    Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop
}

function Repair-DevKitWinget {
    [void](Install-PackageProvider NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force -ErrorAction Stop)
    Install-Module Microsoft.WinGet.Client -Repository PSGallery -Scope CurrentUser -Force -ErrorAction Stop
    Import-Module Microsoft.WinGet.Client -ErrorAction Stop
    [void](Repair-WinGetPackageManager -Latest -ErrorAction Stop)
}

# A freshly formatted Windows often has winget on disk but not registered yet.
function Initialize-DevKitWinget {
    [CmdletBinding()]
    param([scriptblock]$OnStatus)

    $path = Find-DevKitWinget
    if ($path) { return $path }
    foreach ($step in 'Register-DevKitWinget', 'Repair-DevKitWinget') {
        [void](& $OnStatus $step)
        try { & $step } catch { [void](& $OnStatus "$step failed: $($_.Exception.Message)") }
        $path = Find-DevKitWinget
        if ($path) { return $path }
    }
    throw 'WingetMissing'
}
