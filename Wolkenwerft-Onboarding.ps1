#Requires -Version 7.2
<#
.SYNOPSIS
    Richtet beim Kunden den Lesezugriff für den Wolkenwerft-Sicherheitscheck ein.

.DESCRIPTION
    Onboarding für den Wolkenwerft M365 Sicherheitscheck (Microsoft 365 Tenant Check).
    Wird vom Administrator des Kunden ausgeführt (oder gemeinsam in einer Teams-Sitzung),
    NACHDEM er über den Zustimmungs-Link der App zugestimmt hat. Quelle und Prüfsummen:
    https://github.com/Wolkenwerft-GmbH/m365-tenant-check

    Das Skript weist der Enterprise App "Wolkenwerft M365 Sicherheitscheck" die
    Entra-Rolle "Global Reader" zu. Diese Rolle braucht die App für Exchange Online,
    Teams sowie Security & Compliance. Sie erlaubt nur Lesen.

    Optional kann die Zuweisung zeitlich begrenzt werden (-Tage), dafür braucht der
    Kunde Entra ID P2 (PIM). Ohne P2 bleibt die Zuweisung bestehen, bis sie mit
    Wolkenwerft-Offboarding.ps1 entfernt wird.

.PARAMETER AppId
    Application ID der Wolkenwerft-Prüf-App. Standard: die App „Wolkenwerft M365 Sicherheitscheck“.

.PARAMETER Tage
    Optional: Laufzeit der Rollenzuweisung in Tagen (nur mit Entra ID P2).

.PARAMETER Fabric
    Nur wenn der Kunde Microsoft Fabric / Power BI nutzt: legt die Sicherheitsgruppe
    "Wolkenwerft Sicherheitscheck – Fabric" an und nimmt die Prüf-App auf. Danach muss ein Fabric-Admin die
    Einstellung "Service principals can access read-only admin APIs" für diese Gruppe aktivieren.

.EXAMPLE
    pwsh ./Wolkenwerft-Onboarding.ps1
    pwsh ./Wolkenwerft-Onboarding.ps1 -Tage 14 -Fabric
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidatePattern('^[0-9a-fA-F-]{36}$')] [string] $AppId = '5fb898d3-c08b-46d9-a8e0-25a161dba63d',
    [ValidateRange(1, 60)] [int] $Tage,
    [switch] $Fabric
)
$ErrorActionPreference = 'Stop'
$GlobalReaderRoleTemplateId = 'f2ef992c-3afb-46b9-b7cf-a126ee74c451'

$FabricGruppe = 'Wolkenwerft Sicherheitscheck – Fabric'
$FabricGruppeKurz = 'ww-sicherheitscheck-fabric'
$scopes = @('RoleManagement.ReadWrite.Directory', 'Application.Read.All')
if ($Fabric) { $scopes += 'Group.ReadWrite.All' }
Connect-MgGraph -Scopes $scopes -NoWelcome
$ctx = Get-MgContext
Write-Host "Angemeldet in Tenant $($ctx.TenantId) als $($ctx.Account)" -ForegroundColor Cyan

$sp = Get-MgServicePrincipal -Filter "appId eq '$AppId'"
if (-not $sp) {
    throw "Die App ist in diesem Tenant nicht vorhanden. Bitte zuerst über den Consent-Link zustimmen."
}
# Name im Kunden-Tenant bleibt der vom Consent-Zeitpunkt (alt: 'Wolkenwerft Sicherheitscheck (nur lesend)')
if ($sp.DisplayName -notlike 'Wolkenwerft*Sicherheitscheck*') {
    throw "Unerwarteter App-Name '$($sp.DisplayName)'. Abbruch."
}

if ($Tage) {
    if ($PSCmdlet.ShouldProcess($sp.DisplayName, "Global Reader für $Tage Tage zuweisen (PIM)")) {
        New-MgRoleManagementDirectoryRoleAssignmentScheduleRequest -BodyParameter @{
            Action           = 'adminAssign'
            Justification    = 'Wolkenwerft M365 Sicherheitscheck'
            RoleDefinitionId = $GlobalReaderRoleTemplateId
            DirectoryScopeId = '/'
            PrincipalId      = $sp.Id
            ScheduleInfo     = @{
                StartDateTime = (Get-Date).ToUniversalTime().ToString('o')
                Expiration    = @{ Type = 'afterDuration'; Duration = "P$($Tage)D" }
            }
        } | Out-Null
        Write-Host "Global Reader zugewiesen, läuft nach $Tage Tagen automatisch ab." -ForegroundColor Green
    }
} else {
    $exists = Get-MgRoleManagementDirectoryRoleAssignment -Filter "principalId eq '$($sp.Id)' and roleDefinitionId eq '$GlobalReaderRoleTemplateId'"
    if ($exists) { Write-Host 'Rolle ist bereits zugewiesen.' -ForegroundColor Yellow }
    elseif ($PSCmdlet.ShouldProcess($sp.DisplayName, 'Global Reader zuweisen')) {
        New-MgRoleManagementDirectoryRoleAssignment -RoleDefinitionId $GlobalReaderRoleTemplateId -PrincipalId $sp.Id -DirectoryScopeId '/' | Out-Null
        Write-Host 'Global Reader zugewiesen. Nach dem Check bitte Wolkenwerft-Offboarding.ps1 ausführen.' -ForegroundColor Green
    }
}
if ($Fabric) {
    # Sicherheitsgruppe für die Fabric-Admin-API (nur Mitgliedschaft der Prüf-App, keine weiteren Rechte)
    $vorhanden = (Invoke-MgGraphRequest -Method GET -Uri "v1.0/groups?`$filter=mailNickname eq '$FabricGruppeKurz'&`$select=id,displayName").value
    $gruppeId = if ($vorhanden) { @($vorhanden)[0].id } else { $null }
    if (-not $gruppeId -and $PSCmdlet.ShouldProcess($FabricGruppe, 'Sicherheitsgruppe anlegen')) {
        $gruppeId = (Invoke-MgGraphRequest -Method POST -Uri 'v1.0/groups' -Body @{
                displayName = $FabricGruppe; mailNickname = $FabricGruppeKurz; mailEnabled = $false; securityEnabled = $true
                description = 'Erlaubt der Prüf-App der Wolkenwerft, die Fabric-Mandanteneinstellungen zu lesen. Nach dem Check löschen (Wolkenwerft-Offboarding.ps1).'
            }).id
    }
    if ($gruppeId) {
        $mitglied = (Invoke-MgGraphRequest -Method GET -Uri "v1.0/groups/$gruppeId/members?`$select=id").value | Where-Object { $_.id -eq $sp.Id }
        if (-not $mitglied -and $PSCmdlet.ShouldProcess($FabricGruppe, 'Prüf-App als Mitglied aufnehmen')) {
            Invoke-MgGraphRequest -Method POST -Uri "v1.0/groups/$gruppeId/members/`$ref" -Body @{ '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$($sp.Id)" } | Out-Null
        }
        Write-Host "Gruppe '$FabricGruppe' mit der Prüf-App ist eingerichtet." -ForegroundColor Green
        Write-Host 'Jetzt im Fabric-Admin-Portal: Mandanteneinstellungen > Admin-API-Einstellungen >' -ForegroundColor Yellow
        Write-Host "'Service principals can access read-only admin APIs' aktivieren, nur für '$FabricGruppe'." -ForegroundColor Yellow
    }
}
Write-Host ''
Write-Host "Fertig. Bitte Wolkenwerft Ihre Tenant-ID mitteilen: $($ctx.TenantId)" -ForegroundColor Green
Write-Host 'Nutzen Sie Power Automate oder Power Apps? Dann bitte zusätzlich Wolkenwerft-PowerPlatform-Export.ps1 ausführen.'
Disconnect-MgGraph | Out-Null
