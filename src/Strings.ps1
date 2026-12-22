function Resolve-DevKurLanguage([string]$Culture) { if ($Culture -match '\Atr\b') { 'tr' } else { 'en' } }

function Read-DevKurStrings([ValidateSet('tr', 'en')][string]$Language) {
    $data = $(if ($Language -eq 'tr') { $DevKurStringsTr } else { $DevKurStringsEn }) | ConvertFrom-Json
    $table = @{}
    foreach ($property in $data.PSObject.Properties) { $table[$property.Name] = $property.Value }
    $table
}

function Set-DevKurLanguage([string]$Language) { $script:DevKurText = Read-DevKurStrings $Language }

function Get-DevKurText {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Key, [object[]]$Values)

    if (-not $script:DevKurText) { Set-DevKurLanguage (Resolve-DevKurLanguage (Get-UICulture).Name) }
    if (-not $script:DevKurText.ContainsKey($Key)) { throw "Missing text: $Key" }
    $text = $script:DevKurText[$Key]
    if ($PSBoundParameters.ContainsKey('Values')) { $text -f $Values } else { $text }
}
