# sqmOlaBackupBuilder - Handbuch

Stand: 2026-12-05, sqmOlaBackupBuilder 0.1.2.0, passend zu Ola Hallengrens Maintenance Solution 2026-06-29.

## 1. Zweck

`dbo.DatabaseBackup` hat 75 Parameter, viele davon schliessen sich gegenseitig aus oder gelten
nur fuer bestimmte Sicherungsarten oder Drittanbieter-Software. Fehler fallen normalerweise erst
auf, wenn der Agent-Job nachts mit "The value for the parameter ... is not supported" abbricht.

Der sqmOlaBackupBuilder baut den Aufruf per Mausklick zusammen, erklaert jedes Feld, prueft die
Kombination sofort gegen Olas Regeln und gibt den fertigen Befehl als T-SQL, sqlcmd, PowerShell
oder kompletten Agent-Job aus.

Die Oberflaeche ist durchgehend englisch (en-US). Dieses Handbuch zitiert die Beschriftungen
so, wie sie im Programm stehen.

## 2. Start und Installation

| Weg | Befehl |
|---|---|
| Ohne Installation | `Start-sqmOlaBackupBuilder.cmd` im Modulordner doppelklicken |
| Installation | `Install.cmd` (immer fuer alle Benutzer, fordert UAC an; legt den Startmenue-Eintrag `sqmOlaBackupBuilder` an) |
| Nach Installation | `Show-sqmOlaBackupGui` bzw. `Show-sqmOlaBackupGui -SqlInstance SQL01` |

Voraussetzungen: Windows PowerShell 5.1 oder PowerShell 7, .NET Framework 4.5. Keine weiteren
Module. Fuer die PowerShell-Ausgabe (`Invoke-DbaQuery`) wird auf dem Zielsystem dbatools benoetigt.

## 3. Aufbau der Oberflaeche

![sqmOlaBackupBuilder: Kategorienliste, Felder, Ausgabe als SQL Agent job mit Syntaxfaerbung](sqmOlaBackupBuilder-gui.png)

1. **Connection** (optional): `Server`, `Windows Authentication` oder `SQL Server Authentication`
   (dann `Login` und `Password`), `TrustServerCertificate`, Knopf **Connect**.
   Die letzten zehn Server und der Login (nie das Passwort) werden in
   `%APPDATA%\sqmOlaBackupBuilder\config.json` gemerkt. Nach dem Verbinden zeigt die Statuszeile
   SQL-Version, Edition und die installierte Ola-Version. Ist die Ola-Version aelter als
   2026-06-29, erscheint der Zusatz "older than 2026-06-29 - newer parameters may be unknown".
   Fehlt die Prozedur, steht dort "DatabaseBackup NOT found in [master]". Ist die Zeile zu lang
   fuer das Fenster, wird sie mit "..." gekuerzt; der volle Text erscheint als Tooltip.
2. **Werkzeugleiste**: `Template` (Vorlage), `Procedure in database` und `Schema` der Prozedur
   (Standard `master` / `dbo`), **Reset all**, **Load...** / **Save...** fuer die Einstellungen,
   dahinter die Anzahl gesetzter Parameter (`... parameter(s) set`) und die letzte Meldung.
3. **Links: Kategorienliste** (wie im Optionen-Dialog von Visual Studio, die Zahl zeigt die gesetzten
   Parameter): `Basics`, `Destination & Retention`, `Compression & Performance`, `Encryption`,
   `Conditions & Selection`, `File Names & Directories`, `Options`, `Third-Party Software`,
   `Execution`. Daneben die Felder der Kategorie, darunter die Hilfe zum gerade aktiven Feld.
4. **Rechts: Ausgabeformat, Job-Optionen, Befehl, Aktionen und Pruefergebnis.** Die Ausgabe hat
   zwei Ansichten: **Command** (der erzeugte Befehl) und **Dry run / server output**. Darunter
   **Copy**, **Save as...**, **Dry run** und (nur im Format `SQL Agent job`) **Create job...**.

### Felder

- Auswahllisten beginnen mit `(default)` bzw. `(default) N`: dann wird der Parameter nicht
  geschrieben und Olas Standardwert gilt.
- Textfelder leer lassen = Standardwert. Der graue Platzhaltertext zeigt den Standard
  (`default: ...`) bzw. das erwartete Format (`hours`, `number`, `yyyy-MM-dd HH:mm`).
- Gesetzte Parameter erscheinen fett und blau, die Kategorie zeigt ihre Anzahl.
- Die Oberflaeche nutzt das Visual-Studio-Dark-Farbschema der uebrigen Werkzeuge; der erzeugte
  Befehl wird wie im SSMS-/VS-Dark-Theme eingefaerbt.
- Ein Klick auf den Parameternamen zeigt die Hilfe und setzt den Cursor ins Feld.

### Hilfsdialoge

- **Select...** bei `@Databases` oeffnet den Dialog `Select databases`: `Keywords`
  (SYSTEM_DATABASES, USER_DATABASES, ALL_DATABASES, AVAILABILITY_GROUP_DATABASES), einzelne
  Datenbanken unter `Include` einschliessen oder unter `Exclude (-name)` ausschliessen (Listen erst
  nach dem Verbinden), `More patterns (%, -pattern)` fuer weitere Muster. **Apply** uebernimmt,
  **Cancel** verwirft. Bei `@AvailabilityGroups` entsprechend `Select availability groups` mit
  ALL_AVAILABILITY_GROUPS.
- **Folder...** bei `@Directory` / `@MirrorDirectory`. Mit gedrueckter Umschalttaste wird das
  Verzeichnis an die vorhandenen angehaengt (Striping ueber mehrere Ziele). Der Pfad muss aus Sicht
  des SQL-Server-Dienstkontos gueltig sein, nicht aus Sicht des eigenen PCs.
- **Tokens...** bei Verzeichnis- und Dateinamensschema: `Insert Ola default for editing` uebernimmt
  Olas Standard, die Token-Eintraege fuegen ein Token an der Cursorposition ein.

## 4. Vorlagen

| Vorlage | Inhalt |
|---|---|
| User DBs - FULL (daily) | USER_DATABASES, FULL, Verify, Checksum, Compress, CleanupTime 168, LogToTable; Zeitplan `daily` |
| User DBs - DIFF | wie FULL, DIFF mit ChangeBackupType = Y |
| User DBs - LOG (every 15 min) | LOG mit ChangeBackupType = Y; Zeitplan `interval` alle 15 Minuten |
| System DBs - FULL | SYSTEM_DATABASES, FULL |
| Ad-hoc COPY_ONLY (single DB) | FULL COPY_ONLY ohne Cleanup, Datenbank selbst waehlen |
| Large DB - striping & tuning | 4 Dateien, BufferCount 50, MaxTransferSize 4 MB |
| Dry run (output only) | Execute = N |

Eine Vorlage ersetzt alle Parameter, behaelt aber ein bereits eingetragenes Ziel
(`@Directory`, `@URL`, `@Credential`, `@MirrorDirectory`). Die Statuszeile meldet
`Template '...' loaded.`

## 5. Pruefung

Die Liste unten rechts (Spalten `Type`, `Parameter`, `Message`) zeigt **Error** (Ola wuerde den
Aufruf ablehnen) und **Warning** (zulaessig, aber vermutlich nicht gewollt, z.B. keine CleanupTime
oder LogToTable = N). Neben den Knoepfen steht die Zusammenfassung, z.B. `valid`,
`valid, 1 warning(s)` oder `2 error(s), 1 warning(s)`. Doppelklick auf eine Zeile springt zum Feld.

Offline geprueft wird alles, was nicht vom Server abhaengt, unter anderem:

- `@Databases` oder `@AvailabilityGroups` (genau eins), `@BackupType` Pflicht
- `@URL` vs. `@Directory` / `@MirrorDirectory` / Drittanbieter, `@CleanupTime` nicht bei URL
- Wertebereiche: NumberOfFiles 1-64 und teilbar durch die Zielanzahl, MaxTransferSize
  65536-20971520 in 64-KB-Schritten, Stats/Throttle 1-100, BlockSize-Liste
- nur bei LOG: NoRecovery, MinLogSize/MinTime (nur paarweise); nicht bei LOG: Init, Format,
  ReadWriteFileGroups; nur DIFF: MinModificationLevel (mit ChangeBackupType = Y),
  MinDatabaseSizeForDifferentialBackup
- Drittanbieter-Optionen (Threads, Throttle, AdaptiveCompression, ExpireDate, RetainDays,
  CompressionLevelNumeric, DATA_DOMAIN_BOOST-Pflichtfelder)
- Verschluesselung: Algorithmus je Software, nativ Zertifikat ODER asymmetrischer Schluessel,
  EncryptionKey nur fuer Drittanbieter
- Dateinamen: Endung `.{FileExtension}`, keine Pfadtrenner, `{FileNumber}` bei mehreren Dateien,
  unbekannte Tokens; bei CleanupTime muss die Verzeichnisstruktur `{DatabaseName}` und
  `{BackupType}` enthalten

Was vom Server abhaengt (Edition, Version fuer ZSTD/QAT, existierende Verzeichnisse,
Zertifikate, Credentials, installierte Drittanbieter-Software) prueft der **Trockenlauf**.

## 6. Ausgabeformate

| Format | Verwendung |
|---|---|
| T-SQL | `EXECUTE [master].[dbo].[DatabaseBackup] ...`, ausgerichtet, ein Parameter pro Zeile |
| sqlcmd (CmdExec) | einzeilig wie in Olas Jobs; ohne Verbindung mit Agent-Token `$(ESCAPE_SQUOTE(SRVR))` |
| PowerShell (dbatools) | `Invoke-DbaQuery ... -QueryTimeout 0 -MessagesToOutput -EnableException` |
| SQL Agent job | komplettes Skript: Kategorie, Besitzer, T-SQL-Schritt, optional Ausgabedatei und Zeitplan |

Im Format `SQL Agent job` erscheint der Rahmen `SQL Agent job` mit `Name` (leer = automatisch
`DatabaseBackup - <Auswahl> - <Typ>`), `Category`, `Owner`, `Schedule` (`no schedule`, `daily`,
`weekly` mit Wochentagen `Mo` bis `Su`, `interval` mit `every ... min. from`), der Uhrzeit hinter
`at` und `Output file (SQLLOGDIR)`.

Das Job-Skript im normalen Abfragemodus von SSMS ausfuehren, nicht im SQLCMD-Modus, sonst ersetzt
der Client die `$(ESCAPE_SQUOTE(...))`-Tokens der Ausgabedatei. Existiert der Job schon, bricht
das Skript mit der Meldung `Job "..." already exists - nothing created.` ab und aendert nichts.

## 7. Trockenlauf und Job-Anlage

- **Dry run** fuehrt den Befehl mit `@Execute = 'N'` auf dem verbundenen Server aus. Ola
  prueft dabei alle Parameter und gibt die BACKUP-, VERIFY- und Cleanup-Befehle nur aus. Die
  Ausgabe erscheint unter **Dry run / server output** und beginnt mit `-- Dry run OK on <Server>`
  bzw. `-- Dry run on <Server>: Ola reported errors.`; Fehler sind rot.
- **Create job...** (nur im Format `SQL Agent job`) legt den Job nach der Rueckfrage
  `Create job '...' on <Server>?` direkt an. Bei Fehlern in der Pruefliste wird das mit
  `The parameters contain ... error(s) - please fix them first.` verweigert.

## 8. Einstellungen speichern

**Save...** schreibt Parameter, Ausgabeformat und Job-Optionen als JSON
(`sqmOlaBackupBuilder settings (*.json)`). `@EncryptionKey` wird bewusst nicht gespeichert.
**Load...** stellt alles wieder her, so lassen sich
Standard-Konfigurationen im Team teilen.

## 9. Skripting

```powershell
$p = @{ Databases = 'USER_DATABASES'; BackupType = 'LOG'; ChangeBackupType = 'Y'; LogToTable = 'Y' }
Test-sqmOlaBackupParameter -Parameter $p
New-sqmOlaBackupCommand -Parameter $p -Format AgentJob -ScheduleType Interval -IntervalMinutes 15
```

## 10. Neues Ola-Release

Die Parameterdefinition steht in `Private\sobParameters.ps1`. Bei einem neuen Ola-Release:

```powershell
.\Tests\Test-sqmOlaBackupBuilder.ps1 -MaintenanceSolution <Pfad>\MaintenanceSolution.sql
```

Der Test meldet fehlende oder entfallene Parameter, eine geaenderte Reihenfolge und eine
abweichende Versionsnummer.
