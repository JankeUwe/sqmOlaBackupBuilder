# sqmOlaBackupBuilder - Changelog

## [0.1.0.0] - 2026-10-10

### Erste Version

- WinForms-GUI `Show-sqmOlaBackupGui` im Visual-Studio-Dark-Design der uebrigen Werkzeuge
  (dunkle Titelleiste, Syntaxfaerbung im VS-Stil): alle 75 Parameter von `dbo.DatabaseBackup`
  (Ola-Version 2026-06-29) in 9 Kategorien mit Navigationsliste wie im VS-Optionen-Dialog, Hilfetext und Tooltip je Feld, gesetzte Parameter fett
  mit Zaehler pro Reiter. Nur ausdruecklich gesetzte Parameter landen im Befehl.
- Auswahldialoge fuer `@Databases` / `@AvailabilityGroups` (Schluesselwoerter, Ein- und
  Ausschlussliste, Muster), Ordnerauswahl, Token-Menue fuer Verzeichnis- und Dateinamensschema.
- Vorlagen: Benutzer-DBs FULL / DIFF / LOG, System-DBs, Ad-hoc COPY_ONLY, Striping & Tuning,
  Trockenlauf. Ein bereits eingetragenes Ziel bleibt beim Vorlagenwechsel erhalten.
- Ausgabe als T-SQL, sqlcmd (CmdExec-Stil wie Olas Jobs), PowerShell (`Invoke-DbaQuery`) oder
  komplettes SQL-Agent-Job-Skript mit Zeitplan (taeglich, woechentlich, Intervall) und
  Ausgabedatei; vorhandene Jobs werden nicht ueberschrieben.
- `Test-sqmOlaBackupParameter`: Offline-Pruefung der serverunabhaengigen Regeln aus Olas
  Parameterblock, live in der GUI mit Sprung zum Feld.
- Optionale Verbindung per SqlClient: Datenbanken, AGs, Zertifikate, asymmetrische Schluessel,
  Credentials, erkannte Ola-Version; Trockenlauf mit `@Execute = 'N'`, Job direkt anlegen.
- `New-sqmOlaBackupCommand`: Generator ohne GUI und ohne Datenbankverbindung.
- Einstellungen als JSON speichern/laden (ohne `@EncryptionKey`).
- `Tests\Test-sqmOlaBackupBuilder.ps1`: Generator, Pruefregeln, GUI, Abgleich gegen ein
  `MaintenanceSolution.sql` und Live-Trockenlauf; bestanden unter PowerShell 5.1 und 7 gegen
  SQL Server 2025 (Container, Ola 2026-06-29).
