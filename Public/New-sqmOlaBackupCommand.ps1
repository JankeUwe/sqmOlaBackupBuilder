function New-sqmOlaBackupCommand {
	<#
	.SYNOPSIS
		Erzeugt einen Aufruf von Ola Hallengrens dbo.DatabaseBackup aus einer Parameter-Hashtable.

	.DESCRIPTION
		Schreibt nur die Parameter, die in -Parameter gesetzt sind (leere Werte werden ignoriert),
		in der Reihenfolge der Prozedurdefinition. Ausgabeformate:
		  TSql        EXECUTE-Anweisung
		  Sqlcmd      sqlcmd-Kommandozeile (wie Olas CmdExec-Jobschritte)
		  PowerShell  Invoke-DbaQuery-Aufruf (dbatools)
		  AgentJob    komplettes T-SQL-Skript fuer einen SQL-Agent-Job inkl. optionalem Zeitplan

	.EXAMPLE
		New-sqmOlaBackupCommand -Parameter @{ Databases = 'USER_DATABASES'; BackupType = 'FULL'; Verify = 'Y'; CleanupTime = 168; LogToTable = 'Y' }

	.EXAMPLE
		New-sqmOlaBackupCommand -Parameter $p -Format AgentJob -JobName 'DatabaseBackup - USER_DATABASES - LOG' -ScheduleType Interval -IntervalMinutes 15
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory)][hashtable]$Parameter,
		[ValidateSet('TSql', 'Sqlcmd', 'PowerShell', 'AgentJob')][string]$Format = 'TSql',
		[string]$ProcedureDatabase = 'master',
		[string]$ProcedureSchema = 'dbo',
		[string]$SqlInstance,
		[string]$JobName,
		[string]$JobCategory = 'Database Maintenance',
		[string]$JobOwner = 'sa',
		[switch]$JobOutputFile,
		[ValidateSet('None', 'Daily', 'Weekly', 'Interval')][string]$ScheduleType = 'None',
		[ValidatePattern('^([01]?\d|2[0-3]):[0-5]\d$')][string]$ScheduleTime = '00:00',
		[ValidateSet('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')][string[]]$ScheduleWeekDays = @('Sunday'),
		[ValidateRange(1, 1440)][int]$IntervalMinutes = 15
	)

	$defs = Get-sobParameterDefinition
	$pairs = New-Object System.Collections.Generic.List[object]
	$byName = @{}; foreach ($d in $defs) { $byName[$d.Name] = $d }
	foreach ($name in $script:sobProcOrder) {
		$d = $byName[$name]
		if (-not $Parameter.ContainsKey($d.Name)) { continue }
		$v = $Parameter[$d.Name]
		if ($null -eq $v -or ($v -is [string] -and $v.Trim() -eq '')) { continue }
		$pairs.Add([pscustomobject]@{ Name = $d.Name; Literal = (ConvertTo-sobSqlLiteral -Definition $d -Value $v) })
	}
	$unknown = @($Parameter.Keys | Where-Object { $_ -notin $defs.Name })
	if ($unknown.Count) { Write-Warning ("Unbekannte Parameter ignoriert: {0}" -f ($unknown -join ', ')) }

	$proc = '[{0}].[{1}].[DatabaseBackup]' -f $ProcedureDatabase.Replace(']', ']]'), $ProcedureSchema.Replace(']', ']]')

	# mehrzeilig, Gleichheitszeichen ausgerichtet
	$width = ($pairs | ForEach-Object { $_.Name.Length } | Measure-Object -Maximum).Maximum
	$lines = for ($i = 0; $i -lt $pairs.Count; $i++) {
		$sep = if ($i -lt $pairs.Count - 1) { ',' } else { '' }
		'    @{0} = {1}{2}' -f $pairs[$i].Name.PadRight($width), $pairs[$i].Literal, $sep
	}
	$tsql = if ($pairs.Count) { "EXECUTE $proc`r`n" + ($lines -join "`r`n") + ';' } else { "EXECUTE $proc;" }
	# einzeilig fuer Kommandozeilen
	$inline = "EXECUTE [$($ProcedureSchema.Replace(']', ']]'))].[DatabaseBackup] " + (($pairs | ForEach-Object { '@{0} = {1}' -f $_.Name, $_.Literal }) -join ', ')

	switch ($Format) {
		'TSql' { return $tsql }

		'Sqlcmd' {
			$server = if ($SqlInstance) { $SqlInstance } else { '$(ESCAPE_SQUOTE(SRVR))' }
			return ('sqlcmd -E -S {0} -d {1} -Q "{2}" -b' -f $server, $ProcedureDatabase, $inline.Replace('"', '""'))
		}

		'PowerShell' {
			$server = if ($SqlInstance) { $SqlInstance } else { $env:COMPUTERNAME }
			$here = $tsql
			return @"
# benoetigt dbatools; -QueryTimeout 0 = ohne Zeitlimit, -EnableException damit Fehler nicht verschluckt werden
`$query = @'
$here
'@
Invoke-DbaQuery -SqlInstance '$($server.Replace("'", "''"))' -Database '$($ProcedureDatabase.Replace("'", "''"))' -Query `$query -QueryTimeout 0 -MessagesToOutput -EnableException
"@
		}

		'AgentJob' {
			if (-not $JobName) {
				$bt = if ($Parameter['BackupType']) { $Parameter['BackupType'] } else { 'BACKUP' }
				$sel = if ($Parameter['Databases']) { $Parameter['Databases'] } elseif ($Parameter['AvailabilityGroups']) { $Parameter['AvailabilityGroups'] } else { 'DATABASES' }
				$JobName = 'DatabaseBackup - {0} - {1}' -f $sel, $bt
			}
			$q = { param($s) "N'" + ([string]$s).Replace("'", "''") + "'" }

			$sb = New-Object System.Text.StringBuilder
			[void]$sb.AppendLine('-- SQL-Agent-Job fuer Ola Hallengren DatabaseBackup')
			[void]$sb.AppendLine('-- erzeugt mit sqmOlaBackupBuilder. Im normalen Abfragemodus ausfuehren (nicht SQLCMD-Modus,')
			[void]$sb.AppendLine('-- sonst werden die $(ESCAPE_SQUOTE(...))-Agent-Tokens vom Client ersetzt).')
			[void]$sb.AppendLine('USE [msdb];')
			[void]$sb.AppendLine('GO')
			[void]$sb.AppendLine('SET NOCOUNT ON;')
			[void]$sb.AppendLine('DECLARE @JobName sysname = ' + (& $q $JobName) + ';')
			[void]$sb.AppendLine('DECLARE @Command nvarchar(max) = ' + (& $q $tsql) + ';')
			[void]$sb.AppendLine('')
			[void]$sb.AppendLine('IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @JobName)')
			[void]$sb.AppendLine('BEGIN')
			[void]$sb.AppendLine("    RAISERROR(N'Job ""%s"" existiert bereits - nichts angelegt.', 16, 1, @JobName);")
			[void]$sb.AppendLine('    RETURN;')
			[void]$sb.AppendLine('END')
			[void]$sb.AppendLine('')
			[void]$sb.AppendLine('IF NOT EXISTS (SELECT 1 FROM msdb.dbo.syscategories WHERE name = ' + (& $q $JobCategory) + ' AND category_class = 1)')
			[void]$sb.AppendLine('    EXECUTE msdb.dbo.sp_add_category @class = N''JOB'', @type = N''LOCAL'', @name = ' + (& $q $JobCategory) + ';')
			[void]$sb.AppendLine('')
			[void]$sb.AppendLine('BEGIN TRANSACTION;')
			[void]$sb.AppendLine('EXECUTE msdb.dbo.sp_add_job @job_name = @JobName, @enabled = 1, @category_name = ' + (& $q $JobCategory) + ', @owner_login_name = ' + (& $q $JobOwner) + ',')
			[void]$sb.AppendLine("     @description = N'Source: https://ola.hallengren.com - erzeugt mit sqmOlaBackupBuilder';")
			$out = if ($JobOutputFile) { ",`r`n     @output_file_name = N'`$(ESCAPE_SQUOTE(SQLLOGDIR))\DatabaseBackup_`$(ESCAPE_SQUOTE(JOBID))_`$(ESCAPE_SQUOTE(STEPID))_`$(ESCAPE_SQUOTE(DATE))_`$(ESCAPE_SQUOTE(TIME)).txt'" } else { '' }
			[void]$sb.AppendLine('EXECUTE msdb.dbo.sp_add_jobstep @job_name = @JobName, @step_name = N''DatabaseBackup'', @subsystem = N''TSQL'',')
			[void]$sb.AppendLine('     @database_name = ' + (& $q $ProcedureDatabase) + ', @command = @Command' + $out + ';')

			if ($ScheduleType -ne 'None') {
				$t = $ScheduleTime.Split(':')
				$start = [int]$t[0] * 10000 + [int]$t[1] * 100
				$schedName = switch ($ScheduleType) {
					'Daily' { "taeglich $ScheduleTime" }
					'Weekly' { "woechentlich $($ScheduleWeekDays -join ',') $ScheduleTime" }
					'Interval' { "alle $IntervalMinutes Minuten ab $ScheduleTime" }
				}
				$common = "@job_name = @JobName, @name = $(& $q ($JobName + ' - ' + $schedName)), @enabled = 1"
				switch ($ScheduleType) {
					'Daily' {
						[void]$sb.AppendLine("EXECUTE msdb.dbo.sp_add_jobschedule $common,")
						[void]$sb.AppendLine("     @freq_type = 4, @freq_interval = 1, @active_start_time = $start;")
					}
					'Weekly' {
						$bits = @{ Sunday = 1; Monday = 2; Tuesday = 4; Wednesday = 8; Thursday = 16; Friday = 32; Saturday = 64 }
						$mask = 0; foreach ($wd in ($ScheduleWeekDays | Select-Object -Unique)) { $mask += $bits[$wd] }
						[void]$sb.AppendLine("EXECUTE msdb.dbo.sp_add_jobschedule $common,")
						[void]$sb.AppendLine("     @freq_type = 8, @freq_interval = $mask, @freq_recurrence_factor = 1, @active_start_time = $start;")
					}
					'Interval' {
						[void]$sb.AppendLine("EXECUTE msdb.dbo.sp_add_jobschedule $common,")
						[void]$sb.AppendLine("     @freq_type = 4, @freq_interval = 1, @freq_subday_type = 4, @freq_subday_interval = $IntervalMinutes, @active_start_time = $start;")
					}
				}
			}
			[void]$sb.AppendLine("EXECUTE msdb.dbo.sp_add_jobserver @job_name = @JobName, @server_name = N'(local)';")
			[void]$sb.AppendLine('COMMIT TRANSACTION;')
			[void]$sb.AppendLine("PRINT N'Job angelegt: ' + @JobName;")
			[void]$sb.Append('GO')
			return $sb.ToString()
		}
	}
}

function ConvertTo-sobSqlLiteral {
	param([Parameter(Mandatory)]$Definition, [Parameter(Mandatory)]$Value)

	if ($Definition.Type -eq 'Int' -or $Definition.Numeric) {
		$n = 0L
		if (-not [long]::TryParse(([string]$Value).Trim(), [ref]$n)) {
			throw "@$($Definition.Name): '$Value' ist keine Ganzzahl."
		}
		return [string]$n
	}
	if ($Definition.Type -eq 'Date') {
		$dt = ConvertTo-sobDate $Value
		if (-not $dt) { throw "@$($Definition.Name): '$Value' ist kein gueltiges Datum (yyyy-MM-dd [HH:mm])." }
		return "'" + $dt.ToString('yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + "'"
	}
	$s = [string]$Value
	if ($Definition.Type -ne 'Text') { $s = $s.Trim() }
	$prefix = if ($s -match '[^\x00-\x7F]') { 'N' } else { '' }
	return $prefix + "'" + $s.Replace("'", "''") + "'"
}

function ConvertTo-sobDate {
	param($Value)
	if ($Value -is [datetime]) { return $Value }
	$formats = [string[]]@('yyyy-MM-dd', 'yyyy-MM-dd HH:mm', 'yyyy-MM-dd HH:mm:ss', 'yyyy-MM-ddTHH:mm:ss', 'dd.MM.yyyy', 'dd.MM.yyyy HH:mm')
	$dt = [datetime]::MinValue
	if ([datetime]::TryParseExact(([string]$Value).Trim(), $formats, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$dt)) { return $dt }
	return $null
}
