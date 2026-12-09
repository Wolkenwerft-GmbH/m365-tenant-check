# Microsoft 365 Tenant Check – Skripte für Kunden

Diese Skripte brauchen Sie für den **Microsoft 365 Tenant Check** der [Wolkenwerft GmbH](https://www.wolkenwerft.de).
Sie richten den Lesezugriff unserer Prüf-App ein, lesen bei Bedarf die Power-Platform-Einstellungen aus und
entfernen den Zugriff nach dem Check wieder. Die Kurzanleitung mit allen Schritten haben Sie per E-Mail erhalten.

| Skript | Wann | Was es tut |
| --- | --- | --- |
| `Wolkenwerft-Onboarding.ps1` | nach der Zustimmung zur Prüf-App | weist der App „Wolkenwerft M365 Sicherheitscheck“ die Rolle Global Reader zu (nur Lesen); mit `-Fabric` zusätzlich die Gruppe für Power BI/Fabric |
| `Wolkenwerft-PowerPlatform-Export.ps1` | nur bei Power Automate oder Power Apps | liest Datenrichtlinien, Mandanteneinstellungen und Tenant-Isolation mit Ihrer eigenen Anmeldung aus und schreibt eine Datei für uns |
| `Wolkenwerft-Offboarding.ps1` | nach der Besprechung | entfernt Rolle, Fabric-Gruppe und App samt Zustimmung |

## Voraussetzungen

- PowerShell 7.2 oder neuer (Windows oder macOS)
- Modul Microsoft Graph: `Install-Module Microsoft.Graph -Scope CurrentUser`
- Nur für den Power-Platform-Export: `Install-Module Az.Accounts -Scope CurrentUser`
- Ein Konto mit der Rolle Global Administrator

## Herunterladen und prüfen

Laden Sie die Skripte aus dem aktuellen [Release](https://github.com/Wolkenwerft-GmbH/m365-tenant-check/releases/latest)
herunter, nicht aus einem Fork oder einer Kopie. Prüfen Sie vor dem Ausführen die Prüfsummen:

```powershell
Get-FileHash ./Wolkenwerft-*.ps1 -Algorithm SHA256 | Format-Table Hash, Path
```

| Datei | SHA256 (Release v1.0.0) |
| --- | --- |
| `Wolkenwerft-Onboarding.ps1` | `7396195e37e2131a311c2903f628f840a1e141e5c2de648333a9e7d301e1b8ec` |
| `Wolkenwerft-Offboarding.ps1` | `edb7716e9500bde8f6a9f45964b7e09e06c22cb3e54ea50434ce2e2e21f323a5` |
| `Wolkenwerft-PowerPlatform-Export.ps1` | `9cf90f68f0352813b85a92fdebf6abbcf0b563df5e7e86b14dfa48cbbc28f1d0` |

Stimmt eine Prüfsumme nicht, führen Sie das Skript bitte nicht aus und melden Sie sich bei uns.

## Zustimmung zur Prüf-App erteilen

> **Nur nach Beauftragung und abgestimmtem Termin mit der Wolkenwerft.** Ohne Auftrag erteilen Sie die Zustimmung
> bitte nicht. Wir prüfen ausschließlich Tenants, deren Tenant-ID uns ein beauftragender Kunde selbst mitgeteilt hat.

Melden Sie sich mit einem Konto mit der Rolle Global Administrator an und öffnen Sie diesen Link:

**[Zustimmung zur App „Wolkenwerft M365 Sicherheitscheck“ erteilen](https://login.microsoftonline.com/organizations/adminconsent?client_id=5fb898d3-c08b-46d9-a8e0-25a161dba63d&redirect_uri=https%3A%2F%2Fwww.wolkenwerft.de)**

- App-ID: `5fb898d3-c08b-46d9-a8e0-25a161dba63d`. Prüfen Sie, dass Microsoft beim Zustimmen genau diese App
  und die Rechte aus der Liste unten anzeigt.
- Nach der Zustimmung leitet Microsoft Sie auf www.wolkenwerft.de weiter. Danach führen Sie das Onboarding-Skript aus.
- Die Zustimmung lässt sich jederzeit widerrufen: mit dem Offboarding-Skript oder in Entra ID unter
  Unternehmensanwendungen → „Wolkenwerft M365 Sicherheitscheck“ → Löschen.

## Ausführen

```powershell
pwsh ./Wolkenwerft-Onboarding.ps1              # optional: -Tage 14 (mit Entra ID P2), -Fabric
pwsh ./Wolkenwerft-PowerPlatform-Export.ps1    # nur bei Power Automate oder Power Apps
pwsh ./Wolkenwerft-Offboarding.ps1             # nach der Besprechung
```

Unter macOS die Skripte immer mit `pwsh ./…` starten. Mit `-WhatIf` zeigen Onboarding und Offboarding an,
was sie tun würden, ohne etwas zu ändern.

## Was die Prüf-App darf

Die App liest ausschließlich Einstellungen und Zählwerte. Sie hat **keine Schreibrechte** und liest keine E-Mails,
Dateien, Chats oder Kalender. Sie meldet sich nur per Zertifikat an. Alle Rechte sind Anwendungsrechte, nur lesend:

| Recht (Microsoft Graph) | Wofür |
| --- | --- |
| `Directory.Read.All` | Benutzer, Gruppen, Rollen, Verzeichniseinstellungen |
| `Policy.Read.All` | Bedingter Zugriff, Authentifizierungsmethoden, Autorisierungs- und Geräterichtlinien |
| `Organization.Read.All` | Lizenzen, Unternehmensbranding |
| `Domain.Read.All` | Kennwortablauf je Domain |
| `Application.Read.All` | Unternehmensanwendungen und erteilte Zustimmungen |
| `RoleManagement.Read.Directory` | Rollenzuweisungen |
| `RoleManagementPolicy.Read.Directory` | Einstellungen von Privileged Identity Management |
| `RoleEligibilitySchedule.Read.Directory` | berechtigte Rollenzuweisungen |
| `RoleAssignmentSchedule.Read.Directory` | aktive Rollenzuweisungen |
| `AccessReview.Read.All` | Zugriffsüberprüfungen |
| `AuditLog.Read.All` | Anmeldungen, Registrierungsstand der MFA |
| `Reports.Read.All` | Nutzungs- und Registrierungsberichte |
| `ReportSettings.Read.All` | ob Berichte Namen verschleiern |
| `UserAuthenticationMethod.Read.All` | MFA-Status je Benutzer |
| `IdentityRiskEvent.Read.All` | Identity Protection |
| `OnPremDirectorySynchronization.Read.All` | Synchronisation mit dem lokalen Active Directory |
| `SharePointTenantSettings.Read.All` | Freigabeeinstellungen von SharePoint und OneDrive |
| `OrgSettings-AppsAndServices.Read.All` | Einstellung „Von Benutzern verwaltete Apps und Dienste“ |
| `OrgSettings-Forms.Read.All` | Phishing-Schutz in Microsoft Forms |
| `DeviceManagementConfiguration.Read.All` | Compliance-Richtlinien in Intune |
| `DeviceManagementServiceConfig.Read.All` | Registrierungsbeschränkungen in Intune |
| `SecurityEvents.Read.All` | Secure Score |

| Weiteres Recht bzw. Rolle | Wofür |
| --- | --- |
| `Exchange.ManageAsApp` (Exchange Online) | Lesen der Exchange-Online- und Compliance-Einstellungen per PowerShell |
| Rolle **Global Reader** (vergibt das Onboarding-Skript) | nötig, damit Exchange-, Teams- und Compliance-Abfragen per App funktionieren; erlaubt nur Lesen |

Für Power BI/Fabric gibt es kein eigenes Recht: Mit `-Fabric` legt das Onboarding eine Gruppe an, die Sie im
Fabric-Admin-Portal für die schreibgeschützten Admin-APIs freigeben. Power Automate und Power Apps liest die App
nicht; dafür ist das Export-Skript mit Ihrer eigenen Anmeldung da.

## Sicherheit

Die Skripte sind bewusst kurz und lesbar. Sehen Sie gern hinein, bevor Sie sie ausführen. Änderungen erscheinen
nur als neues Release mit neuen Prüfsummen. Sicherheitsprobleme bitte vertraulich an Ihren Ansprechpartner bei der Wolkenwerft melden.

Wolkenwerft GmbH · Claus-Ferck-Straße 4 · 22359 Hamburg
