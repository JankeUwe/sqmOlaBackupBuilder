function Test-sqmOlaBackupParameter {
	<#
	.SYNOPSIS
		Prueft eine DatabaseBackup-Parameterkombination offline gegen Olas Regeln.

	.DESCRIPTION
		Bildet die serverunabhaengigen Pruefungen aus dem Parameterblock von dbo.DatabaseBackup nach
		(Version 2026-06-29), damit Fehler schon beim Zusammenklicken auffallen und nicht erst im
		Agent-Job. Serverabhaengiges (Edition, Version, vorhandene Zertifikate/Credentials) prueft
		erst der Trockenlauf mit @Execute = 'N' gegen die Instanz.

		Ausgabe: Objekte mit Severity (Error/Warning), Parameter und Message. Leere Ausgabe = ok.

	.EXAMPLE
		Test-sqmOlaBackupParameter -Parameter @{ Databases = 'USER_DATABASES'; BackupType = 'LOG'; Init = 'Y' }
	#>
	[CmdletBinding()]
	param([Parameter(Mandatory)][hashtable]$Parameter)

	$P = @{}
	foreach ($k in $Parameter.Keys) {
		$v = $Parameter[$k]
		if ($null -eq $v) { continue }
		$s = ([string]$v).Trim()
		if ($s -ne '') { $P[$k] = $s }
	}
	$has = { param($n) $P.ContainsKey($n) }
	$val = { param($n) if ($P.ContainsKey($n)) { $P[$n] } else { $null } }
	$int = { param($n) $x = 0L; if ($P.ContainsKey($n) -and [long]::TryParse($P[$n], [ref]$x)) { $x } else { $null } }
	$out = New-Object System.Collections.Generic.List[object]
	$err = { param($p, $m) $out.Add([pscustomobject]@{ Severity = 'Error'; Parameter = $p; Message = $m }) }
	$warn = { param($p, $m) $out.Add([pscustomobject]@{ Severity = 'Warning'; Parameter = $p; Message = $m }) }

	$bt = & $val 'BackupType'
	$sw = & $val 'BackupSoftware'
	$yes = { param($n) (& $val $n) -eq 'Y' }

	# Typpruefung
	foreach ($d in Get-sobParameterDefinition) {
		if (-not (& $has $d.Name)) { continue }
		$v = $P[$d.Name]
		if ($d.Type -eq 'Int') {
			$x = 0L; if (-not [long]::TryParse($v, [ref]$x)) { & $err $d.Name "'$v' ist keine Ganzzahl." }
		} elseif ($d.Type -eq 'Date') {
			if (-not (ConvertTo-sobDate $v)) { & $err $d.Name "'$v' ist kein gueltiges Datum (yyyy-MM-dd [HH:mm])." }
		} elseif ($d.Type -eq 'YN') {
			if ($v -notin 'Y', 'N') { & $err $d.Name 'Nur Y oder N erlaubt.' }
		} elseif ($d.Type -eq 'Enum') {
			if ($v -notin $d.Values) { & $err $d.Name ("Ungueltiger Wert. Erlaubt: {0}" -f ($d.Values -join ', ')) }
		}
	}

	# Auswahl
	if (-not $bt) { & $err 'BackupType' 'Pflichtparameter: FULL, DIFF oder LOG waehlen.' }
	if (-not (& $has 'Databases') -and -not (& $has 'AvailabilityGroups')) { & $err 'Databases' '@Databases oder @AvailabilityGroups angeben.' }
	if ((& $has 'Databases') -and (& $has 'AvailabilityGroups')) { & $err 'AvailabilityGroups' '@Databases und @AvailabilityGroups schliessen sich aus.' }

	# Grundlagen
	if ((& $yes 'ChangeBackupType') -and $bt -and $bt -notin 'DIFF', 'LOG') { & $err 'ChangeBackupType' 'Nur bei BackupType DIFF oder LOG.' }
	if ((& $yes 'Verify') -and $sw -eq 'DATA_DOMAIN_BOOST') { & $err 'Verify' 'Verify wird mit DATA_DOMAIN_BOOST nicht unterstuetzt.' }
	if ((& $yes 'Verify') -and $sw -eq 'SQLSAFE' -and (& $yes 'Encrypt')) { & $err 'Verify' 'Verify mit SQLsafe-Verschluesselung nicht unterstuetzt.' }
	if ((& $yes 'Verify') -and (& $val 'Directory') -eq 'NUL') { & $err 'Verify' 'Verify bei Directory = NUL nicht moeglich.' }
	if ((& $has 'Description') -and (& $val 'Description').Length -gt 255) { & $err 'Description' 'Maximal 255 Zeichen.' }
	if ($sw -eq 'LITESPEED' -and (& $has 'Description') -and (& $val 'Description').Length -gt 128) { & $err 'Description' 'LiteSpeed: maximal 128 Zeichen.' }
	if ((& $has 'BackupSetName') -and (& $val 'BackupSetName').Length -gt 128) { & $err 'BackupSetName' 'Maximal 128 Zeichen.' }

	# Ziel
	$url = & $has 'URL'
	if ($url -and (& $has 'Directory')) { & $err 'URL' '@URL und @Directory schliessen sich aus.' }
	if ($url -and (& $has 'MirrorDirectory')) { & $err 'URL' '@URL und @MirrorDirectory schliessen sich aus.' }
	if ($url -and $sw) { & $err 'URL' 'URL-Sicherung nicht mit Drittanbieter-Software.' }
	if ((& $has 'Credential') -and -not $url) { & $err 'Credential' '@Credential nur zusammen mit @URL.' }
	if ((& $has 'MirrorURL') -and -not $url) { & $err 'MirrorURL' '@MirrorURL nur zusammen mit @URL.' }
	if ((& $has 'MirrorURL') -and ((& $has 'Directory') -or (& $has 'MirrorDirectory'))) { & $err 'MirrorURL' '@MirrorURL nicht zusammen mit Verzeichnissen.' }
	if ((& $has 'MirrorURL') -and $sw) { & $err 'MirrorURL' '@MirrorURL nicht mit Drittanbieter-Software.' }
	if ((& $has 'BackupOptions') -and -not $url) { & $err 'BackupOptions' '@BackupOptions nur zusammen mit @URL.' }
	if ((& $has 'CleanupTime') -and $url) { & $err 'CleanupTime' 'CleanupTime wird bei URL-Sicherung nicht unterstuetzt.' }
	if ((& $has 'CleanupTime') -and (& $val 'Directory') -eq 'NUL') { & $err 'CleanupTime' 'CleanupTime bei Directory = NUL sinnlos.' }
	$x = & $int 'CleanupTime'; if ($null -ne $x -and $x -lt 0) { & $err 'CleanupTime' 'Darf nicht negativ sein.' }
	if ((& $has 'MirrorCleanupTime') -and -not (& $has 'MirrorDirectory')) { & $err 'MirrorCleanupTime' 'Nur zusammen mit @MirrorDirectory.' }
	if ((& $has 'MirrorDirectory') -and (& $has 'Directory')) {
		$dc = @((& $val 'Directory').Split(',')).Count; $mc = @((& $val 'MirrorDirectory').Split(',')).Count
		if ($dc -ne $mc) { & $err 'MirrorDirectory' "Gleiche Anzahl Verzeichnisse wie @Directory noetig ($dc vs. $mc)." }
	}
	if ((& $has 'ExpireDate') -and $sw -ne 'LITESPEED') { & $err 'ExpireDate' 'Nur mit BackupSoftware = LITESPEED.' }
	if ((& $has 'RetainDays') -and $sw -ne 'LITESPEED') { & $err 'RetainDays' 'Nur mit BackupSoftware = LITESPEED.' }
	if ((& $has 'CleanupTime') -and -not $url) {
		$ds = & $val 'DirectoryStructure'
		if ($ds) {
			if ($ds -notlike '*{DatabaseName}*') { & $err 'DirectoryStructure' 'Bei CleanupTime muss {DatabaseName} enthalten sein.' }
			if ($ds -notlike '*{BackupType}*') { & $err 'DirectoryStructure' 'Bei CleanupTime muss {BackupType} enthalten sein.' }
			if ((& $yes 'CopyOnly') -and $ds -notlike '*{CopyOnly}*') { & $err 'DirectoryStructure' 'Bei CleanupTime + CopyOnly muss {CopyOnly} enthalten sein.' }
		}
	}
	if (-not (& $has 'CleanupTime') -and -not $url -and (& $val 'Directory') -ne 'NUL' -and -not (& $yes 'CopyOnly')) {
		& $warn 'CleanupTime' 'Keine CleanupTime: alte Sicherungsdateien werden nie geloescht.'
	}

	# Komprimierung
	if ((& $yes 'Compress') -and $sw -and $null -ne (& $int 'CompressionLevelNumeric') -and (& $int 'CompressionLevelNumeric') -eq 0) { & $err 'Compress' 'Compress = Y widerspricht CompressionLevelNumeric = 0.' }
	if ((& $has 'CompressionAlgorithm') -and $sw) { & $err 'CompressionAlgorithm' 'Nur bei nativer Sicherung (ohne BackupSoftware).' }
	if ((& $has 'CompressionLevel') -and $sw) { & $err 'CompressionLevel' 'Nur bei nativer Sicherung (ohne BackupSoftware).' }
	if ((& $val 'CompressionAlgorithm') -eq 'ZSTD' -or (& $has 'CompressionLevel')) { & $warn 'CompressionAlgorithm' 'ZSTD / CompressionLevel erfordern SQL Server 2025.' }
	elseif (& $has 'CompressionAlgorithm') { & $warn 'CompressionAlgorithm' 'CompressionAlgorithm erfordert SQL Server 2022 oder neuer.' }
	if ((& $has 'CompressionLevelNumeric') -and -not $sw) { & $err 'CompressionLevelNumeric' 'Nur mit Drittanbieter-Software; nativ @CompressionLevel verwenden.' }
	$cln = & $int 'CompressionLevelNumeric'
	if ($null -ne $cln) {
		if ($sw -eq 'LITESPEED' -and ($cln -lt 0 -or $cln -gt 8)) { & $err 'CompressionLevelNumeric' 'LiteSpeed: 0-8.' }
		if ($sw -eq 'SQLBACKUP' -and ($cln -lt 0 -or $cln -gt 4)) { & $err 'CompressionLevelNumeric' 'SQL Backup: 0-4.' }
		if ($sw -eq 'SQLSAFE' -and ($cln -lt 1 -or $cln -gt 4)) { & $err 'CompressionLevelNumeric' 'SQLsafe: 1-4.' }
		if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err 'CompressionLevelNumeric' 'Nicht mit DATA_DOMAIN_BOOST.' }
	}
	foreach ($n in 'BlockSize', 'BufferCount', 'MaxTransferSize') {
		if ((& $has $n) -and $sw -in 'SQLSAFE', 'DATA_DOMAIN_BOOST') { & $err $n "Nicht mit $sw." }
		if ((& $has $n) -and $url -and (& $has 'Credential')) { & $err $n 'Nicht bei URL-Sicherung mit Credential (Page Blob).' }
	}
	if ((& $has 'BlockSize') -and $sw -eq 'SQLBACKUP') { & $err 'BlockSize' 'Nicht mit SQLBACKUP.' }
	if ((& $has 'BufferCount') -and $sw -eq 'SQLBACKUP') { & $err 'BufferCount' 'Nicht mit SQLBACKUP.' }
	$bc = & $int 'BufferCount'
	if ($null -ne $bc -and $bc -le 0) { & $err 'BufferCount' 'Muss groesser 0 sein.' }
	$mts = & $int 'MaxTransferSize'
	if ($null -ne $mts) {
		if ($mts -lt 65536 -or $mts -gt 20971520) { & $err 'MaxTransferSize' 'Erlaubt: 65536 bis 20971520.' }
		elseif ($mts % 65536 -ne 0) { & $err 'MaxTransferSize' 'Muss ein Vielfaches von 65536 sein.' }
		if ($mts -gt 1048576 -and $sw -eq 'SQLBACKUP') { & $err 'MaxTransferSize' 'SQL Backup: maximal 1048576.' }
	}
	$nof = & $int 'NumberOfFiles'
	if ($null -ne $nof) {
		if ($nof -lt 1 -or $nof -gt 64) { & $err 'NumberOfFiles' 'Erlaubt: 1 bis 64.' }
		if ($nof -gt 32 -and $sw -in 'SQLBACKUP', 'DATA_DOMAIN_BOOST') { & $err 'NumberOfFiles' "$sw`: maximal 32." }
		if ($url -and (& $has 'Credential') -and $nof -ne 1) { & $err 'NumberOfFiles' 'URL mit Credential: nur 1 Datei.' }
		$targets = if ($url) { & $val 'URL' } else { & $val 'Directory' }
		if ($targets) {
			$tc = @($targets.Split(',')).Count
			if ($nof -lt $tc) { & $err 'NumberOfFiles' "Mindestens so viele Dateien wie Ziele ($tc)." }
			elseif ($nof % $tc -ne 0) { & $err 'NumberOfFiles' "Muss durch die Anzahl der Ziele ($tc) teilbar sein." }
		}
		if ($nof -gt 1) {
			foreach ($fn in 'FileName', 'AvailabilityGroupFileName') {
				$f = & $val $fn
				if ($f -and $f -notlike '*{FileNumber}*') { & $err $fn 'Bei NumberOfFiles > 1 muss {FileNumber} enthalten sein.' }
			}
		}
	}
	if ((& $has 'MinBackupSizeForMultipleFiles') -and $null -eq $nof) { & $err 'MinBackupSizeForMultipleFiles' 'Nur zusammen mit @NumberOfFiles.' }
	if ((& $has 'MaxFileSize') -and $null -ne $nof) { & $err 'MaxFileSize' '@MaxFileSize und @NumberOfFiles schliessen sich aus.' }
	foreach ($n in 'MinBackupSizeForMultipleFiles', 'MaxFileSize') { $x = & $int $n; if ($null -ne $x -and $x -le 0) { & $err $n 'Muss groesser 0 sein.' } }
	$th = & $int 'Threads'
	if ($null -ne $th) {
		if ($sw -notin 'LITESPEED', 'SQLBACKUP', 'SQLSAFE') { & $err 'Threads' 'Nur mit LITESPEED, SQLBACKUP oder SQLSAFE.' }
		if ($sw -eq 'LITESPEED' -and ($th -lt 1 -or $th -gt 32)) { & $err 'Threads' 'LiteSpeed: 1-32.' }
		if ($sw -eq 'SQLBACKUP' -and ($th -lt 2 -or $th -gt 32)) { & $err 'Threads' 'SQL Backup: 2-32.' }
		if ($sw -eq 'SQLSAFE' -and ($th -lt 1 -or $th -gt 64)) { & $err 'Threads' 'SQLsafe: 1-64.' }
	}
	$tr = & $int 'Throttle'
	if ($null -ne $tr) {
		if ($tr -lt 1 -or $tr -gt 100) { & $err 'Throttle' 'Erlaubt: 1-100.' }
		if ($sw -ne 'LITESPEED') { & $err 'Throttle' 'Nur mit LITESPEED.' }
	}
	if ((& $has 'AdaptiveCompression') -and $sw -ne 'LITESPEED') { & $err 'AdaptiveCompression' 'Nur mit LITESPEED.' }

	# Verschluesselung
	$enc = & $yes 'Encrypt'
	$alg = & $val 'EncryptionAlgorithm'
	if ($enc) {
		if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err 'Encrypt' 'Nicht mit DATA_DOMAIN_BOOST.' }
		$allowed = switch ($sw) {
			'LITESPEED' { 'RC2_40', 'RC2_56', 'RC2_112', 'RC2_128', 'TRIPLE_DES_3KEY', 'RC4_128', 'AES_128', 'AES_192', 'AES_256' }
			'SQLBACKUP' { 'AES_128', 'AES_256' }
			'SQLSAFE' { 'AES_128', 'AES_256' }
			default { 'AES_128', 'AES_192', 'AES_256', 'TRIPLE_DES_3KEY' }
		}
		if (-not $alg) { & $err 'EncryptionAlgorithm' 'Bei Encrypt = Y ist ein Algorithmus Pflicht.' }
		elseif ($alg -notin $allowed) { & $err 'EncryptionAlgorithm' ("Fuer diese Software erlaubt: {0}" -f ($allowed -join ', ')) }
		if (-not $sw) {
			$c = & $has 'ServerCertificate'; $a = & $has 'ServerAsymmetricKey'
			if (-not $c -and -not $a) { & $err 'ServerCertificate' 'Native Verschluesselung: ServerCertificate oder ServerAsymmetricKey angeben.' }
			if ($c -and $a) { & $err 'ServerAsymmetricKey' 'Nur ServerCertificate ODER ServerAsymmetricKey.' }
		} elseif ($sw -in 'LITESPEED', 'SQLBACKUP', 'SQLSAFE' -and -not (& $has 'EncryptionKey')) { & $err 'EncryptionKey' "Bei $sw mit Encrypt = Y Pflicht." }
	} elseif ($alg) { & $warn 'EncryptionAlgorithm' 'Wird ohne Encrypt = Y ignoriert.' }
	if (-not ($enc -and -not $sw)) {
		if (& $has 'ServerCertificate') { & $err 'ServerCertificate' 'Nur bei nativer Sicherung mit Encrypt = Y.' }
		if (& $has 'ServerAsymmetricKey') { & $err 'ServerAsymmetricKey' 'Nur bei nativer Sicherung mit Encrypt = Y.' }
	}
	if (& $has 'EncryptionKey') {
		if (-not $sw) { & $err 'EncryptionKey' 'Nur mit Drittanbieter-Software.' }
		if (-not $enc) { & $err 'EncryptionKey' 'Nur mit Encrypt = Y.' }
		& $warn 'EncryptionKey' 'Der Schluessel steht im Klartext im Befehl / Agent-Job.'
	}

	# Bedingungen
	$mml = & $int 'MinModificationLevel'
	if ($null -ne $mml) {
		if ($mml -le 0 -or $mml -gt 100) { & $err 'MinModificationLevel' 'Erlaubt: 1-100.' }
		if ($bt -ne 'DIFF') { & $err 'MinModificationLevel' 'Nur bei BackupType DIFF.' }
		if (-not (& $yes 'ChangeBackupType')) { & $err 'MinModificationLevel' 'Erfordert ChangeBackupType = Y.' }
	}
	if (& $has 'MinDatabaseSizeForDifferentialBackup') {
		if ($bt -ne 'DIFF') { & $err 'MinDatabaseSizeForDifferentialBackup' 'Nur bei BackupType DIFF.' }
		$x = & $int 'MinDatabaseSizeForDifferentialBackup'; if ($null -ne $x -and $x -le 0) { & $err 'MinDatabaseSizeForDifferentialBackup' 'Muss groesser 0 sein.' }
	}
	foreach ($n in 'MinLogSizeSinceLastLogBackup', 'MinTimeSinceLastLogBackup') {
		if ((& $has $n) -and $bt -ne 'LOG') { & $err $n 'Nur bei BackupType LOG.' }
	}
	if ((& $has 'MinLogSizeSinceLastLogBackup') -xor (& $has 'MinTimeSinceLastLogBackup')) {
		& $err 'MinTimeSinceLastLogBackup' 'MinLogSizeSinceLastLogBackup und MinTimeSinceLastLogBackup nur gemeinsam.'
	}

	# Optionen
	if ((& $yes 'ReadWriteFileGroups') -and $bt -eq 'LOG') { & $err 'ReadWriteFileGroups' 'Nicht bei LOG.' }
	if (& $yes 'NoRecovery') {
		if ($bt -ne 'LOG') { & $err 'NoRecovery' 'Nur bei LOG.' }
		if ($sw -eq 'SQLSAFE') { & $err 'NoRecovery' 'Nicht mit SQLSAFE.' }
		& $warn 'NoRecovery' 'Die Datenbanken gehen danach in den Zustand RESTORING!'
	}
	foreach ($n in 'Init', 'Format') {
		if (& $yes $n) {
			if ($bt -eq 'LOG') { & $err $n 'Nicht bei LOG.' }
			if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err $n 'Nicht mit DATA_DOMAIN_BOOST.' }
		}
	}
	if (& $yes 'ObjectLevelRecoveryMap') {
		if ($sw -ne 'LITESPEED') { & $err 'ObjectLevelRecoveryMap' 'Nur mit LITESPEED.' }
		if ($bt -eq 'LOG') { & $err 'ObjectLevelRecoveryMap' 'Nicht bei LOG.' }
	}
	$st = & $int 'Stats'
	if ($null -ne $st -and ($st -le 0 -or $st -gt 100)) { & $err 'Stats' 'Erlaubt: 1-100.' }
	$x = & $int 'RetainDays'; if ($null -ne $x -and $x -lt 0) { & $err 'RetainDays' 'Darf nicht negativ sein.' }
	$x = & $int 'MirrorCleanupTime'; if ($null -ne $x -and $x -lt 0) { & $err 'MirrorCleanupTime' 'Darf nicht negativ sein.' }

	# Drittanbieter
	foreach ($n in 'DataDomainBoostHost', 'DataDomainBoostUser', 'DataDomainBoostDevicePath') {
		if ((& $has $n) -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err $n 'Nur mit DATA_DOMAIN_BOOST.' }
		if (-not (& $has $n) -and $sw -eq 'DATA_DOMAIN_BOOST') { & $err $n 'Bei DATA_DOMAIN_BOOST Pflicht.' }
	}
	if ((& $has 'DataDomainBoostLockboxPath') -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err 'DataDomainBoostLockboxPath' 'Nur mit DATA_DOMAIN_BOOST.' }
	if ((& $yes 'DataDomainBoostNoOutputTable') -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err 'DataDomainBoostNoOutputTable' 'Nur mit DATA_DOMAIN_BOOST.' }

	# Dateinamen
	foreach ($n in 'FileName', 'AvailabilityGroupFileName') {
		$f = & $val $n
		if (-not $f) { continue }
		if ($f -notlike '*.{FileExtension}') { & $err $n 'Muss auf .{FileExtension} enden.' }
		if ($f -like '*{DirectorySeparator}*' -or $f.Contains('/') -or $f.Contains('\')) { & $err $n 'Darf keine Pfadtrenner enthalten.' }
	}
	foreach ($n in 'DirectoryStructure', 'AvailabilityGroupDirectoryStructure', 'FileName', 'AvailabilityGroupFileName') {
		$f = & $val $n
		if (-not $f) { continue }
		$rest = $f
		foreach ($t in $script:sobTokens) { $rest = $rest.Replace($t, '') }
		if ($rest -match '[{}]') { & $err $n 'Enthaelt ein unbekanntes Token in { }.' }
		if ($n -like '*Directory*' -and ($f -match '\{FileNumber\}|\{NumberOfFiles\}|\{FileExtension\}')) { & $err $n '{FileNumber}, {NumberOfFiles}, {FileExtension} nur im Dateinamen.' }
	}
	foreach ($n in 'FileExtensionFull', 'FileExtensionDiff', 'FileExtensionLog') {
		if ((& $val $n) -like '*.*') { & $err $n 'Ohne Punkt angeben (z.B. bak).' }
	}
	if ((& $has 'StringDelimiter') -and (& $val 'StringDelimiter').Length -ne 1) { & $err 'StringDelimiter' 'Genau ein Zeichen.' }

	# Ausfuehrung
	if ((& $yes 'DatabasesInParallel') -and -not (& $yes 'LogToTable')) { & $warn 'DatabasesInParallel' 'Parallelbetrieb braucht die Tabellen dbo.Queue und dbo.QueueDatabase; LogToTable = Y empfohlen.' }
	if (-not (& $yes 'LogToTable')) { & $warn 'LogToTable' 'LogToTable = Y empfohlen (Protokoll in dbo.CommandLog).' }
	if ((& $val 'Execute') -eq 'N') { & $warn 'Execute' 'Execute = N: es wird nichts gesichert, nur ausgegeben.' }

	$out
}
