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

## Ausführen

```powershell
pwsh ./Wolkenwerft-Onboarding.ps1              # optional: -Tage 14 (mit Entra ID P2), -Fabric
pwsh ./Wolkenwerft-PowerPlatform-Export.ps1    # nur bei Power Automate oder Power Apps
pwsh ./Wolkenwerft-Offboarding.ps1             # nach der Besprechung
```

Unter macOS die Skripte immer mit `pwsh ./…` starten. Mit `-WhatIf` zeigen Onboarding und Offboarding an,
was sie tun würden, ohne etwas zu ändern.

## Was die Prüf-App darf

Die App liest ausschließlich Einstellungen und Zählwerte. Sie hat keine Schreibrechte und liest keine E-Mails,
Dateien, Chats oder Kalender. Die vollständige Liste der Rechte steht im Anhang der Kurzanleitung und wird Ihnen
bei der Zustimmung angezeigt.

## Sicherheit

Die Skripte sind bewusst kurz und lesbar. Sehen Sie gern hinein, bevor Sie sie ausführen. Änderungen erscheinen
nur als neues Release mit neuen Prüfsummen. Sicherheitsprobleme bitte vertraulich an Ihren Ansprechpartner bei der Wolkenwerft melden.

Wolkenwerft GmbH · Claus-Ferck-Straße 4 · 22359 Hamburg
