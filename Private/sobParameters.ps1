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

	$g1 = 'Basics'
	$g2 = 'Destination & Retention'
	$g3 = 'Compression & Performance'
	$g4 = 'Encryption'
	$g5 = 'Conditions & Selection'
	$g6 = 'File Names & Directories'
	$g7 = 'Options'
	$g8 = 'Third-Party Software'
	$g9 = 'Execution'

	$defs = @(
		# --- Grundlagen -----------------------------------------------------------------------
		@{ Name = 'Databases'; Group = $g1; Type = 'Text'; Default = $null; Special = 'Databases'
			Help = 'Database selection. Keywords SYSTEM_DATABASES, USER_DATABASES, ALL_DATABASES, AVAILABILITY_GROUP_DATABASES; wildcard %; exclude with -. Example: USER_DATABASES, -Db1, -Test%. Use either @Databases or @AvailabilityGroups.' }
		@{ Name = 'AvailabilityGroups'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Back up all databases of the named availability groups (ALL_AVAILABILITY_GROUPS, names, %, -exclusion). Excludes @Databases.' }
		@{ Name = 'BackupType'; Group = $g1; Type = 'Enum'; Default = $null; Values = @('FULL', 'DIFF', 'LOG'); Required = $true
			Help = 'Backup type: FULL, DIFF or LOG. Required.' }
		@{ Name = 'Verify'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'RESTORE VERIFYONLY after the backup.' }
		@{ Name = 'Checksum'; Group = $g1; Type = 'YN'; Default = $null
			Help = 'Compute checksums during the backup (WITH CHECKSUM). If not set, the server configuration applies.' }
		@{ Name = 'CopyOnly'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'COPY_ONLY backup: does not break the backup chain.' }
		@{ Name = 'ChangeBackupType'; Group = $g1; Type = 'YN'; Default = 'N'
			Help = 'Promote DIFF/LOG to FULL (or LOG to DIFF/FULL) automatically if no suitable base backup exists. DIFF and LOG only.' }
		@{ Name = 'Description'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Backup set description (max. 255 characters, LiteSpeed 128).' }
		@{ Name = 'BackupSetName'; Group = $g1; Type = 'Text'; Default = $null
			Help = 'Backup set name (WITH NAME, max. 128 characters).' }

		# --- Ziel & Aufbewahrung --------------------------------------------------------------
		@{ Name = 'Directory'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Folder'
			Help = 'Backup directory or directories, several separated by commas (striping). Empty = default backup directory of the instance. NUL = back up to nowhere (test).' }
		@{ Name = 'CleanupTime'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Age in hours after which old backup files are deleted. Not with URL. Example: 168 = 7 days.' }
		@{ Name = 'CleanupMode'; Group = $g2; Type = 'Enum'; Default = 'AFTER_BACKUP'; Values = @('BEFORE_BACKUP', 'AFTER_BACKUP')
			Help = 'Delete old files before or after the backup.' }
		@{ Name = 'MirrorDirectory'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Folder'
			Help = 'Mirror directory (MIRROR TO, Enterprise Edition). Same number of directories as @Directory.' }
		@{ Name = 'MirrorCleanupTime'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Retention in hours for the mirror directory.' }
		@{ Name = 'MirrorCleanupMode'; Group = $g2; Type = 'Enum'; Default = 'AFTER_BACKUP'; Values = @('BEFORE_BACKUP', 'AFTER_BACKUP')
			Help = 'Delete mirror files before or after the backup.' }
		@{ Name = 'URL'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Back up to Azure Blob Storage or S3 (https://... or s3://...). Excludes @Directory.' }
		@{ Name = 'Credential'; Group = $g2; Type = 'Text'; Default = $null; Special = 'Credential'
			Help = 'SQL Server credential for URL access (storage account key). Not needed with SAS / managed identity.' }
		@{ Name = 'MirrorURL'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Mirror target for URL backups.' }
		@{ Name = 'BackupOptions'; Group = $g2; Type = 'Text'; Default = $null
			Help = 'Additional BACKUP_OPTIONS as JSON (URL / S3 only), e.g. {"s3": {"region":"us-west-2"}}.' }
		@{ Name = 'ExpireDate'; Group = $g2; Type = 'Date'; Default = $null
			Help = 'Expiration date of the backup set (LiteSpeed only). Format yyyy-MM-dd or yyyy-MM-dd HH:mm.' }
		@{ Name = 'RetainDays'; Group = $g2; Type = 'Int'; Default = $null
			Help = 'Retention in days for the backup set (LiteSpeed only).' }

		# --- Komprimierung & Performance ------------------------------------------------------
		@{ Name = 'Compress'; Group = $g3; Type = 'YN'; Default = $null
			Help = 'Backup compression. If not set, the server configuration applies (backup compression default).' }
		@{ Name = 'CompressionAlgorithm'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('MS_XPRESS', 'QAT_DEFLATE', 'ZSTD')
			Help = 'Compression algorithm: MS_XPRESS / QAT_DEFLATE from SQL 2022 (QAT Standard/Enterprise only), ZSTD from SQL 2025. Not with third-party software.' }
		@{ Name = 'CompressionLevel'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('LOW', 'MEDIUM', 'HIGH')
			Help = 'Compression level for native backups (SQL 2025 and later).' }
		@{ Name = 'BlockSize'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('512', '1024', '2048', '4096', '8192', '16384', '32768', '65536'); Numeric = $true
			Help = 'Physical block size in bytes.' }
		@{ Name = 'BufferCount'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Number of I/O buffers. Together with MaxTransferSize the main tuning lever; values that are too high can cause out-of-memory errors.' }
		@{ Name = 'MaxTransferSize'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Largest transfer unit in bytes, multiple of 65536, max. 20971520 (20 MB). Typically 4194304 (4 MB).' }
		@{ Name = 'NumberOfFiles'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Number of backup files (striping), 1-64. With more than 1, the file name must contain {FileNumber}.' }
		@{ Name = 'MinBackupSizeForMultipleFiles'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Use multiple files only from this backup size (MB) on. Requires @NumberOfFiles.' }
		@{ Name = 'MaxFileSize'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Maximum file size in MB; the number of files is calculated from it. Excludes @NumberOfFiles.' }
		@{ Name = 'AdaptiveCompression'; Group = $g3; Type = 'Enum'; Default = $null; Values = @('SIZE', 'SPEED')
			Help = 'Adaptive compression (LiteSpeed only).' }
		@{ Name = 'CompressionLevelNumeric'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Numeric level for third-party software: LiteSpeed 0-8, SQL Backup 0-4, SQLsafe 1-4.' }
		@{ Name = 'Threads'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Number of threads (only LiteSpeed 1-32, SQL Backup 2-32, SQLsafe 1-64).' }
		@{ Name = 'Throttle'; Group = $g3; Type = 'Int'; Default = $null
			Help = 'Maximum CPU usage in percent, 1-100 (LiteSpeed only).' }

		# --- Verschluesselung -----------------------------------------------------------------
		@{ Name = 'Encrypt'; Group = $g4; Type = 'YN'; Default = 'N'
			Help = 'Encrypt the backup. Native: algorithm plus server certificate OR asymmetric key.' }
		@{ Name = 'EncryptionAlgorithm'; Group = $g4; Type = 'Enum'; Default = $null
			Values = @('AES_128', 'AES_192', 'AES_256', 'TRIPLE_DES_3KEY', 'RC2_40', 'RC2_56', 'RC2_112', 'RC2_128', 'RC4_128')
			Help = 'Native: AES_128/192/256, TRIPLE_DES_3KEY. LiteSpeed also RC2/RC4. SQL Backup/SQLsafe: AES_128/256.' }
		@{ Name = 'ServerCertificate'; Group = $g4; Type = 'Text'; Default = $null; Special = 'Certificate'
			Help = 'Certificate in master (sys.certificates) for native encryption.' }
		@{ Name = 'ServerAsymmetricKey'; Group = $g4; Type = 'Text'; Default = $null; Special = 'AsymmetricKey'
			Help = 'Asymmetric key in master (EKM) for native encryption.' }
		@{ Name = 'EncryptionKey'; Group = $g4; Type = 'Text'; Default = $null; Secret = $true
			Help = 'Key/password for third-party encryption. Caution: it appears in plain text in the command.' }

		# --- Bedingungen & Auswahl ------------------------------------------------------------
		@{ Name = 'Updateability'; Group = $g5; Type = 'Enum'; Default = 'ALL'; Values = @('READ_ONLY', 'READ_WRITE', 'ALL')
			Help = 'Read-only, read-write or all databases.' }
		@{ Name = 'OverrideBackupPreference'; Group = $g5; Type = 'YN'; Default = 'N'
			Help = 'Ignore the AG backup preference (automated_backup_preference).' }
		@{ Name = 'ExcludeLogShippedFromLogBackup'; Group = $g5; Type = 'YN'; Default = 'Y'
			Help = 'Exclude log shipping databases from LOG backups.' }
		@{ Name = 'MinModificationLevel'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'DIFF only up to this modification level (%), above it FULL. Only DIFF with ChangeBackupType = Y.' }
		@{ Name = 'MinDatabaseSizeForDifferentialBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'Back up databases below this size (MB) as FULL instead of DIFF. DIFF only.' }
		@{ Name = 'MinLogSizeSinceLastLogBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = 'LOG only if at least this much log (MB) was generated since the last log backup. Only together with MinTimeSinceLastLogBackup.' }
		@{ Name = 'MinTimeSinceLastLogBackup'; Group = $g5; Type = 'Int'; Default = $null
			Help = '... or if the last log backup is at least this long ago (seconds). Only together with MinLogSizeSinceLastLogBackup.' }
		@{ Name = 'AllowNonCopyOnlyBackupsOnForwarder'; Group = $g5; Type = 'YN'; Default = 'N'
			Help = 'Allow non-COPY_ONLY backups on the forwarder of a distributed AG.' }

		# --- Dateinamen & Verzeichnisse -------------------------------------------------------
		@{ Name = 'DirectoryStructure'; Group = $g6; Type = 'Text'; Default = '{ServerName}${InstanceName}{DirectorySeparator}{DatabaseName}{DirectorySeparator}{BackupType}_{Partial}_{CopyOnly}'; Special = 'Token'
			Help = 'Directory structure below @Directory. Empty = Ola default. CleanupTime needs {DatabaseName} and {BackupType}.' }
		@{ Name = 'AvailabilityGroupDirectoryStructure'; Group = $g6; Type = 'Text'; Default = '{ClusterName}${AvailabilityGroupName}{DirectorySeparator}{DatabaseName}{DirectorySeparator}{BackupType}_{Partial}_{CopyOnly}'; Special = 'Token'
			Help = 'Directory structure for AG databases.' }
		@{ Name = 'DirectoryStructureCase'; Group = $g6; Type = 'Enum'; Default = $null; Values = @('LOWER', 'UPPER')
			Help = 'Directory names in lower or upper case.' }
		@{ Name = 'FileName'; Group = $g6; Type = 'Text'; Default = '{ServerName}${InstanceName}_{DatabaseName}_{BackupType}_{Partial}_{CopyOnly}_{Year}{Month}{Day}_{Hour}{Minute}{Second}_{FileNumber}.{FileExtension}'; Special = 'Token'
			Help = 'File name pattern. Must end with .{FileExtension}, no path separators.' }
		@{ Name = 'AvailabilityGroupFileName'; Group = $g6; Type = 'Text'; Default = '{ClusterName}${AvailabilityGroupName}_{DatabaseName}_{BackupType}_{Partial}_{CopyOnly}_{Year}{Month}{Day}_{Hour}{Minute}{Second}_{FileNumber}.{FileExtension}'; Special = 'Token'
			Help = 'File name pattern for AG databases.' }
		@{ Name = 'FileNameCase'; Group = $g6; Type = 'Enum'; Default = $null; Values = @('LOWER', 'UPPER')
			Help = 'File names in lower or upper case.' }
		@{ Name = 'TokenTimezone'; Group = $g6; Type = 'Enum'; Default = 'LOCAL'; Values = @('LOCAL', 'UTC')
			Help = 'Time zone for the date/time tokens.' }
		@{ Name = 'FileExtensionFull'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'File extension for FULL without a dot (default bak).' }
		@{ Name = 'FileExtensionDiff'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'File extension for DIFF without a dot (default bak).' }
		@{ Name = 'FileExtensionLog'; Group = $g6; Type = 'Text'; Default = $null
			Help = 'File extension for LOG without a dot (default trn).' }
		@{ Name = 'DirectoryCheck'; Group = $g6; Type = 'YN'; Default = 'Y'
			Help = 'Check before the backup that the directories exist.' }

		# --- Optionen -------------------------------------------------------------------------
		@{ Name = 'ReadWriteFileGroups'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Partial backup of the read-write filegroups only. Not with LOG.' }
		@{ Name = 'NoRecovery'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Tail-log backup WITH NORECOVERY (the database goes into RESTORING). LOG only.' }
		@{ Name = 'Init'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Overwrite existing backup sets in the file (WITH INIT). Not with LOG.' }
		@{ Name = 'Format'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Reformat the media (WITH FORMAT). Not with LOG.' }
		@{ Name = 'Stats'; Group = $g7; Type = 'Int'; Default = $null
			Help = 'Progress message every n percent (WITH STATS), 1-100.' }
		@{ Name = 'ObjectLevelRecoveryMap'; Group = $g7; Type = 'YN'; Default = 'N'
			Help = 'Create an object level recovery map (LiteSpeed only, not with LOG).' }

		# --- Drittanbieter --------------------------------------------------------------------
		@{ Name = 'BackupSoftware'; Group = $g8; Type = 'Enum'; Default = $null; Values = @('LITESPEED', 'SQLBACKUP', 'SQLSAFE', 'DATA_DOMAIN_BOOST')
			Help = 'Third-party backup software. Empty = native SQL Server backup.' }
		@{ Name = 'DataDomainBoostHost'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: host name (required with DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostUser'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: user (required with DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostDevicePath'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: device path (required with DATA_DOMAIN_BOOST).' }
		@{ Name = 'DataDomainBoostLockboxPath'; Group = $g8; Type = 'Text'; Default = $null
			Help = 'Data Domain Boost: lockbox path.' }
		@{ Name = 'DataDomainBoostNoOutputTable'; Group = $g8; Type = 'YN'; Default = 'N'
			Help = 'Data Domain Boost: do not create an output table.' }

		# --- Ausfuehrung ----------------------------------------------------------------------
		@{ Name = 'DatabaseOrder'; Group = $g9; Type = 'Enum'; Default = $null
			Values = @('DATABASE_NAME_ASC', 'DATABASE_NAME_DESC', 'DATABASE_SIZE_ASC', 'DATABASE_SIZE_DESC', 'LOG_SIZE_SINCE_LAST_LOG_BACKUP_ASC', 'LOG_SIZE_SINCE_LAST_LOG_BACKUP_DESC')
			Help = 'Order in which the databases are backed up.' }
		@{ Name = 'DatabasesInParallel'; Group = $g9; Type = 'YN'; Default = 'N'
			Help = 'Several jobs share the databases through a queue (needs dbo.Queue/QueueDatabase).' }
		@{ Name = 'StringDelimiter'; Group = $g9; Type = 'Text'; Default = ','
			Help = 'Delimiter for lists in @Databases, @Directory etc. (exactly one character).' }
		@{ Name = 'LogToTable'; Group = $g9; Type = 'YN'; Default = 'N'
			Help = 'Log the commands to dbo.CommandLog. Strongly recommended.' }
		@{ Name = 'Execute'; Group = $g9; Type = 'YN'; Default = 'Y'
			Help = 'N = only print the commands, execute nothing (dry run).' }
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
