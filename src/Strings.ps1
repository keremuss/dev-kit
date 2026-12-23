function Resolve-DevKitLanguage([string]$Culture) { if ($Culture -match '\Atr\b') { 'tr' } else { 'en' } }

function Read-DevKitStrings([ValidateSet('tr', 'en')][string]$Language) {
    $data = $(if ($Language -eq 'tr') { $DevKitStringsTr } else { $DevKitStringsEn }) | ConvertFrom-Json
    $table = @{}
    foreach ($property in $data.PSObject.Properties) { $table[$property.Name] = $property.Value }
    $table
}

function Set-DevKitLanguage([string]$Language) {
    $script:DevKitText = Read-DevKitStrings $Language
    $script:DevKitLanguage = $Language
}

function Get-DevKitText {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Key, [object[]]$Values)

    if (-not $script:DevKitText) { Set-DevKitLanguage (Resolve-DevKitLanguage (Get-UICulture).Name) }
    if (-not $script:DevKitText.ContainsKey($Key)) { throw "Missing text: $Key" }
    $text = $script:DevKitText[$Key]
    if ($PSBoundParameters.ContainsKey('Values')) { $text -f $Values } else { $text }
}
