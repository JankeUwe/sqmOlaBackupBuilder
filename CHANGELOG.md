# sqmOlaBackupBuilder - Changelog

## [Unreleased]

### Intern

- Zeichenroutine fuer Reiter im dunklen Design (`Invoke-sobDrawTab`): Beim Zeichnen des ersten
  Reiters wurde der ganze Reiterstreifen dunkel uebermalt. Zeichnet Windows nur einen Reiter neu
  (z. B. beim Zurueckwechseln auf den ersten Reiter), verschwanden dadurch alle anderen
  Reiterkoepfe. Jetzt fuellt jeder Reiter nur seine eigene Spalte. Die GUI enthaelt derzeit keinen
  TabControl, fuer Anwender aendert sich nichts; die Korrektur verhindert den Fehler, sobald einer
  hinzukommt. Geprueft unter Windows PowerShell 5.1 mit einem Test-TabControl: vorher 4 von 5
  Reiterkoepfen leer, nachher alle 5 vollstaendig.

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
