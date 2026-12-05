<#
	Selbsttest fuer sqmOlaBackupBuilder. Laeuft unter Windows PowerShell 5.1 und PowerShell 7.

	  .\Test-sqmOlaBackupBuilder.ps1
	  .\Test-sqmOlaBackupBuilder.ps1 -MaintenanceSolution C:\ola\MaintenanceSolution.sql
	  .\Test-sqmOlaBackupBuilder.ps1 -SqlInstance 'localhost,1434' -SqlCredential (Get-Credential sa)

	-MaintenanceSolution  gleicht die Parameterliste mit einem (neuen) Ola-Skript ab
	-SqlInstance          zusaetzlich Live-Test: Trockenlauf mit @Execute = 'N' gegen die Instanz
#>
param(
	[string]$MaintenanceSolution,
	[string]$SqlInstance,
	[System.Management.Automation.PSCredential]$SqlCredential
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\sqmOlaBackupBuilder.psd1') -Force

$script:fail = 0
function Assert-That([bool]$Condition, [string]$Name) {
	if ($Condition) { Write-Host "  OK    $Name" -ForegroundColor Green }
	else { Write-Host "  FAIL  $Name" -ForegroundColor Red; $script:fail++ }
}
function Join-Hash([hashtable]$A, [hashtable]$B) { $r = @{} + $A; foreach ($k in $B.Keys) { $r[$k] = $B[$k] }; $r }
function Get-Issue([hashtable]$P) { @(Test-sqmOlaBackupParameter -Parameter $P) }
function Test-HasError([hashtable]$P, [string]$Param) { [bool](Get-Issue $P | Where-Object { $_.Severity -eq 'Error' -and $_.Parameter -eq $Param }) }

$base = @{ Databases = 'USER_DATABASES'; BackupType = 'FULL'; CleanupTime = '168'; LogToTable = 'Y' }
$m = Get-Module sqmOlaBackupBuilder

Write-Host 'Parameterdefinition' -ForegroundColor Cyan
$defs = & $m { Get-sobParameterDefinition }
Assert-That ($defs.Count -eq 75) "75 Parameter definiert (ist: $($defs.Count))"
Assert-That (@($defs.Name | Select-Object -Unique).Count -eq $defs.Count) 'keine doppelten Namen'
Assert-That (-not ($defs | Where-Object { -not $_.Help })) 'jeder Parameter hat einen Hilfetext'

if ($MaintenanceSolution) {
	$sql = [IO.File]::ReadAllText($MaintenanceSolution)
	$block = [regex]::Match($sql, '(?s)ALTER PROCEDURE \[dbo\]\.\[DatabaseBackup\](.*?)\r?\nAS\r?\n').Groups[1].Value
	$names = @([regex]::Matches($block, '(?m)^@(\w+)\s') | ForEach-Object { $_.Groups[1].Value })
	$missing = @($names | Where-Object { $_ -notin $defs.Name })
	$extra = @($defs.Name | Where-Object { $_ -notin $names })
	Assert-That ($missing.Count -eq 0) ("alle Prozedurparameter abgedeckt {0}" -f $(if ($missing) { '- fehlt: ' + ($missing -join ', ') } else { '' }))
	Assert-That ($extra.Count -eq 0) ("keine veralteten Parameter {0}" -f $(if ($extra) { '- zu viel: ' + ($extra -join ', ') } else { '' }))
	$order = & $m { $script:sobProcOrder }
	Assert-That (($order -join ',') -eq ($names -join ',')) 'Ausgabereihenfolge = Prozedurreihenfolge'
	$ver = [regex]::Match($sql, '--// Version: (\d{4}-\d{2}-\d{2})').Groups[1].Value
	Assert-That ($ver -eq (& $m { $script:sobOlaVersion })) "Ola-Version $ver entspricht der Definition"
}

Write-Host 'Befehlserzeugung' -ForegroundColor Cyan
$cmd = New-sqmOlaBackupCommand -Parameter $base
Assert-That ($cmd -like 'EXECUTE `[master`].`[dbo`].`[DatabaseBackup`]*') 'T-SQL beginnt mit EXECUTE [master].[dbo].[DatabaseBackup]'
Assert-That ($cmd -match "@CleanupTime\s+= 168,") 'Int unquotiert'
Assert-That ($cmd -match "@Databases\s+= 'USER_DATABASES',") 'Text quotiert'
Assert-That ($cmd.IndexOf('@Databases') -lt $cmd.IndexOf('@BackupType') -and $cmd.IndexOf('@BackupType') -lt $cmd.IndexOf('@CleanupTime') -and $cmd.IndexOf('@CleanupTime') -lt $cmd.IndexOf('@LogToTable')) 'Reihenfolge der Prozedur'
Assert-That ($cmd.TrimEnd().EndsWith("'Y';")) 'endet mit Semikolon'
$q = New-sqmOlaBackupCommand -Parameter @{ Databases = "O'Brien"; BackupType = 'FULL'; Description = ([string][char]0x00FC + 'ber') }
Assert-That ($q -match "@Databases\s+= 'O''Brien'") 'Hochkomma verdoppelt'
Assert-That ($q -match "@Description\s+= N'") 'Nicht-ASCII mit N-Praefix'
Assert-That (-not ((New-sqmOlaBackupCommand -Parameter @{ Databases = 'X'; BackupType = 'FULL'; Verify = ''; Compress = $null }) -match 'Verify|Compress')) 'leere Werte werden weggelassen'
$d = New-sqmOlaBackupCommand -Parameter @{ Databases = 'X'; BackupType = 'FULL'; ExpireDate = '2027-01-31 18:30' }
Assert-That ($d -match "@ExpireDate\s+= '2027-01-31T18:30:00'") 'Datum ISO-formatiert'
$err = $null; try { New-sqmOlaBackupCommand -Parameter @{ BackupType = 'FULL'; CleanupTime = 'abc' } | Out-Null } catch { $err = $_ }
Assert-That ([bool]$err) 'ungueltige Zahl wirft Fehler'
$s = New-sqmOlaBackupCommand -Parameter $base -Format Sqlcmd
Assert-That ($s -like 'sqlcmd -E -S $(ESCAPE_SQUOTE(SRVR)) -d master -Q "EXECUTE `[dbo`].`[DatabaseBackup`] @Databases*" -b') 'sqlcmd wie Olas CmdExec-Schritte'
$p = New-sqmOlaBackupCommand -Parameter $base -Format PowerShell -SqlInstance SQL01
Assert-That ($p -match "Invoke-DbaQuery -SqlInstance 'SQL01'" -and $p -match '-EnableException') 'PowerShell mit Invoke-DbaQuery -EnableException'
$tokens = $null; $perr = $null
[void][System.Management.Automation.Language.Parser]::ParseInput($p, [ref]$tokens, [ref]$perr)
Assert-That ($perr.Count -eq 0) 'PowerShell-Ausgabe ist syntaktisch gueltig'
$j = New-sqmOlaBackupCommand -Parameter $base -Format AgentJob -ScheduleType Weekly -ScheduleWeekDays Monday, Friday -ScheduleTime '23:30' -JobOutputFile
Assert-That ($j -match "@JobName sysname = N'DatabaseBackup - USER_DATABASES - FULL'") 'Job-Name automatisch'
Assert-That ($j -match '@freq_type = 8, @freq_interval = 34' -and $j -match '@active_start_time = 233000') 'Wochenplan Mo+Fr 23:30'
Assert-That ($j -match "@Databases\s+= ''USER_DATABASES''") 'Befehl im Job korrekt doppelt quotiert'
Assert-That ($j -match 'SQLLOGDIR') 'Ausgabedatei mit Agent-Token'
$j2 = New-sqmOlaBackupCommand -Parameter (Join-Hash $base @{ BackupType = 'LOG' }) -Format AgentJob -ScheduleType Interval -IntervalMinutes 15 -JobName 'X'
Assert-That ($j2 -match '@freq_subday_type = 4, @freq_subday_interval = 15') 'Intervallplan 15 Minuten'

Write-Host 'Pruefregeln' -ForegroundColor Cyan
Assert-That ((Get-Issue $base | Where-Object Severity -eq 'Error').Count -eq 0) 'Standardfall fehlerfrei'
Assert-That (Test-HasError @{ Databases = 'X' } 'BackupType') 'BackupType Pflicht'
Assert-That (Test-HasError @{ BackupType = 'FULL' } 'Databases') 'Databases oder AvailabilityGroups Pflicht'
Assert-That (Test-HasError (Join-Hash $base @{ AvailabilityGroups = 'AG1' }) 'AvailabilityGroups') 'Databases und AvailabilityGroups exklusiv'
Assert-That (Test-HasError (Join-Hash $base @{ URL = 'https://a/b'; Directory = 'D:\' }) 'URL') 'URL und Directory exklusiv'
Assert-That (Test-HasError (@{ Databases = 'X'; BackupType = 'FULL'; URL = 'https://a/b'; CleanupTime = '24' }) 'CleanupTime') 'CleanupTime nicht bei URL'
Assert-That (Test-HasError (Join-Hash $base @{ NumberOfFiles = '4'; FileName = '{DatabaseName}.{FileExtension}' }) 'FileName') '{FileNumber} bei mehreren Dateien'
Assert-That (Test-HasError (Join-Hash $base @{ NumberOfFiles = '3'; Directory = 'D:\a, E:\b' }) 'NumberOfFiles') 'NumberOfFiles teilbar durch Verzeichnisse'
Assert-That (Test-HasError (Join-Hash $base @{ MaxTransferSize = '100000' }) 'MaxTransferSize') 'MaxTransferSize Vielfaches von 64 KB'
Assert-That (-not (Test-HasError (Join-Hash $base @{ MaxTransferSize = '4194304' }) 'MaxTransferSize')) 'MaxTransferSize 4 MB ok'
Assert-That (Test-HasError (Join-Hash $base @{ Encrypt = 'Y'; EncryptionAlgorithm = 'AES_256' }) 'ServerCertificate') 'native Verschluesselung braucht Zertifikat'
Assert-That (-not (Get-Issue (Join-Hash $base @{ Encrypt = 'Y'; EncryptionAlgorithm = 'AES_256'; ServerCertificate = 'C' }) | Where-Object Severity -eq 'Error')) 'native Verschluesselung vollstaendig ok'
Assert-That (Test-HasError (Join-Hash $base @{ Encrypt = 'Y'; EncryptionAlgorithm = 'RC4_128'; ServerCertificate = 'C' }) 'EncryptionAlgorithm') 'RC4 nur LiteSpeed'
Assert-That (Test-HasError (Join-Hash $base @{ BackupType = 'LOG'; Init = 'Y' }) 'Init') 'Init nicht bei LOG'
Assert-That (Test-HasError (Join-Hash $base @{ NoRecovery = 'Y' }) 'NoRecovery') 'NoRecovery nur LOG'
Assert-That (Test-HasError (Join-Hash $base @{ ChangeBackupType = 'Y' }) 'ChangeBackupType') 'ChangeBackupType nicht bei FULL'
Assert-That (Test-HasError (Join-Hash $base @{ BackupType = 'LOG'; MinLogSizeSinceLastLogBackup = '100' }) 'MinTimeSinceLastLogBackup') 'MinLogSize nur paarweise'
Assert-That (Test-HasError (Join-Hash $base @{ Threads = '4' }) 'Threads') 'Threads nur Drittanbieter'
Assert-That (Test-HasError (Join-Hash $base @{ BackupSoftware = 'DATA_DOMAIN_BOOST' }) 'DataDomainBoostHost') 'DD Boost Pflichtfelder'
Assert-That (Test-HasError (Join-Hash $base @{ ExpireDate = '2027-01-01' }) 'ExpireDate') 'ExpireDate nur LiteSpeed'
Assert-That (Test-HasError (Join-Hash $base @{ CompressionAlgorithm = 'ZSTD'; BackupSoftware = 'LITESPEED' }) 'CompressionAlgorithm') 'CompressionAlgorithm nur nativ'
Assert-That (Test-HasError (Join-Hash $base @{ DirectoryStructure = '{DatabaseName}{Foo}' }) 'DirectoryStructure') 'unbekanntes Token'
Assert-That (Test-HasError (Join-Hash $base @{ DirectoryStructure = '{ServerName}' }) 'DirectoryStructure') 'CleanupTime braucht {DatabaseName}/{BackupType}'
Assert-That (Test-HasError (Join-Hash $base @{ FileName = '{DatabaseName}.bak' }) 'FileName') 'FileName endet auf .{FileExtension}'
Assert-That (Test-HasError (Join-Hash $base @{ FileExtensionFull = '.bak' }) 'FileExtensionFull') 'Dateiendung ohne Punkt'
Assert-That (Test-HasError (Join-Hash $base @{ Verify = 'J' }) 'Verify') 'Y/N geprueft'
Assert-That (Test-HasError (Join-Hash $base @{ BlockSize = '1000' }) 'BlockSize') 'BlockSize Werteliste'

Write-Host 'GUI' -ForegroundColor Cyan
$form = Show-sqmOlaBackupGui -PassThru
try {
	& $m {
		param($Assert)
		Set-Item function:Assert-That $Assert
		$ui = $script:sobUi
		Assert-That ($ui.Fields.Count -eq 75) 'ein Eingabefeld je Parameter'
		Set-sobPreset 'User DBs - LOG (every 15 min)'
		[System.Windows.Forms.Application]::DoEvents()
		Assert-That ($ui.Output.Text -match "@BackupType\s+= 'LOG'") 'Vorlage erzeugt LOG-Befehl'
		Assert-That ($ui.Schedule.SelectedIndex -eq 3) 'LOG-Vorlage setzt Intervallplan'
		Assert-That ($ui.Valid.Text -like 'valid*') "Vorlage gueltig ($($ui.Valid.Text))"
		Set-sobFieldValue $ui.Fields['Init'] 'Y'
		Assert-That ($ui.Valid.Text -like '*error*') 'Fehler wird live angezeigt'
		Assert-That ($ui.Issues.Rows.Count -ge 1 -and $ui.Issues.Rows[0].Cells[1].Value -eq 'Init') 'Pruefliste zeigt den Fehler'
		Select-sobField 'Init'
		Assert-That ($ui.Pages['Options'].Visible -and -not $ui.Pages['Basics'].Visible) 'Sprung zum Feld zeigt die Kategorie'
		Assert-That ($ui.Form.BackColor.ToArgb() -eq $script:sobColors.Bg.ToArgb() -and $ui.Output.BackColor.ToArgb() -eq $script:sobColors.Editor.ToArgb()) 'dunkles Farbschema aktiv'
		Assert-That ($ui.GroupCount['Options'] -eq 1) 'Kategorie zaehlt gesetzte Parameter'
		$ui.Formats['AgentJob'].Checked = $true
		Assert-That ($ui.JobBox.Visible -and $ui.Output.Text -match 'sp_add_job') 'Agent-Job-Format'
		$jobScript = $ui.Output.Text
		Set-sobValues @{}
		Assert-That ($ui.Output.Text -notmatch '@Databases') 'Zuruecksetzen leert alles'

		# Oberflaeche durchgehend en-US: Beschriftungen, Knoepfe, Listen- und Kombinationsfeld-Eintraege,
		# Spaltenkoepfe, Prueflisten-Meldungen, Tooltips, Hilfe- und Platzhaltertexte, erzeugtes Job-Skript
		$germanPattern = '(?i)\b(und|nicht|der|die|das|auf|fuer|ueber|bitte|seite|datenbank\w*|pruef\w*|aender\w*|keine?|wird|ausfuehren|trockenlauf|protokoll|vorlage|zeitplan|verbindung|sicherung\w*|verzeichnis\w*|fehler|hinweis|gueltig|anlegen|speichern|laden|oder|nur|mit|bei)\b'
		$uiTexts = New-Object System.Collections.Generic.List[string]
		$collectTexts = {
			param($c)
			if ($c.Text -and $c -isnot [System.Windows.Forms.RichTextBox] -and $c -isnot [System.Windows.Forms.TextBox]) { $uiTexts.Add([string]$c.Text) }
			$tt = $ui.Tip.GetToolTip($c); if ($tt) { $uiTexts.Add($tt) }
			if ($c -is [System.Windows.Forms.ComboBox] -or $c -is [System.Windows.Forms.ListBox]) { foreach ($it in $c.Items) { $uiTexts.Add([string]$it) } }
			if ($c -is [System.Windows.Forms.DataGridView]) {
				foreach ($col in $c.Columns) { $uiTexts.Add([string]$col.HeaderText) }
				foreach ($row in $c.Rows) { foreach ($cell in $row.Cells) { $uiTexts.Add([string]$cell.Value) } }
			}
			foreach ($k in $c.Controls) { & $collectTexts $k }
		}
		& $collectTexts $ui.Form
		foreach ($f in $ui.Fields.Values) { Show-sobHelp $f.Def.Name; $uiTexts.Add($ui.Help.Text); $uiTexts.Add((Get-sobCue $f.Def)) }
		foreach ($p in (Get-sobPreset).Keys) { Set-sobPreset $p; $uiTexts.Add($ui.Message.Text); foreach ($row in $ui.Issues.Rows) { $uiTexts.Add([string]$row.Cells[2].Value) } }
		$jobLines = @($jobScript -split "`r?`n" | Where-Object { $_ -match '^\s*--|PRINT|RAISERROR|@description|@name =' })
		$uiTexts.AddRange([string[]]$jobLines)
		$germanHits = @($uiTexts | Where-Object { $_ -match $germanPattern } | Select-Object -Unique)
		Assert-That ($germanHits.Count -eq 0) ("Oberflaeche en-US, {0} Texte geprueft{1}" -f $uiTexts.Count, $(if ($germanHits) { ': ' + ($germanHits -join ' | ') } else { '' }))
		Set-sobValues @{}

		# Datenbankauswahl mit gefuellten Listen: Dialog muss sich schliessen lassen (0.1.1.0 hing hier).
		# Waechter beendet den Test, falls ShowDialog nicht zurueckkehrt.
		$ui.Info = [pscustomobject]@{ Databases = @('master', 'model', 'msdb', 'Sales', 'Stage'); AvailabilityGroups = @() }
		$script:pickerTexts = @()
		if (-not ('SobTestWatchdog' -as [type])) {
			Add-Type 'public static class SobTestWatchdog { static volatile bool armed; public static void Start(int ms, string msg) { armed = true; var t = new System.Threading.Thread(() => { System.Threading.Thread.Sleep(ms); if (armed) { System.Console.Error.WriteLine(msg); System.Environment.Exit(1); } }); t.IsBackground = true; t.Start(); } public static void Stop() { armed = false; } }'
		}
		[SobTestWatchdog]::Start(20000, '  FAIL  Datenbankauswahl haengt (ShowDialog kehrt nicht zurueck)')
		$pt = New-Object System.Windows.Forms.Timer; $pt.Interval = 500
		$pt.Add_Tick({
				$this.Stop()
				$dlg = @($script:sobUi.Form.OwnedForms)[0]
				$walk = { param($c) if ($c.Text) { $script:pickerTexts += [string]$c.Text }; foreach ($k in $c.Controls) { & $walk $k } }
				& $walk $dlg
				$lists = @($dlg.Controls[0].Controls | Where-Object { $_ -is [System.Windows.Forms.CheckedListBox] })
				$lists[0].SetItemChecked(3, $true)
				$lists[1].SetItemChecked(4, $true)
				$dlg.DialogResult = 'OK'
			})
		$pt.Start()
		Show-sobDatabasePicker 'Databases'
		[SobTestWatchdog]::Stop()
		Assert-That ((Get-sobFieldValue $ui.Fields['Databases']) -eq 'Sales, -Stage') "Datenbankauswahl uebernimmt Ein-/Ausschluss ($(Get-sobFieldValue $ui.Fields['Databases']))"
		$pickerHits = @($script:pickerTexts | Where-Object { $_ -match $germanPattern })
		Assert-That ($pickerHits.Count -eq 0) ("Auswahldialog en-US{0}" -f $(if ($pickerHits) { ': ' + ($pickerHits -join ' | ') } else { '' }))
		$ui.Info = $null
		Set-sobValues @{}
	} ${function:Assert-That}
} finally { $form.Close(); $form.Dispose() }

if ($SqlInstance) {
	Write-Host "Live gegen $SqlInstance" -ForegroundColor Cyan
	& $m {
		param($inst, $cred, $Assert)
		Set-Item function:Assert-That $Assert
		$cs = New-sobConnectionString -SqlInstance $inst -SqlCredential $cred
		$info = Get-sobServerInfo -ConnectionString $cs
		Assert-That ([bool]$info.OlaVersion) "DatabaseBackup gefunden (Ola $($info.OlaVersion))"
		$ok = New-sqmOlaBackupCommand -Parameter @{ Databases = 'SYSTEM_DATABASES'; BackupType = 'FULL'; Execute = 'N'; LogToTable = 'N' }
		$r = Invoke-sobSqlBatch -ConnectionString $cs -Command $ok
		Assert-That $r.Success 'Trockenlauf mit gueltigen Parametern ok'
		Assert-That ([bool]($r.Messages -match 'BACKUP DATABASE')) 'Ola gibt BACKUP-Befehle aus'
		$bad = New-sqmOlaBackupCommand -Parameter @{ Databases = 'SYSTEM_DATABASES'; BackupType = 'FULL'; Execute = 'N'; Encrypt = 'Y'; EncryptionAlgorithm = 'AES_256'; ServerCertificate = 'gibt_es_nicht_42' }
		$r = Invoke-sobSqlBatch -ConnectionString $cs -Command $bad
		Assert-That (-not $r.Success -and ($r.Messages -match 'ServerCertificate')) 'serverseitiger Fehler wird erkannt'
	} $SqlInstance $SqlCredential ${function:Assert-That}
}

Write-Host ''
if ($script:fail) { Write-Host "$script:fail Test(s) fehlgeschlagen." -ForegroundColor Red; exit 1 }
Write-Host 'Alle Tests bestanden.' -ForegroundColor Green
