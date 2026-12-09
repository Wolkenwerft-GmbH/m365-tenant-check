#Requires -Version 7.2
<#
.SYNOPSIS
    Entfernt den Zugriff des Wolkenwerft-Sicherheitschecks beim Kunden vollständig.

.DESCRIPTION
    Offboarding für den Wolkenwerft M365 Sicherheitscheck (Microsoft 365 Tenant Check).
    Wird vom Administrator des Kunden nach dem Check ausgeführt. Quelle und Prüfsummen:
    https://github.com/Wolkenwerft-GmbH/m365-tenant-check
      1. entfernt alle Rollenzuweisungen der Prüf-App (auch zeitlich begrenzte),
      2. löscht die Sicherheitsgruppe für Fabric, falls das Onboarding sie mit -Fabric angelegt hat,
      3. löscht die Enterprise App (Service Principal) samt erteilter Zustimmung.
    Danach hat Wolkenwerft keinen Zugriff mehr auf den Tenant.

.PARAMETER AppId
    Application ID der Wolkenwerft-Prüf-App. Standard: die App „Wolkenwerft M365 Sicherheitscheck“.

.EXAMPLE
    pwsh ./Wolkenwerft-Offboarding.ps1
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [ValidatePattern('^[0-9a-fA-F-]{36}$')] [string] $AppId = '5fb898d3-c08b-46d9-a8e0-25a161dba63d'
)
$ErrorActionPreference = 'Stop'

Connect-MgGraph -Scopes 'RoleManagement.ReadWrite.Directory', 'Application.ReadWrite.All', 'Group.ReadWrite.All' -NoWelcome
$sp = Get-MgServicePrincipal -Filter "appId eq '$AppId'"
if (-not $sp) { Write-Host 'Die App ist in diesem Tenant nicht (mehr) vorhanden.' -ForegroundColor Green; return }
if ($sp.DisplayName -notlike 'Wolkenwerft*Sicherheitscheck*') { throw "Unerwarteter App-Name '$($sp.DisplayName)'. Abbruch." }

# Aktive Rollenzuweisungen entfernen
foreach ($a in Get-MgRoleManagementDirectoryRoleAssignment -Filter "principalId eq '$($sp.Id)'" -All) {
    if ($PSCmdlet.ShouldProcess($a.RoleDefinitionId, 'Rollenzuweisung entfernen')) {
        Remove-MgRoleManagementDirectoryRoleAssignment -UnifiedRoleAssignmentId $a.Id
    }
}
# Zeitlich begrenzte Zuweisungen (PIM), falls vorhanden
try {
    foreach ($s in Get-MgRoleManagementDirectoryRoleAssignmentSchedule -Filter "principalId eq '$($sp.Id)'" -All) {
        if ($PSCmdlet.ShouldProcess($s.RoleDefinitionId, 'PIM-Zuweisung beenden')) {
            New-MgRoleManagementDirectoryRoleAssignmentScheduleRequest -BodyParameter @{
                Action = 'adminRemove'; RoleDefinitionId = $s.RoleDefinitionId
                DirectoryScopeId = '/'; PrincipalId = $sp.Id
                Justification = 'Wolkenwerft Sicherheitscheck beendet'
            } | Out-Null
        }
    }
} catch { Write-Verbose 'Keine PIM-Zuweisungen oder kein Entra ID P2.' }

# Fabric-Gruppe löschen (nur die vom Onboarding angelegte, erkannt am Kurznamen)
$fg = (Invoke-MgGraphRequest -Method GET -Uri "v1.0/groups?`$filter=mailNickname eq 'ww-sicherheitscheck-fabric'&`$select=id,displayName").value
foreach ($g in @($fg)) {
    if ($g -and $PSCmdlet.ShouldProcess($g.displayName, 'Sicherheitsgruppe löschen')) {
        Invoke-MgGraphRequest -Method DELETE -Uri "v1.0/groups/$($g.id)" | Out-Null
    }
}

# Enterprise App löschen (entfernt auch die Admin-Zustimmung)
if ($PSCmdlet.ShouldProcess($sp.DisplayName, 'Enterprise App löschen')) {
    Remove-MgServicePrincipal -ServicePrincipalId $sp.Id
    Write-Host 'Zugriff vollständig entfernt.' -ForegroundColor Green
}
Disconnect-MgGraph | Out-Null
