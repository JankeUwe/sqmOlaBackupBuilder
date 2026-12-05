function Test-sqmOlaBackupParameter {
	<#
	.SYNOPSIS
		Checks a DatabaseBackup parameter combination offline against Ola's rules.

	.DESCRIPTION
		Reproduces the server-independent checks from the parameter block of dbo.DatabaseBackup
		(version 2026-06-29), so mistakes show up while the call is built and not only in the
		Agent job. Server-dependent rules (edition, version, existing certificates/credentials) are
		checked by the dry run with @Execute = 'N' against the instance.

		Output: objects with Severity (Error/Warning), Parameter and Message. No output = ok.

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
			$x = 0L; if (-not [long]::TryParse($v, [ref]$x)) { & $err $d.Name "'$v' is not an integer." }
		} elseif ($d.Type -eq 'Date') {
			if (-not (ConvertTo-sobDate $v)) { & $err $d.Name "'$v' is not a valid date (yyyy-MM-dd [HH:mm])." }
		} elseif ($d.Type -eq 'YN') {
			if ($v -notin 'Y', 'N') { & $err $d.Name 'Only Y or N allowed.' }
		} elseif ($d.Type -eq 'Enum') {
			if ($v -notin $d.Values) { & $err $d.Name ("Invalid value. Allowed: {0}" -f ($d.Values -join ', ')) }
		}
	}

	# Auswahl
	if (-not $bt) { & $err 'BackupType' 'Required: choose FULL, DIFF or LOG.' }
	if (-not (& $has 'Databases') -and -not (& $has 'AvailabilityGroups')) { & $err 'Databases' 'Specify @Databases or @AvailabilityGroups.' }
	if ((& $has 'Databases') -and (& $has 'AvailabilityGroups')) { & $err 'AvailabilityGroups' '@Databases and @AvailabilityGroups are mutually exclusive.' }

	# Grundlagen
	if ((& $yes 'ChangeBackupType') -and $bt -and $bt -notin 'DIFF', 'LOG') { & $err 'ChangeBackupType' 'Only with BackupType DIFF or LOG.' }
	if ((& $yes 'Verify') -and $sw -eq 'DATA_DOMAIN_BOOST') { & $err 'Verify' 'Verify is not supported with DATA_DOMAIN_BOOST.' }
	if ((& $yes 'Verify') -and $sw -eq 'SQLSAFE' -and (& $yes 'Encrypt')) { & $err 'Verify' 'Verify is not supported with SQLsafe encryption.' }
	if ((& $yes 'Verify') -and (& $val 'Directory') -eq 'NUL') { & $err 'Verify' 'Verify is not possible with Directory = NUL.' }
	if ((& $has 'Description') -and (& $val 'Description').Length -gt 255) { & $err 'Description' 'Maximum 255 characters.' }
	if ($sw -eq 'LITESPEED' -and (& $has 'Description') -and (& $val 'Description').Length -gt 128) { & $err 'Description' 'LiteSpeed: maximum 128 characters.' }
	if ((& $has 'BackupSetName') -and (& $val 'BackupSetName').Length -gt 128) { & $err 'BackupSetName' 'Maximum 128 characters.' }

	# Ziel
	$url = & $has 'URL'
	if ($url -and (& $has 'Directory')) { & $err 'URL' '@URL and @Directory are mutually exclusive.' }
	if ($url -and (& $has 'MirrorDirectory')) { & $err 'URL' '@URL and @MirrorDirectory are mutually exclusive.' }
	if ($url -and $sw) { & $err 'URL' 'URL backups are not possible with third-party software.' }
	if ((& $has 'Credential') -and -not $url) { & $err 'Credential' '@Credential only together with @URL.' }
	if ((& $has 'MirrorURL') -and -not $url) { & $err 'MirrorURL' '@MirrorURL only together with @URL.' }
	if ((& $has 'MirrorURL') -and ((& $has 'Directory') -or (& $has 'MirrorDirectory'))) { & $err 'MirrorURL' '@MirrorURL cannot be combined with directories.' }
	if ((& $has 'MirrorURL') -and $sw) { & $err 'MirrorURL' '@MirrorURL is not possible with third-party software.' }
	if ((& $has 'BackupOptions') -and -not $url) { & $err 'BackupOptions' '@BackupOptions only together with @URL.' }
	if ((& $has 'CleanupTime') -and $url) { & $err 'CleanupTime' 'CleanupTime is not supported for URL backups.' }
	if ((& $has 'CleanupTime') -and (& $val 'Directory') -eq 'NUL') { & $err 'CleanupTime' 'CleanupTime makes no sense with Directory = NUL.' }
	$x = & $int 'CleanupTime'; if ($null -ne $x -and $x -lt 0) { & $err 'CleanupTime' 'Must not be negative.' }
	if ((& $has 'MirrorCleanupTime') -and -not (& $has 'MirrorDirectory')) { & $err 'MirrorCleanupTime' 'Only together with @MirrorDirectory.' }
	if ((& $has 'MirrorDirectory') -and (& $has 'Directory')) {
		$dc = @((& $val 'Directory').Split(',')).Count; $mc = @((& $val 'MirrorDirectory').Split(',')).Count
		if ($dc -ne $mc) { & $err 'MirrorDirectory' "Needs the same number of directories as @Directory ($dc vs. $mc)." }
	}
	if ((& $has 'ExpireDate') -and $sw -ne 'LITESPEED') { & $err 'ExpireDate' 'Only with BackupSoftware = LITESPEED.' }
	if ((& $has 'RetainDays') -and $sw -ne 'LITESPEED') { & $err 'RetainDays' 'Only with BackupSoftware = LITESPEED.' }
	if ((& $has 'CleanupTime') -and -not $url) {
		$ds = & $val 'DirectoryStructure'
		if ($ds) {
			if ($ds -notlike '*{DatabaseName}*') { & $err 'DirectoryStructure' 'With CleanupTime it must contain {DatabaseName}.' }
			if ($ds -notlike '*{BackupType}*') { & $err 'DirectoryStructure' 'With CleanupTime it must contain {BackupType}.' }
			if ((& $yes 'CopyOnly') -and $ds -notlike '*{CopyOnly}*') { & $err 'DirectoryStructure' 'With CleanupTime + CopyOnly it must contain {CopyOnly}.' }
		}
	}
	if (-not (& $has 'CleanupTime') -and -not $url -and (& $val 'Directory') -ne 'NUL' -and -not (& $yes 'CopyOnly')) {
		& $warn 'CleanupTime' 'No CleanupTime: old backup files are never deleted.'
	}

	# Komprimierung
	if ((& $yes 'Compress') -and $sw -and $null -ne (& $int 'CompressionLevelNumeric') -and (& $int 'CompressionLevelNumeric') -eq 0) { & $err 'Compress' 'Compress = Y contradicts CompressionLevelNumeric = 0.' }
	if ((& $has 'CompressionAlgorithm') -and $sw) { & $err 'CompressionAlgorithm' 'Only for native backups (without BackupSoftware).' }
	if ((& $has 'CompressionLevel') -and $sw) { & $err 'CompressionLevel' 'Only for native backups (without BackupSoftware).' }
	if ((& $val 'CompressionAlgorithm') -eq 'ZSTD' -or (& $has 'CompressionLevel')) { & $warn 'CompressionAlgorithm' 'ZSTD / CompressionLevel require SQL Server 2025.' }
	elseif (& $has 'CompressionAlgorithm') { & $warn 'CompressionAlgorithm' 'CompressionAlgorithm requires SQL Server 2022 or later.' }
	if ((& $has 'CompressionLevelNumeric') -and -not $sw) { & $err 'CompressionLevelNumeric' 'Only with third-party software; for native backups use @CompressionLevel.' }
	$cln = & $int 'CompressionLevelNumeric'
	if ($null -ne $cln) {
		if ($sw -eq 'LITESPEED' -and ($cln -lt 0 -or $cln -gt 8)) { & $err 'CompressionLevelNumeric' 'LiteSpeed: 0-8.' }
		if ($sw -eq 'SQLBACKUP' -and ($cln -lt 0 -or $cln -gt 4)) { & $err 'CompressionLevelNumeric' 'SQL Backup: 0-4.' }
		if ($sw -eq 'SQLSAFE' -and ($cln -lt 1 -or $cln -gt 4)) { & $err 'CompressionLevelNumeric' 'SQLsafe: 1-4.' }
		if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err 'CompressionLevelNumeric' 'Not with DATA_DOMAIN_BOOST.' }
	}
	foreach ($n in 'BlockSize', 'BufferCount', 'MaxTransferSize') {
		if ((& $has $n) -and $sw -in 'SQLSAFE', 'DATA_DOMAIN_BOOST') { & $err $n "Not with $sw." }
		if ((& $has $n) -and $url -and (& $has 'Credential')) { & $err $n 'Not for URL backups with a credential (page blob).' }
	}
	if ((& $has 'BlockSize') -and $sw -eq 'SQLBACKUP') { & $err 'BlockSize' 'Not with SQLBACKUP.' }
	if ((& $has 'BufferCount') -and $sw -eq 'SQLBACKUP') { & $err 'BufferCount' 'Not with SQLBACKUP.' }
	$bc = & $int 'BufferCount'
	if ($null -ne $bc -and $bc -le 0) { & $err 'BufferCount' 'Must be greater than 0.' }
	$mts = & $int 'MaxTransferSize'
	if ($null -ne $mts) {
		if ($mts -lt 65536 -or $mts -gt 20971520) { & $err 'MaxTransferSize' 'Allowed: 65536 to 20971520.' }
		elseif ($mts % 65536 -ne 0) { & $err 'MaxTransferSize' 'Must be a multiple of 65536.' }
		if ($mts -gt 1048576 -and $sw -eq 'SQLBACKUP') { & $err 'MaxTransferSize' 'SQL Backup: maximum 1048576.' }
	}
	$nof = & $int 'NumberOfFiles'
	if ($null -ne $nof) {
		if ($nof -lt 1 -or $nof -gt 64) { & $err 'NumberOfFiles' 'Allowed: 1 to 64.' }
		if ($nof -gt 32 -and $sw -in 'SQLBACKUP', 'DATA_DOMAIN_BOOST') { & $err 'NumberOfFiles' "$sw`: maximum 32." }
		if ($url -and (& $has 'Credential') -and $nof -ne 1) { & $err 'NumberOfFiles' 'URL with a credential: 1 file only.' }
		$targets = if ($url) { & $val 'URL' } else { & $val 'Directory' }
		if ($targets) {
			$tc = @($targets.Split(',')).Count
			if ($nof -lt $tc) { & $err 'NumberOfFiles' "At least as many files as targets ($tc)." }
			elseif ($nof % $tc -ne 0) { & $err 'NumberOfFiles' "Must be divisible by the number of targets ($tc)." }
		}
		if ($nof -gt 1) {
			foreach ($fn in 'FileName', 'AvailabilityGroupFileName') {
				$f = & $val $fn
				if ($f -and $f -notlike '*{FileNumber}*') { & $err $fn 'With NumberOfFiles > 1 it must contain {FileNumber}.' }
			}
		}
	}
	if ((& $has 'MinBackupSizeForMultipleFiles') -and $null -eq $nof) { & $err 'MinBackupSizeForMultipleFiles' 'Only together with @NumberOfFiles.' }
	if ((& $has 'MaxFileSize') -and $null -ne $nof) { & $err 'MaxFileSize' '@MaxFileSize and @NumberOfFiles are mutually exclusive.' }
	foreach ($n in 'MinBackupSizeForMultipleFiles', 'MaxFileSize') { $x = & $int $n; if ($null -ne $x -and $x -le 0) { & $err $n 'Must be greater than 0.' } }
	$th = & $int 'Threads'
	if ($null -ne $th) {
		if ($sw -notin 'LITESPEED', 'SQLBACKUP', 'SQLSAFE') { & $err 'Threads' 'Only with LITESPEED, SQLBACKUP or SQLSAFE.' }
		if ($sw -eq 'LITESPEED' -and ($th -lt 1 -or $th -gt 32)) { & $err 'Threads' 'LiteSpeed: 1-32.' }
		if ($sw -eq 'SQLBACKUP' -and ($th -lt 2 -or $th -gt 32)) { & $err 'Threads' 'SQL Backup: 2-32.' }
		if ($sw -eq 'SQLSAFE' -and ($th -lt 1 -or $th -gt 64)) { & $err 'Threads' 'SQLsafe: 1-64.' }
	}
	$tr = & $int 'Throttle'
	if ($null -ne $tr) {
		if ($tr -lt 1 -or $tr -gt 100) { & $err 'Throttle' 'Allowed: 1-100.' }
		if ($sw -ne 'LITESPEED') { & $err 'Throttle' 'Only with LITESPEED.' }
	}
	if ((& $has 'AdaptiveCompression') -and $sw -ne 'LITESPEED') { & $err 'AdaptiveCompression' 'Only with LITESPEED.' }

	# Verschluesselung
	$enc = & $yes 'Encrypt'
	$alg = & $val 'EncryptionAlgorithm'
	if ($enc) {
		if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err 'Encrypt' 'Not with DATA_DOMAIN_BOOST.' }
		$allowed = switch ($sw) {
			'LITESPEED' { 'RC2_40', 'RC2_56', 'RC2_112', 'RC2_128', 'TRIPLE_DES_3KEY', 'RC4_128', 'AES_128', 'AES_192', 'AES_256' }
			'SQLBACKUP' { 'AES_128', 'AES_256' }
			'SQLSAFE' { 'AES_128', 'AES_256' }
			default { 'AES_128', 'AES_192', 'AES_256', 'TRIPLE_DES_3KEY' }
		}
		if (-not $alg) { & $err 'EncryptionAlgorithm' 'Encrypt = Y requires an algorithm.' }
		elseif ($alg -notin $allowed) { & $err 'EncryptionAlgorithm' ("Allowed for this software: {0}" -f ($allowed -join ', ')) }
		if (-not $sw) {
			$c = & $has 'ServerCertificate'; $a = & $has 'ServerAsymmetricKey'
			if (-not $c -and -not $a) { & $err 'ServerCertificate' 'Native encryption: specify ServerCertificate or ServerAsymmetricKey.' }
			if ($c -and $a) { & $err 'ServerAsymmetricKey' 'Only ServerCertificate OR ServerAsymmetricKey.' }
		} elseif ($sw -in 'LITESPEED', 'SQLBACKUP', 'SQLSAFE' -and -not (& $has 'EncryptionKey')) { & $err 'EncryptionKey' "Required for $sw with Encrypt = Y." }
	} elseif ($alg) { & $warn 'EncryptionAlgorithm' 'Ignored without Encrypt = Y.' }
	if (-not ($enc -and -not $sw)) {
		if (& $has 'ServerCertificate') { & $err 'ServerCertificate' 'Only for native backups with Encrypt = Y.' }
		if (& $has 'ServerAsymmetricKey') { & $err 'ServerAsymmetricKey' 'Only for native backups with Encrypt = Y.' }
	}
	if (& $has 'EncryptionKey') {
		if (-not $sw) { & $err 'EncryptionKey' 'Only with third-party software.' }
		if (-not $enc) { & $err 'EncryptionKey' 'Only with Encrypt = Y.' }
		& $warn 'EncryptionKey' 'The key appears in plain text in the command / Agent job.'
	}

	# Bedingungen
	$mml = & $int 'MinModificationLevel'
	if ($null -ne $mml) {
		if ($mml -le 0 -or $mml -gt 100) { & $err 'MinModificationLevel' 'Allowed: 1-100.' }
		if ($bt -ne 'DIFF') { & $err 'MinModificationLevel' 'Only with BackupType DIFF.' }
		if (-not (& $yes 'ChangeBackupType')) { & $err 'MinModificationLevel' 'Requires ChangeBackupType = Y.' }
	}
	if (& $has 'MinDatabaseSizeForDifferentialBackup') {
		if ($bt -ne 'DIFF') { & $err 'MinDatabaseSizeForDifferentialBackup' 'Only with BackupType DIFF.' }
		$x = & $int 'MinDatabaseSizeForDifferentialBackup'; if ($null -ne $x -and $x -le 0) { & $err 'MinDatabaseSizeForDifferentialBackup' 'Must be greater than 0.' }
	}
	foreach ($n in 'MinLogSizeSinceLastLogBackup', 'MinTimeSinceLastLogBackup') {
		if ((& $has $n) -and $bt -ne 'LOG') { & $err $n 'Only with BackupType LOG.' }
	}
	if ((& $has 'MinLogSizeSinceLastLogBackup') -xor (& $has 'MinTimeSinceLastLogBackup')) {
		& $err 'MinTimeSinceLastLogBackup' 'MinLogSizeSinceLastLogBackup and MinTimeSinceLastLogBackup only together.'
	}

	# Optionen
	if ((& $yes 'ReadWriteFileGroups') -and $bt -eq 'LOG') { & $err 'ReadWriteFileGroups' 'Not with LOG.' }
	if (& $yes 'NoRecovery') {
		if ($bt -ne 'LOG') { & $err 'NoRecovery' 'Only with LOG.' }
		if ($sw -eq 'SQLSAFE') { & $err 'NoRecovery' 'Not with SQLSAFE.' }
		& $warn 'NoRecovery' 'The databases go into the RESTORING state afterwards!'
	}
	foreach ($n in 'Init', 'Format') {
		if (& $yes $n) {
			if ($bt -eq 'LOG') { & $err $n 'Not with LOG.' }
			if ($sw -eq 'DATA_DOMAIN_BOOST') { & $err $n 'Not with DATA_DOMAIN_BOOST.' }
		}
	}
	if (& $yes 'ObjectLevelRecoveryMap') {
		if ($sw -ne 'LITESPEED') { & $err 'ObjectLevelRecoveryMap' 'Only with LITESPEED.' }
		if ($bt -eq 'LOG') { & $err 'ObjectLevelRecoveryMap' 'Not with LOG.' }
	}
	$st = & $int 'Stats'
	if ($null -ne $st -and ($st -le 0 -or $st -gt 100)) { & $err 'Stats' 'Allowed: 1-100.' }
	$x = & $int 'RetainDays'; if ($null -ne $x -and $x -lt 0) { & $err 'RetainDays' 'Must not be negative.' }
	$x = & $int 'MirrorCleanupTime'; if ($null -ne $x -and $x -lt 0) { & $err 'MirrorCleanupTime' 'Must not be negative.' }

	# Drittanbieter
	foreach ($n in 'DataDomainBoostHost', 'DataDomainBoostUser', 'DataDomainBoostDevicePath') {
		if ((& $has $n) -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err $n 'Only with DATA_DOMAIN_BOOST.' }
		if (-not (& $has $n) -and $sw -eq 'DATA_DOMAIN_BOOST') { & $err $n 'Required with DATA_DOMAIN_BOOST.' }
	}
	if ((& $has 'DataDomainBoostLockboxPath') -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err 'DataDomainBoostLockboxPath' 'Only with DATA_DOMAIN_BOOST.' }
	if ((& $yes 'DataDomainBoostNoOutputTable') -and $sw -ne 'DATA_DOMAIN_BOOST') { & $err 'DataDomainBoostNoOutputTable' 'Only with DATA_DOMAIN_BOOST.' }

	# Dateinamen
	foreach ($n in 'FileName', 'AvailabilityGroupFileName') {
		$f = & $val $n
		if (-not $f) { continue }
		if ($f -notlike '*.{FileExtension}') { & $err $n 'Must end with .{FileExtension}.' }
		if ($f -like '*{DirectorySeparator}*' -or $f.Contains('/') -or $f.Contains('\')) { & $err $n 'Must not contain path separators.' }
	}
	foreach ($n in 'DirectoryStructure', 'AvailabilityGroupDirectoryStructure', 'FileName', 'AvailabilityGroupFileName') {
		$f = & $val $n
		if (-not $f) { continue }
		$rest = $f
		foreach ($t in $script:sobTokens) { $rest = $rest.Replace($t, '') }
		if ($rest -match '[{}]') { & $err $n 'Contains an unknown token in { }.' }
		if ($n -like '*Directory*' -and ($f -match '\{FileNumber\}|\{NumberOfFiles\}|\{FileExtension\}')) { & $err $n '{FileNumber}, {NumberOfFiles}, {FileExtension} only in the file name.' }
	}
	foreach ($n in 'FileExtensionFull', 'FileExtensionDiff', 'FileExtensionLog') {
		if ((& $val $n) -like '*.*') { & $err $n 'Specify without a dot (e.g. bak).' }
	}
	if ((& $has 'StringDelimiter') -and (& $val 'StringDelimiter').Length -ne 1) { & $err 'StringDelimiter' 'Exactly one character.' }

	# Ausfuehrung
	if ((& $yes 'DatabasesInParallel') -and -not (& $yes 'LogToTable')) { & $warn 'DatabasesInParallel' 'Parallel mode needs the tables dbo.Queue and dbo.QueueDatabase; LogToTable = Y is recommended.' }
	if (-not (& $yes 'LogToTable')) { & $warn 'LogToTable' 'LogToTable = Y is recommended (log in dbo.CommandLog).' }
	if ((& $val 'Execute') -eq 'N') { & $warn 'Execute' 'Execute = N: nothing is backed up, the commands are only printed.' }

	$out
}
