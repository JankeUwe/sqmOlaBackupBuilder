<#
	Metadaten aller Parameter von dbo.DatabaseBackup (Ola Hallengren, Version 2026-06-29).
	Quelle: Parameterliste und Pruefblock der Prozedur selbst - bei einem neuen Ola-Release
	hier abgleichen (Tests/Test-sqmOlaBackupBuilder.ps1 vergleicht gegen ein MaintenanceSolution.sql).

	Type:
	  Text   freie Eingabe, wird als N'...' ausgegeben
	  Int    Ganzzahl, unquotiert
	  YN     Y/N
	  Enum   feste Werteliste (Values)
	  Date   datetime, Ausgabe als 'yyyy-MM-ddTHH:mm:ss'
	Default ist der Standardwert der Prozedur ($null = NULL). Der Generator schreibt nur
	Parameter, die der Anwender ausdruecklich gesetzt hat.
#>

$script:sobOlaVersion = '2026-06-29'

# Reihenfolge der Parameter in der Prozedur (die Reiter gruppieren fachlich, der Befehl folgt der Prozedur)
$script:sobProcOrder = @(
	'Databases', 'Directory', 'BackupType', 'Verify', 'CleanupTime', 'CleanupMode', 'Compress',
	'CompressionAlgorithm', 'CompressionLevel', 'CopyOnly', 'ChangeBackupType', 'BackupSoftware', 'Checksum',
	'BlockSize', 'BufferCount', 'MaxTransferSize', 'NumberOfFiles', 'MinBackupSizeForMultipleFiles',
	'MaxFileSize', 'CompressionLevelNumeric', 'Description', 'BackupSetName', 'Threads', 'Throttle', 'Encrypt',
	'EncryptionAlgorithm', 'ServerCertificate', 'ServerAsymmetricKey', 'EncryptionKey', 'ReadWriteFileGroups',
	'OverrideBackupPreference', 'NoRecovery', 'URL', 'Credential', 'MirrorDirectory', 'MirrorCleanupTime',
	'MirrorCleanupMode', 'MirrorURL', 'AvailabilityGroups', 'Updateability', 'AdaptiveCompression',
	'MinModificationLevel', 'MinDatabaseSizeForDifferentialBackup', 'MinLogSizeSinceLastLogBackup',
	'MinTimeSinceLastLogBackup', 'DataDomainBoostHost', 'DataDomainBoostUser', 'DataDomainBoostDevicePath',
	'DataDomainBoostLockboxPath', 'DataDomainBoostNoOutputTable', 'DirectoryStructure',
	'AvailabilityGroupDirectoryStructure', 'DirectoryStructureCase', 'FileName', 'AvailabilityGroupFileName',
	'FileNameCase', 'TokenTimezone', 'FileExtensionFull', 'FileExtensionDiff', 'FileExtensionLog', 'Init',
	'Format', 'ObjectLevelRecoveryMap', 'ExcludeLogShippedFromLogBackup', 'DirectoryCheck', 'BackupOptions',
	'Stats', 'ExpireDate', 'RetainDays', 'AllowNonCopyOnlyBackupsOnForwarder', 'StringDelimiter', 'DatabaseOrder',
	'DatabasesInParallel', 'LogToTable', 'Execute'
)

$script:sobTokens = @(
	'{ServerName}', '{InstanceName}', '{ServiceName}', '{ClusterName}', '{AvailabilityGroupName}',
	'{DatabaseName}', '{BackupType}', '{Partial}', '{CopyOnly}', '{Description}', '{BackupSetName}',
	'{Year}', '{Month}', '{Day}', '{Week}', '{Weekday}', '{Hour}', '{Minute}', '{Second}',
	'{Millisecond}', '{Microsecond}', '{MajorVersion}', '{MinorVersion}', '{DirectorySeparator}',
	'{FileNumber}', '{NumberOfFiles}', '{FileExtension}'
)

function Get-sobParameterDefinition {
	[CmdletBinding()]
	param()

	$g1 = 'Grundlagen'
	$g2 = 'Ziel & Aufbewahrung'
	$g3 = 'Komprimierung & Performance'
	$g4 = 'Verschluesselung'
	$g5 = 'Bedingungen & Auswahl'
	$g6 = 'Dateinamen & Verzeichnisse'
	$g7 = 'Optionen'
	$g8 = 'Drittanbieter-Software'
	$g9 = 'Ausfuehrung'

	$defs = @(
		# --- Grundlagen -----------------------------------------------------------------------
		@{ Name = 'Databases'; Group = $g1; Type = 'Text'; Default = $null; Special = 'Databases'
			Help = 'Datenbankauswahl. Schluesselwoerter SYSTEM_DATABASES, USER_DATABASES, ALL_DATABASES, AVAILABILITY_GROUP_DATABASES; Platzhalter %; Ausschluss mit -. Beispiel: USER_DATABASES, -Db1, -Test%. Entweder @Databases oder @AvailabilityGroups.' }
		@{ Name = 'AvailabilityGroups'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Alle Datenbanken der genannten Availability Groups sichern (ALL_AVAILABILITY_GROUPS, Namen, %, -Ausschluss). Schliesst @Databases aus.' }
		@{ Name = 'BackupType'; Group = $g1; Type = 'Enum'; Default = $null; Values = @('FULL', 'DIFF', 'LOG'); Required = $true
			Help = 'Art der Sicherung: FULL, DIFF oder LOG. Pflichtparameter.' }
		@{ Name = 'Verify'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'RESTORE VERIFYONLY nach der Sicherung.' }
		@{ Name = 'Checksum'; Group = $g1; Type = 'YN'; Default = $null
			Help = 'Pruefsummen beim Sichern bilden (WITH CHECKSUM). Ohne Angabe gilt die Serverkonfiguration.' }
		@{ Name = 'CopyOnly'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'COPY_ONLY-Sicherung: unterbricht die Sicherungskette nicht.' }
		@{ Name = 'ChangeBackupType'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'DIFF/LOG automatisch zu FULL (bzw. LOG zu DIFF/FULL) hochstufen, wenn keine passende Basissicherung existiert. Nur bei DIFF und LOG.' }
		@{ Name = 'Description'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Beschreibung des Backup-Sets (max. 255 Zeichen, LiteSpeed 128).' }
		@{ Name = 'BackupSetName'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Name des Backup-Sets (WITH NAME, max. 128 Zeichen).' }

		# --- Ziel & Aufbewahrung --------------------------------------------------------------
		@{ Name = 'Directory'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Folder'
			Help = 'Sicherungsverzeichnis(se), mehrere mit Komma (Striping). Leer = Standard-Backupverzeichnis der Instanz. NUL = Sicherung ins Nichts (Test).' }
		@{ Name = 'CleanupTime'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Alter in Stunden, ab dem alte Sicherungsdateien geloescht werden. Nicht bei URL. Beispiel: 168 = 7 Tage.' }
		@{ Name = 'CleanupMode'; Group = $g2; Type = 'Enum'; Default = 'AFTER_BACKUP'; Values = @('BEFORE_BACKUP', 'AFTER_BACKUP')
			Help = 'Alte Dateien vor oder nach der Sicherung loeschen.' }
		@{ Name = 'MirrorDirectory'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Folder'
			Help = 'Spiegelverzeichnis (MIRROR TO, Enterprise Edition). Gleiche Anzahl Verzeichnisse wie @Directory.' }
		@{ Name = 'MirrorCleanupTime'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Aufbewahrung in Stunden fuer das Spiegelverzeichnis.' }
		@{ Name = 'MirrorCleanupMode'; Group = $g2; Type = 'Enum'; Default = 'AFTER_BACKUP'; Values = @('BEFORE_BACKUP', 'AFTER_BACKUP')
			Help = 'Spiegel-Dateien vor oder nach der Sicherung loeschen.' }
		@{ Name = 'URL'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Sicherung nach Azure Blob Storage oder S3 (https://... bzw. s3://...). Schliesst @Directory aus.' }
		@{ Name = 'Credential'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Credential'
			Help = 'SQL-Server-Credential fuer den URL-Zugriff (Storage Account Key). Bei SAS/Managed Identity nicht noetig.' }
		@{ Name = 'MirrorURL'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Spiegelziel fuer URL-Sicherungen.' }
		@{ Name = 'BackupOptions'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Zusaetzliche BACKUP_OPTIONS als JSON (nur URL / S3), z.B. {"s3": {"region":"us-west-2"}}.' }
		@{ Name = 'ExpireDate'; Group = $g2; Type = 'Date'; Default = $null
			Help = 'Ablaufdatum des Backup-Sets (nur LiteSpeed). Format yyyy-MM-dd oder yyyy-MM-dd HH:mm.' }
		@{ Name = 'RetainDays'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Aufbewahrung in Tagen fuer das Backup-Set (nur LiteSpeed).' }

		# --- Komprimierung & Performance ------------------------------------------------------
		@{ Name = 'Compress'; Group = $g3; Type = 'YN'; Default = $null
			Help = 'Sicherungskomprimierung. Ohne Angabe gilt die Serverkonfiguration (backup compression default).' }
		@{ Name = 'CompressionAlgorithm'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('MS_XPRESS', 'QAT_DEFLATE', 'ZSTD')
			Help = 'Komprimierungsalgorithmus: MS_XPRESS / QAT_DEFLATE ab SQL 2022 (QAT nur Standard/Enterprise), ZSTD ab SQL 2025. Nicht mit Drittanbieter-Software.' }
		@{ Name = 'CompressionLevel'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('LOW', 'MEDIUM', 'HIGH')
			Help = 'Komprimierungsstufe fuer native Sicherung (ab SQL 2025).' }
		@{ Name = 'BlockSize'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('512', '1024', '2048', '4096', '8192', '16384', '32768', '65536'); Numeric = $true
			Help = 'Physische Blockgroesse in Byte.' }
		@{ Name = 'BufferCount'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Anzahl I/O-Puffer. Zusammen mit MaxTransferSize der wichtigste Tuning-Hebel; zu hohe Werte koennen Out-of-Memory verursachen.' }
		@{ Name = 'MaxTransferSize'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Groesste Transfereinheit in Byte, Vielfaches von 65536, max. 20971520 (20 MB). Typisch 4194304 (4 MB).' }
		@{ Name = 'NumberOfFiles'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Anzahl Sicherungsdateien (Striping), 1-64. Bei >1 muss der Dateiname {FileNumber} enthalten.' }
		@{ Name = 'MinBackupSizeForMultipleFiles'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Erst ab dieser Sicherungsgroesse (MB) mehrere Dateien verwenden. Erfordert @NumberOfFiles.' }
		@{ Name = 'MaxFileSize'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Maximale Dateigroesse in MB - Anzahl Dateien wird daraus berechnet. Schliesst @NumberOfFiles aus.' }
		@{ Name = 'AdaptiveCompression'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('SIZE', 'SPEED')
			Help = 'Adaptive Komprimierung (nur LiteSpeed).' }
		@{ Name = 'CompressionLevelNumeric'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Numerische Stufe fuer Drittanbieter: LiteSpeed 0-8, SQL Backup 0-4, SQLsafe 1-4.' }
		@{ Name = 'Threads'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Anzahl Threads (nur LiteSpeed 1-32, SQL Backup 2-32, SQLsafe 1-64).' }
		@{ Name = 'Throttle'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Maximale CPU-Nutzung in Prozent 1-100 (nur LiteSpeed).' }

		# --- Verschluesselung -----------------------------------------------------------------
		@{ Name = 'Encrypt'; Group = $g4; Type = 'YN'; Default = 'N'
			Help = 'Sicherung verschluesseln. Nativ: Algorithmus plus Serverzertifikat ODER asymmetrischer Schluessel.' }
		@{ Name = 'EncryptionAlgorithm'; Group = $g4; Type = 'Enum'; Default = $null
			Values = @('AES_128', 'AES_192', 'AES_256', 'TRIPLE_DES_3KEY', 'RC2_40', 'RC2_56', 'RC2_112', 'RC2_128', 'RC4_128')
			Help = 'Nativ: AES_128/192/256, TRIPLE_DES_3KEY. LiteSpeed zusaetzlich RC2/RC4. SQL Backup/SQLsafe: AES_128/256.' }
		@{ Name = 'ServerCertificate'; Group = $g4; Type = 'Text'; Default = $null; Special = 'Certificate'
			Help = 'Zertifikat in master (sys.certificates) fuer native Verschluesselung.' }
		@{ Name = 'ServerAsymmetricKey'; Group = $g4; Type = 'Text'; Default = $null; Special = 'AsymmetricKey'
			Help = 'Asymmetrischer Schluessel in master (EKM) fuer native Verschluesselung.' }
		@{ Name = 'EncryptionKey'; Group = $g4; Type = 'Text'; Default = $null; Secret = $true
			Help = 'Schluessel/Passwort fuer Drittanbieter-Verschluesselung. Achtung: steht im Klartext im Befehl.' }

		# --- Bedingungen & Auswahl ------------------------------------------------------------
		@{ Name = 'Updateability'; Group = $g5; Type = 'Enum'; Default = 'ALL'; Values = @('READ_ONLY', 'READ_WRITE', 'ALL')
			Help = 'Nur schreibgeschuetzte, nur beschreibbare oder alle Datenbanken.' }
		@{ Name = 'OverrideBackupPreference'; Group = $g5; Type = 'YN'; Default = 'N'
			Help = 'AG-Sicherungspraeferenz (automated_backup_preference) ignorieren.' }
		@{ Name = 'ExcludeLogShippedFromLogBackup'; Group = $g5; Type = 'YN'; Default = 'Y'
			Help = 'Log-Shipping-Datenbanken von LOG-Sicherungen ausnehmen.' }
		@{ Name = 'MinModificationLevel'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'DIFF nur bis zu diesem Aenderungsgrad (%), darueber FULL. Nur DIFF mit ChangeBackupType = Y.' }
		@{ Name = 'MinDatabaseSizeForDifferentialBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'Datenbanken unter dieser Groesse (MB) voll statt differenziell sichern. Nur DIFF.' }
		@{ Name = 'MinLogSizeSinceLastLogBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'LOG nur, wenn seit der letzten Log-Sicherung mindestens so viel Log (MB) entstanden ist. Nur zusammen mit MinTimeSinceLastLogBackup.' }
		@{ Name = 'MinTimeSinceLastLogBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = '... oder wenn die letzte Log-Sicherung mindestens so lange (Sekunden) her ist. Nur zusammen mit MinLogSizeSinceLastLogBackup.' }
		@{ Name = 'AllowNonCopyOnlyBackupsOnForwarder'; Group = $g5; Type = 'YN'; Default = 'N'
			Help = 'Nicht-COPY_ONLY-Sicherungen auf dem Forwarder einer Distributed AG erlauben.' }

		# --- Dateinamen & Verzeichnisse -------------------------------------------------------
		@{ Name = 'DirectoryStructure'; Group = $g6; Type = 'Text'; Default = '{ServerName}${InstanceName}{DirectorySeparator}{DatabaseName}{DirectorySeparator}{BackupType}_{Partial}_{CopyOnly}'; Special = 'Token'
			Help = 'Verzeichnisstruktur unterhalb von @Directory. Leer lassen = Ola-Standard. CleanupTime braucht {DatabaseName} und {BackupType}.' }
		@{ Name = 'AvailabilityGroupDirectoryStructure'; Group = $g6; Type = 'Text'; Default = '{ClusterName}${AvailabilityGroupName}{DirectorySeparator}{DatabaseName}{DirectorySeparator}{BackupType}_{Partial}_{CopyOnly}'; Special = 'Token'
			Help = 'Verzeichnisstruktur fuer AG-Datenbanken.' }
		@{ Name = 'DirectoryStructureCase'; Group = $g6; Type = 'Enum'; Default = $null; Values = @('LOWER', 'UPPER')
			Help = 'Verzeichnisnamen in Klein- oder Grossbuchstaben.' }
		@{ Name = 'FileName'; Group = $g6; Type = 'Text'; Default = '{ServerName}${InstanceName}_{DatabaseName}_{BackupType}_{Partial}_{CopyOnly}_{Year}{Month}{Day}_{Hour}{Minute}{Second}_{FileNumber}.{FileExtension}'; Special = 'Token'
			Help = 'Dateinamensschema. Muss auf .{FileExtension} enden, keine Pfadtrenner.' }
		@{ Name = 'AvailabilityGroupFileName'; Group = $g6; Type = 'Text'; Default = '{ClusterName}${AvailabilityGroupName}_{DatabaseName}_{BackupType}_{Partial}_{CopyOnly}_{Year}{Month}{Day}_{Hour}{Minute}{Second}_{FileNumber}.{FileExtension}'; Special = 'Token'
			Help = 'Dateinamensschema fuer AG-Datenbanken.' }
		@{ Name = 'FileNameCase'; Group = $g6; Type = 'Enum'; Default = $null; Values = @('LOWER', 'UPPER')
			Help = 'Dateinamen in Klein- oder Grossbuchstaben.' }
		@{ Name = 'TokenTimezone'; Group = $g6; Type = 'Enum'; Default = 'LOCAL'; Values = @('LOCAL', 'UTC')
			Help = 'Zeitzone fuer die Datums-/Zeit-Tokens.' }
		@{ Name = 'FileExtensionFull'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'Dateiendung fuer FULL ohne Punkt (Standard bak).' }
		@{ Name = 'FileExtensionDiff'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'Dateiendung fuer DIFF ohne Punkt (Standard bak).' }
		@{ Name = 'FileExtensionLog'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'Dateiendung fuer LOG ohne Punkt (Standard trn).' }
		@{ Name = 'DirectoryCheck'; Group = $g6; Type = 'YN'; Default = 'Y'
			Help = 'Vor der Sicherung pruefen, ob die Verzeichnisse existieren.' }

		# --- Optionen -------------------------------------------------------------------------
		@{ Name = 'ReadWriteFileGroups'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Partielle Sicherung nur der beschreibbaren Dateigruppen. Nicht bei LOG.' }
		@{ Name = 'NoRecovery'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Tail-Log-Sicherung WITH NORECOVERY (Datenbank geht in RESTORING). Nur LOG.' }
		@{ Name = 'Init'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Vorhandene Backup-Sets in der Datei ueberschreiben (WITH INIT). Nicht bei LOG.' }
		@{ Name = 'Format'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Medium neu formatieren (WITH FORMAT). Nicht bei LOG.' }
		@{ Name = 'Stats'; Group = $g7; Type = 'Int'; Default = $null
			Help = 'Fortschrittsmeldung alle n Prozent (WITH STATS), 1-100.' }
		@{ Name = 'ObjectLevelRecoveryMap'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Object Level Recovery Map erzeugen (nur LiteSpeed, nicht LOG).' }

		# --- Drittanbieter --------------------------------------------------------------------
		@{ Name = 'BackupSoftware'; Group = $g8; Type = 'Enum'; Default = $null; Values = @('LITESPEED', 'SQLBACKUP', 'SQLSAFE', 'DATA_DOMAIN_BOOST')
			Help = 'Drittanbieter-Sicherungssoftware. Leer = native SQL-Server-Sicherung.' }
		@{ Name = 'DataDomainBoostHost'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: Hostname (Pflicht bei DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostUser'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: Benutzer (Pflicht bei DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostDevicePath'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: Device-Pfad (Pflicht bei DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostLockboxPath'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: Lockbox-Pfad.' }
		@{ Name = 'DataDomainBoostNoOutputTable'; Group = $g8; Type = 'YN'; Default = 'N'
			Help = 'Data Domain Boost: keine Ausgabetabelle erzeugen.' }

		# --- Ausfuehrung ----------------------------------------------------------------------
		@{ Name = 'DatabaseOrder'; Group = $g9; Type = 'Enum'; Default = $null
			Values = @('DATABASE_NAME_ASC', 'DATABASE_NAME_DESC', 'DATABASE_SIZE_ASC', 'DATABASE_SIZE_DESC', 'LOG_SIZE_SINCE_LAST_LOG_BACKUP_ASC', 'LOG_SIZE_SINCE_LAST_LOG_BACKUP_DESC')
			Help = 'Reihenfolge, in der die Datenbanken gesichert werden.' }
		@{ Name = 'DatabasesInParallel'; Group = $g9; Type = 'YN'; Default = 'N'
			Help = 'Mehrere Jobs teilen sich die Datenbanken ueber eine Queue (braucht dbo.Queue/QueueDatabase).' }
		@{ Name = 'StringDelimiter'; Group = $g9; Type = 'Text'; Default = ','
			Help = 'Trennzeichen fuer Listen in @Databases, @Directory usw. (genau ein Zeichen).' }
		@{ Name = 'LogToTable'; Group = $g9; Type = 'YN'; Default = 'N'
			Help = 'Befehle in dbo.CommandLog protokollieren. Dringend empfohlen.' }
		@{ Name = 'Execute'; Group = $g9; Type = 'YN'; Default = 'Y'
			Help = 'N = nur Befehle ausgeben, nichts ausfuehren (Trockenlauf).' }
	)

	foreach ($d in $defs) {
		[pscustomobject]@{
			Name     = $d.Name
			Group    = $d.Group
			Type     = $d.Type
			Default  = $d.Default
			Values   = if ($d.Values) { [string[]]$d.Values } else { @() }
			Numeric  = [bool]$d.Numeric
			Required = [bool]$d.Required
			Secret   = [bool]$d.Secret
			Special  = $d.Special
			Help     = $d.Help
		}
	}
}
