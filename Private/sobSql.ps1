<#
	SqlClient-Hilfsfunktionen. Bewusst ohne dbatools: die GUI braucht nur ein paar Metadaten
	und den Trockenlauf und soll auf Servern ohne PSGallery-Zugang sofort laufen.
#>

function New-sobConnectionString {
	param(
		[Parameter(Mandatory)][string]$SqlInstance,
		[string]$Database = 'master',
		[System.Management.Automation.PSCredential]$SqlCredential,
		[bool]$TrustServerCertificate = $true
	)
	$b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
	$b['Data Source']      = $SqlInstance
	$b['Initial Catalog']  = $Database
	$b['Application Name'] = 'sqmOlaBackupBuilder'
	$b['Connect Timeout']  = 15
	if ($SqlCredential) {
		$b['User ID']  = $SqlCredential.UserName
		$b['Password'] = $SqlCredential.GetNetworkCredential().Password
	} else {
		$b['Integrated Security'] = $true
	}
	$b['TrustServerCertificate'] = $TrustServerCertificate
	$b.ConnectionString
}

function Invoke-sobSqlQuery {
	param(
		[Parameter(Mandatory)][string]$ConnectionString,
		[Parameter(Mandatory)][string]$Query,
		[int]$CommandTimeout = 60
	)
	$conn = New-Object System.Data.SqlClient.SqlConnection $ConnectionString
	try {
		$conn.Open()
		$cmd = $conn.CreateCommand()
		$cmd.CommandText = $Query
		$cmd.CommandTimeout = $CommandTimeout
		$table = New-Object System.Data.DataTable
		[void](New-Object System.Data.SqlClient.SqlDataAdapter $cmd).Fill($table)
		foreach ($row in $table.Rows) {
			$o = [ordered]@{}
			foreach ($col in $table.Columns) { $o[$col.ColumnName] = if ($row[$col] -is [DBNull]) { $null } else { $row[$col] } }
			[pscustomobject]$o
		}
	} finally { $conn.Dispose() }
}

function Get-sobServerInfo {
	<# Liefert Version, Ola-Version und Auswahllisten fuer die GUI in einem Roundtrip-Paket. #>
	param([Parameter(Mandatory)][string]$ConnectionString, [string]$ProcedureDatabase = 'master', [string]$ProcedureSchema = 'dbo')

	$info = [ordered]@{ Server = $null; Version = $null; Edition = $null; HadrEnabled = $false; OlaVersion = $null; Databases = @(); AvailabilityGroups = @(); Certificates = @(); AsymmetricKeys = @(); Credentials = @(); CommandLog = $false }
	$s = Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query @"
SELECT CAST(SERVERPROPERTY('ServerName') AS nvarchar(256)) AS ServerName,
       CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(64)) AS ProductVersion,
       CAST(SERVERPROPERTY('Edition') AS nvarchar(128)) AS Edition,
       CAST(ISNULL(SERVERPROPERTY('IsHadrEnabled'), 0) AS int) AS IsHadrEnabled
"@
	$info.Server = $s.ServerName; $info.Version = $s.ProductVersion; $info.Edition = $s.Edition; $info.HadrEnabled = [bool]$s.IsHadrEnabled
	$info.Databases = @(Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query 'SELECT name, database_id FROM sys.databases WHERE database_id <> 2 ORDER BY CASE WHEN database_id <= 4 THEN 0 ELSE 1 END, name' | ForEach-Object { $_.name })
	$info.Certificates = @(Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query "SELECT name FROM master.sys.certificates WHERE name NOT LIKE '##%' ORDER BY name" | ForEach-Object { $_.name })
	$info.AsymmetricKeys = @(Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query "SELECT name FROM master.sys.asymmetric_keys WHERE name NOT LIKE '##%' ORDER BY name" | ForEach-Object { $_.name })
	$info.Credentials = @(Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query 'SELECT name FROM sys.credentials ORDER BY name' | ForEach-Object { $_.name })
	if ($info.HadrEnabled) {
		$info.AvailabilityGroups = @(Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query 'SELECT name FROM sys.availability_groups ORDER BY name' | ForEach-Object { $_.name })
	}
	$dbLit = $ProcedureDatabase.Replace("'", "''")
	$exists = Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query "SELECT CASE WHEN DB_ID(N'$dbLit') IS NULL THEN 0 ELSE 1 END AS x"
	$ola = $null
	if ($exists.x -eq 1) {
		$db = $ProcedureDatabase.Replace(']', ']]'); $sch = $ProcedureSchema.Replace("'", "''")
		$ola = Invoke-sobSqlQuery -ConnectionString $ConnectionString -Query @"
SELECT (SELECT TOP (1) SUBSTRING(m.definition, CHARINDEX(N'--// Version: ', m.definition) + 14, 19)
          FROM [$db].sys.sql_modules m
          JOIN [$db].sys.objects o ON o.object_id = m.object_id
          JOIN [$db].sys.schemas s ON s.schema_id = o.schema_id
         WHERE o.name = N'DatabaseBackup' AND o.type = 'P' AND s.name = N'$sch'
           AND m.definition LIKE N'%--// Version: %') AS OlaVersion,
       CASE WHEN OBJECT_ID(N'[$($db.Replace("'", "''"))].[dbo].[CommandLog]') IS NULL THEN 0 ELSE 1 END AS CommandLog
"@
	}
	if ($ola) { $info.OlaVersion = $ola.OlaVersion; $info.CommandLog = [bool]$ola.CommandLog }
	[pscustomobject]$info
}

function Invoke-sobSqlBatch {
	<#
		Fuehrt einen Batch aus und sammelt PRINT- und Fehlermeldungen (Ola meldet Parameterfehler per
		RAISERROR). Fuer den Trockenlauf wird der Befehl mit @Execute = 'N' uebergeben: Ola prueft dann
		auch die serverabhaengigen Regeln und gibt die BACKUP-Befehle nur aus.
	#>
	param([Parameter(Mandatory)][string]$ConnectionString, [Parameter(Mandatory)][string]$Command)

	$messages = New-Object System.Collections.Generic.List[string]
	$conn = New-Object System.Data.SqlClient.SqlConnection $ConnectionString
	$conn.FireInfoMessageEventOnUserErrors = $true
	$handler = [System.Data.SqlClient.SqlInfoMessageEventHandler] {
		param($sender, $e)
		foreach ($err in $e.Errors) {
			if ($err.Class -gt 10) { $messages.Add(('Msg {0}, Level {1}: {2}' -f $err.Number, $err.Class, $err.Message)) }
			else { $messages.Add($err.Message) }
		}
	}.GetNewClosure()
	$conn.add_InfoMessage($handler)
	$ok = $true
	try {
		$conn.Open()
		$cmd = $conn.CreateCommand()
		$cmd.CommandText = $Command
		$cmd.CommandTimeout = 120
		[void]$cmd.ExecuteNonQuery()
		if ($messages | Where-Object { $_ -like 'Msg *, Level 1[1-9]*' -or $_ -like 'Msg *, Level 2*' }) { $ok = $false }
	} catch {
		$ok = $false
		$ex = $_.Exception; while ($ex.InnerException) { $ex = $ex.InnerException }
		$messages.Add($ex.Message)
	} finally { $conn.Dispose() }
	[pscustomobject]@{ Success = $ok; Messages = $messages.ToArray() }
}
