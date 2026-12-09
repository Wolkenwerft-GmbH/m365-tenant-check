#Requires -Version 7.2
<#
.SYNOPSIS
    Liest die Sicherheitseinstellungen von Power Automate und Power Apps für den Wolkenwerft M365 Sicherheitscheck
    aus und schreibt sie in eine Datei, die Sie an Wolkenwerft senden.

.DESCRIPTION
    Wird vom Administrator des Kunden ausgeführt (Global Administrator oder Power Platform Administrator).
    Warum ein eigenes Skript: Die Prüf-App der Wolkenwerft hat nur Leserechte. Für die Power-Platform-Verwaltung
    gibt Microsoft Apps nur volle Administratorrechte, auch schreibend. Deshalb lesen Sie diese Einstellungen
    selbst aus, mit Ihrer eigenen Anmeldung, und schicken uns das Ergebnis.

    Das Skript
      1. meldet Sie im Browser an (Modul Az.Accounts),
      2. liest nur (zwei GET-Aufrufe und listtenantsettings, das Microsoft nur per POST anbietet, ohne etwas zu ändern):
           - Datenrichtlinien (DLP): Name, Geltungsbereich, Einstufung der Konnektoren
           - Mandanteneinstellungen der Power Platform
           - Tenant-Isolation: nur Status und Anzahl der Ausnahmen
      3. schreibt die Datei Wolkenwerft-PowerPlatform-<Tenant-ID>.json in den aktuellen Ordner.

    Die Datei enthält keine Personen, keine Ersteller, keine Flows, keine Apps und keine Tenant-IDs von Partnern.
    Sie ist lesbar; bitte schauen Sie gern hinein, bevor Sie sie senden. Das Zugriffstoken bleibt im Speicher
    und wird weder angezeigt noch gespeichert.

    Quelle und Prüfsummen: https://github.com/Wolkenwerft-GmbH/m365-tenant-check

.PARAMETER TenantId
    Ihre Tenant-ID (zeigt das Onboarding-Skript am Ende an). Ohne Angabe wird Ihr Standard-Tenant verwendet.

.PARAMETER OutputPath
    Ordner für die Datei. Standard: aktueller Ordner.

.EXAMPLE
    pwsh ./Wolkenwerft-PowerPlatform-Export.ps1 -TenantId 00000000-0000-0000-0000-000000000000
#>
[CmdletBinding()]
param(
    [ValidatePattern('^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')] [string] $TenantId,
    [string] $OutputPath = (Get-Location).Path
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:WwExportFormat = 'Wolkenwerft.PowerPlatformExport'
$script:WwExportVersion = 1
$script:WwBap = 'https://api.bap.microsoft.com/providers'

function Get-WwFeld([object] $Objekt, [string] $Name) {
    if ($null -eq $Objekt) { return $null }
    if ($Objekt -is [System.Collections.IDictionary]) { if ($Objekt.Contains($Name)) { return $Objekt[$Name] } return $null }
    $p = $Objekt.PSObject.Properties[$Name]
    if ($p) { $p.Value } else { $null }
}

function ConvertTo-WwKonnektorGruppe([string] $Klasse) {
    switch -Regex ($Klasse) {
        '^(Confidential|Business)$' { 'Business'; break }
        '^(General|NonBusiness|Non-Business)$' { 'NonBusiness'; break }
        '^Blocked$' { 'Blocked'; break }
        default { 'Unbekannt' }
    }
}

# Antworten auf das Nötige kürzen. Gleiche Form wie der Sammler im Wolkenwerft-Modul (Tests vergleichen beides).
function ConvertTo-WwDlpExport([object] $Antwort) {
    foreach ($p in @(Get-WwFeld $Antwort 'value')) {
        if (-not $p) { continue }
        $konnektoren = foreach ($g in @(Get-WwFeld $p 'connectorGroups')) {
            if (-not $g) { continue }
            $gruppe = ConvertTo-WwKonnektorGruppe (Get-WwFeld $g 'classification')
            foreach ($k in @(Get-WwFeld $g 'connectors')) {
                if (-not $k) { continue }
                [ordered]@{
                    id     = (("$(Get-WwFeld $k 'id')" -split '/')[-1] -replace '^shared_', '').ToLowerInvariant()
                    name   = "$(Get-WwFeld $k 'name')"
                    gruppe = $gruppe
                }
            }
        }
        [ordered]@{
            name            = "$(Get-WwFeld $p 'name')"
            displayName     = "$(Get-WwFeld $p 'displayName')"
            environmentType = "$(Get-WwFeld $p 'environmentType')"
            umgebungen      = @(@(Get-WwFeld $p 'environments') | Where-Object { $_ }).Count
            standardGruppe  = ConvertTo-WwKonnektorGruppe (Get-WwFeld $p 'defaultConnectorsClassification')
            konnektoren     = @($konnektoren)
        }
    }
}

function ConvertTo-WwIsolationExport([object] $Antwort) {
    $prop = Get-WwFeld $Antwort 'properties'
    $erlaubt = @(@(Get-WwFeld $prop 'allowedTenants') | Where-Object { $_ })
    $platzhalter = @($erlaubt | Where-Object { "$(Get-WwFeld $_ 'tenantId')" -eq '*' })
    [ordered]@{
        vorhanden   = [bool]$prop
        deaktiviert = if ($prop) { [bool](Get-WwFeld $prop 'isDisabled') } else { $true }
        ausnahmen   = $erlaubt.Count
        alleTenants = $platzhalter.Count -gt 0
    }
}

function Get-WwPowerPlatformToken([string] $Tenant) {
    if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
        throw 'Das Modul Az.Accounts fehlt. Einmalig installieren: Install-Module Az.Accounts -Scope CurrentUser'
    }
    Import-Module Az.Accounts -ErrorAction Stop
    $anmeldung = @{ SkipContextPopulation = $true; ErrorAction = 'Stop'; WarningAction = 'SilentlyContinue' }
    if ($Tenant) { $anmeldung.Tenant = $Tenant }
    $null = Connect-AzAccount @anmeldung
    $ctx = Get-AzContext
    $abruf = @{ ResourceUrl = 'https://service.powerapps.com/'; TenantId = "$($ctx.Tenant.Id)"; ErrorAction = 'Stop'; WarningAction = 'SilentlyContinue' }
    $t = Get-AzAccessToken @abruf
    $token = if ($t.Token -is [securestring]) { ConvertFrom-SecureString -SecureString $t.Token -AsPlainText } else { "$($t.Token)" }
    [pscustomobject]@{ TenantId = [guid]$ctx.Tenant.Id; Token = $token; Konto = "$($ctx.Account.Id)" }
}

function Invoke-WwLesend([string] $Methode, [string] $Uri, [string] $Token) {
    if ($Methode -ne 'Get' -and $Uri -notlike '*/listtenantsettings*') { throw "Nicht erlaubter Aufruf: $Methode $Uri" }
    try {
        Invoke-RestMethod -Method $Methode -Uri $Uri -Headers @{ Authorization = "Bearer $Token" } -ContentType 'application/json' -ErrorAction Stop
    }
    catch {
        $code = $null
        if ($_.Exception.PSObject.Properties['Response'] -and $_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
        if ($code -eq 404 -or (-not $code -and $_.Exception.Message -match '\b404\b')) { throw 'HTTP 404' }
        if ($code -in 401, 403) { throw "Zugriff verweigert (HTTP $code). Bitte mit einem Konto anmelden, das Global Administrator oder Power Platform Administrator ist." }
        throw "Abruf fehlgeschlagen$(if ($code) { " (HTTP $code)" })."
    }
}

function New-WwPowerPlatformExport([guid] $Tenant, [string] $Token) {
    $quellen = [ordered]@{}
    try {
        $a = Invoke-WwLesend 'Get' "$script:WwBap/PowerPlatform.Governance/v2/policies?api-version=2016-11-01" $Token
        $quellen['PP.DlpPolicies'] = [ordered]@{ ok = $true; wert = @(ConvertTo-WwDlpExport $a); fehler = $null }
    }
    catch { $quellen['PP.DlpPolicies'] = [ordered]@{ ok = $false; wert = $null; fehler = "Datenrichtlinien: $($_.Exception.Message)" } }

    try {
        $e = Invoke-WwLesend 'Post' "$script:WwBap/Microsoft.BusinessAppPlatform/listtenantsettings?api-version=2020-10-01" $Token
        $quellen['PP.TenantSettings'] = [ordered]@{ ok = $true; wert = $e; fehler = $null }
    }
    catch { $quellen['PP.TenantSettings'] = [ordered]@{ ok = $false; wert = $null; fehler = "Mandanteneinstellungen: $($_.Exception.Message)" } }

    try {
        $t = Invoke-WwLesend 'Get' "$script:WwBap/PowerPlatform.Governance/v1/tenants/$Tenant/tenantIsolationPolicy?api-version=2016-11-01" $Token
        $quellen['PP.TenantIsolation'] = [ordered]@{ ok = $true; wert = (ConvertTo-WwIsolationExport $t); fehler = $null }
    }
    catch {
        if ($_.Exception.Message -match '404') {
            # Noch nie eingerichtet = aus
            $quellen['PP.TenantIsolation'] = [ordered]@{ ok = $true; wert = (ConvertTo-WwIsolationExport $null); fehler = $null }
        }
        else { $quellen['PP.TenantIsolation'] = [ordered]@{ ok = $false; wert = $null; fehler = "Tenant-Isolation: $($_.Exception.Message)" } }
    }
    [ordered]@{
        format   = $script:WwExportFormat
        version  = $script:WwExportVersion
        tenantId = "$Tenant"
        erstellt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        quellen  = $quellen
    }
}

# Beim Laden per Punkt (Tests) nur die Funktionen bereitstellen
if ($MyInvocation.InvocationName -eq '.') { return }

$anmeldung = $null
try {
    Write-Host 'Anmeldung im Browser (Konto mit Global Administrator oder Power Platform Administrator) ...' -ForegroundColor Cyan
    $anmeldung = Get-WwPowerPlatformToken -Tenant $TenantId
    if ($TenantId -and "$($anmeldung.TenantId)" -ne $TenantId.ToLowerInvariant()) { throw "Angemeldet in Tenant $($anmeldung.TenantId), erwartet $TenantId." }
    Write-Host "Angemeldet in Tenant $($anmeldung.TenantId) als $($anmeldung.Konto)"

    $export = New-WwPowerPlatformExport -Tenant $anmeldung.TenantId -Token $anmeldung.Token
    if (-not (Test-Path $OutputPath)) { New-Item -ItemType Directory -Path $OutputPath | Out-Null }
    $datei = Join-Path $OutputPath "Wolkenwerft-PowerPlatform-$($anmeldung.TenantId).json"
    $export | ConvertTo-Json -Depth 12 | Set-Content -Path $datei -Encoding utf8NoBOM

    foreach ($q in $export.quellen.Keys) {
        $e = $export.quellen[$q]
        if ($e.ok) { Write-Host "  gelesen: $q" -ForegroundColor Green } else { Write-Warning $e.fehler }
    }
    Write-Host ''
    Write-Host "Fertig. Bitte diese Datei an Wolkenwerft senden: $datei" -ForegroundColor Green
    Write-Host 'Sie enthält nur Einstellungen und Namen von Datenrichtlinien, keine Personen. Gern vorher hineinschauen.'
}
finally {
    if ($anmeldung) { $anmeldung.Token = $null }
    if (Get-Command Disconnect-AzAccount -ErrorAction SilentlyContinue) { $null = Disconnect-AzAccount -ErrorAction SilentlyContinue }
}
