<#
	WinForms-Aufbau und Logik der GUI. Alle Handler greifen ueber $script:sobUi auf die
	Controls zu (Modul-Scope), nicht ueber Variablen der aufrufenden Funktion - so laufen
	sie auch nach Show-sqmOlaBackupGui -PassThru noch korrekt.
#>

$script:sobStd = '(default)'

# ===========================================================================================
# Konfiguration (letzte Server / Login, nie das Passwort)
# ===========================================================================================
function Read-sobConfig {
	$cfg = [pscustomobject]@{ Servers = @(); Auth = 'Windows'; Login = '' }
	try {
		if (Test-Path $script:sobConfigPath) {
			$j = Get-Content $script:sobConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
			$cfg.Servers = @($j.Servers | Where-Object { $_ })
			if ($j.Auth) { $cfg.Auth = $j.Auth }
			if ($j.Login) { $cfg.Login = $j.Login }
		}
	} catch { }
	$cfg
}

function Save-sobConfig {
	param([string]$Server, [string]$Auth, [string]$Login)
	try {
		$cfg = Read-sobConfig
		$servers = @($Server) + @($cfg.Servers | Where-Object { $_ -and $_ -ne $Server }) | Select-Object -First 10
		$dir = Split-Path $script:sobConfigPath
		if (-not (Test-Path $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
		[pscustomobject]@{ Servers = @($servers); Auth = $Auth; Login = $Login } |
			ConvertTo-Json | Set-Content -Path $script:sobConfigPath -Encoding UTF8
	} catch { }
}

# ===========================================================================================
# Vorlagen
# ===========================================================================================
function Get-sobPreset {
	[ordered]@{
		'User DBs - FULL (daily)'          = @{ Databases = 'USER_DATABASES'; BackupType = 'FULL'; Verify = 'Y'; Checksum = 'Y'; Compress = 'Y'; CleanupTime = '168'; LogToTable = 'Y' }
		'User DBs - DIFF'                  = @{ Databases = 'USER_DATABASES'; BackupType = 'DIFF'; ChangeBackupType = 'Y'; Verify = 'Y'; Checksum = 'Y'; Compress = 'Y'; CleanupTime = '168'; LogToTable = 'Y' }
		'User DBs - LOG (every 15 min)'    = @{ Databases = 'USER_DATABASES'; BackupType = 'LOG'; ChangeBackupType = 'Y'; Verify = 'Y'; Checksum = 'Y'; Compress = 'Y'; CleanupTime = '168'; LogToTable = 'Y' }
		'System DBs - FULL'                = @{ Databases = 'SYSTEM_DATABASES'; BackupType = 'FULL'; Verify = 'Y'; Checksum = 'Y'; Compress = 'Y'; CleanupTime = '168'; LogToTable = 'Y' }
		'Ad-hoc COPY_ONLY (single DB)'     = @{ Databases = ''; BackupType = 'FULL'; CopyOnly = 'Y'; Checksum = 'Y'; Compress = 'Y'; Verify = 'Y'; LogToTable = 'Y' }
		'Large DB - striping & tuning'     = @{ Databases = 'USER_DATABASES'; BackupType = 'FULL'; Checksum = 'Y'; Compress = 'Y'; NumberOfFiles = '4'; BufferCount = '50'; MaxTransferSize = '4194304'; CleanupTime = '168'; LogToTable = 'Y' }
		'Dry run (output only)'            = @{ Databases = 'USER_DATABASES'; BackupType = 'FULL'; LogToTable = 'N'; Execute = 'N' }
	}
}

# ===========================================================================================
# Formular-Bausteine
# ===========================================================================================
function New-sobLabel([string]$Text) {
	$l = New-Object System.Windows.Forms.Label
	$l.Text = $Text
	$l.AutoSize = $true
	$l.Anchor = 'Left'
	$l.Margin = New-Object System.Windows.Forms.Padding(3, 7, 3, 3)
	$l
}

function New-sobButton([string]$Text, [int]$Width = 110) {
	$b = New-Object System.Windows.Forms.Button
	$b.Text = $Text
	$b.Width = $Width
	$b.Height = 27
	$b
}

function Set-sobCueBanner {
	param($TextBox, [string]$Text)
	if (-not $Text -or -not $TextBox.IsHandleCreated) { return }
	Initialize-sobNative
	[void][Sob.Native]::SendMessage($TextBox.Handle, 0x1501, [System.IntPtr]1, $Text)
}

function New-sobField {
	<# Baut Label + Eingabe (+ optional Knopf) fuer einen Ola-Parameter in eine Tabellenzeile. #>
	param($Def, $Table, $Tip)
	$ui = $script:sobUi

	$lbl = New-Object System.Windows.Forms.Label
	$lbl.Text = '@' + $Def.Name + $(if ($Def.Required) { ' *' } else { '' })
	$lbl.AutoSize = $true
	$lbl.Anchor = 'Left'
	$lbl.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 0)

	if ($Def.Type -in 'YN', 'Enum') {
		$ctl = New-Object System.Windows.Forms.ComboBox
		$ctl.DropDownStyle = 'DropDownList'
		$std = if ($null -ne $Def.Default) { "$script:sobStd $($Def.Default)" } else { $script:sobStd }
		[void]$ctl.Items.Add($std)
		$vals = if ($Def.Type -eq 'YN') { @('Y', 'N') } else { $Def.Values }
		foreach ($v in $vals) { [void]$ctl.Items.Add($v) }
		$ctl.SelectedIndex = 0
		$ctl.Width = if ($Def.Type -eq 'YN') { 140 } else { 300 }
		$ctl.Anchor = 'Left'
		$ctl.Add_SelectedIndexChanged({ Update-sobOutput })
	} elseif ($Def.Special -in 'Certificate', 'AsymmetricKey', 'Credential') {
		$ctl = New-Object System.Windows.Forms.ComboBox
		$ctl.DropDownStyle = 'DropDown'
		$ctl.Anchor = 'Left, Right'
		$ctl.Add_TextChanged({ Update-sobOutput })
	} else {
		$ctl = New-Object System.Windows.Forms.TextBox
		$ctl.Anchor = 'Left, Right'
		if ($Def.Type -in 'Int', 'Date') { $ctl.Anchor = 'Left'; $ctl.Width = 160 }
		if ($Def.Secret) { $ctl.UseSystemPasswordChar = $true }
		$ctl.Add_TextChanged({ Update-sobOutput })
	}
	$ctl.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
	$ctl.Tag = $Def.Name
	$ctl.Add_Enter({ Show-sobHelp $this.Tag })

	$btn = $null
	switch ($Def.Special) {
		'Databases' { $btn = New-sobButton 'Select...' 80; $btn.Add_Click({ Show-sobDatabasePicker $this.Tag }) }
		'Folder' { $btn = New-sobButton 'Folder...' 80; $btn.Add_Click({ Show-sobFolderPicker $this.Tag }) }
		'Token' { $btn = New-sobButton 'Tokens...' 80; $btn.Add_Click({ Show-sobTokenMenu $this }) }
	}
	if ($Def.Name -eq 'AvailabilityGroups') { $btn = New-sobButton 'Select...' 80; $btn.Add_Click({ Show-sobDatabasePicker $this.Tag }) }
	if ($btn) { $btn.Tag = $Def.Name; $btn.Height = 24; $btn.Margin = New-Object System.Windows.Forms.Padding(3, 2, 3, 2) }

	$row = $Table.RowCount
	$Table.RowCount++
	[void]$Table.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
	$Table.Controls.Add($lbl, 0, $row)
	$Table.Controls.Add($ctl, 1, $row)
	if ($btn) { $Table.Controls.Add($btn, 2, $row) }

	$tipText = $Def.Help
	if ($null -ne $Def.Default) { $tipText += "`r`nDefault: $($Def.Default)" }
	$Tip.SetToolTip($lbl, $tipText)
	$Tip.SetToolTip($ctl, $tipText)
	$lbl.Tag = $Def.Name
	$lbl.Add_Click({ Show-sobHelp $this.Tag; $script:sobUi.Fields[$this.Tag].Control.Focus() })

	$ui.Fields[$Def.Name] = @{ Def = $Def; Control = $ctl; Label = $lbl; Button = $btn }
}

# ===========================================================================================
# Formularaufbau
# ===========================================================================================
function New-sobMainForm {
	$ui = @{ Loading = $true; Fields = [ordered]@{}; Info = $null; Conn = $null }
	$script:sobUi = $ui
	$tip = New-Object System.Windows.Forms.ToolTip
	$tip.AutoPopDelay = 20000
	$tip.InitialDelay = 400
	$ui.Tip = $tip

	$form = New-Object System.Windows.Forms.Form
	$form.Text = "sqmOlaBackupBuilder $script:sobModuleVersion - build Ola Hallengren DatabaseBackup calls"
	$form.Size = New-Object System.Drawing.Size(1440, 920)
	$form.MinimumSize = New-Object System.Drawing.Size(1100, 700)
	$form.StartPosition = 'CenterScreen'
	$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
	$ui.Form = $form

	$root = New-Object System.Windows.Forms.TableLayoutPanel
	$root.Dock = 'Fill'
	$root.ColumnCount = 1
	$root.RowCount = 3
	$root.Padding = New-Object System.Windows.Forms.Padding(6)
	[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 62)))
	[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 44)))
	[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))

	# --- Verbindung ---------------------------------------------------------------------------
	$gConn = New-Object System.Windows.Forms.GroupBox
	$gConn.Text = 'Connection (optional - for the database list, certificates, dry run and job creation)'
	$gConn.Dock = 'Fill'
	$fConn = New-Object System.Windows.Forms.FlowLayoutPanel
	$fConn.Dock = 'Fill'
	$fConn.WrapContents = $false
	$ui.Server = New-Object System.Windows.Forms.ComboBox; $ui.Server.Width = 220
	$ui.Auth = New-Object System.Windows.Forms.ComboBox; $ui.Auth.DropDownStyle = 'DropDownList'; $ui.Auth.Width = 165
	[void]$ui.Auth.Items.AddRange(@('Windows Authentication', 'SQL Server Authentication'))
	$ui.Login = New-Object System.Windows.Forms.TextBox; $ui.Login.Width = 110
	$ui.Password = New-Object System.Windows.Forms.TextBox; $ui.Password.Width = 110; $ui.Password.UseSystemPasswordChar = $true
	foreach ($c in $ui.Server, $ui.Auth, $ui.Login, $ui.Password) { $c.Margin = New-Object System.Windows.Forms.Padding(3, 4, 3, 3) }
	$ui.Trust = New-Object System.Windows.Forms.CheckBox
	$ui.Trust.Text = 'TrustServerCertificate'; $ui.Trust.Checked = $true; $ui.Trust.AutoSize = $true
	$ui.Trust.Margin = New-Object System.Windows.Forms.Padding(8, 6, 3, 3)
	$ui.Connect = New-sobButton 'Connect' 90
	$ui.Status = New-sobLabel 'not connected - the command can still be built completely'
	$ui.Status.ForeColor = [System.Drawing.Color]::DimGray
	$fConn.Controls.AddRange(@(
			(New-sobLabel 'Server:'), $ui.Server, $ui.Auth, (New-sobLabel 'Login:'), $ui.Login,
			(New-sobLabel 'Password:'), $ui.Password, $ui.Trust, $ui.Connect, $ui.Status))
	$gConn.Controls.Add($fConn)
	$root.Controls.Add($gConn, 0, 0)

	# --- Werkzeugleiste -----------------------------------------------------------------------
	$fBar = New-Object System.Windows.Forms.FlowLayoutPanel
	$fBar.Dock = 'Fill'
	$fBar.WrapContents = $false
	$ui.Preset = New-Object System.Windows.Forms.ComboBox; $ui.Preset.DropDownStyle = 'DropDownList'; $ui.Preset.Width = 250
	[void]$ui.Preset.Items.Add('-- choose a template --')
	foreach ($k in (Get-sobPreset).Keys) { [void]$ui.Preset.Items.Add($k) }
	$ui.Preset.SelectedIndex = 0
	$ui.ProcDb = New-Object System.Windows.Forms.TextBox; $ui.ProcDb.Width = 110; $ui.ProcDb.Text = 'master'
	$ui.ProcSchema = New-Object System.Windows.Forms.TextBox; $ui.ProcSchema.Width = 50; $ui.ProcSchema.Text = 'dbo'
	foreach ($c in $ui.Preset, $ui.ProcDb, $ui.ProcSchema) { $c.Margin = New-Object System.Windows.Forms.Padding(3, 8, 3, 3) }
	$ui.Reset = New-sobButton 'Reset all' 130
	$ui.Load = New-sobButton 'Load...' 80
	$ui.Save = New-sobButton 'Save...' 90
	foreach ($b in $ui.Reset, $ui.Load, $ui.Save) { $b.Margin = New-Object System.Windows.Forms.Padding(3, 6, 3, 3) }
	$ui.SetCount = New-sobLabel ''
	$ui.SetCount.Margin = New-Object System.Windows.Forms.Padding(12, 11, 3, 3)
	$ui.SetCount.ForeColor = [System.Drawing.Color]::DimGray
	$ui.Message = New-sobLabel ''
	$ui.Message.Margin = New-Object System.Windows.Forms.Padding(12, 11, 3, 3)
	$fBar.Controls.AddRange(@(
			(New-sobLabel 'Template:'), $ui.Preset, (New-sobLabel '   Procedure in database:'), $ui.ProcDb,
			(New-sobLabel 'Schema:'), $ui.ProcSchema, $ui.Reset, $ui.Load, $ui.Save, $ui.SetCount, $ui.Message))
	foreach ($l in @($fBar.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_ -ne $ui.SetCount -and $_ -ne $ui.Message })) { $l.Margin = New-Object System.Windows.Forms.Padding(3, 11, 3, 3) }
	$root.Controls.Add($fBar, 0, 1)
	Set-sobFillLabel $ui.Status
	Set-sobFillLabel $ui.Message

	# --- Hauptbereich -------------------------------------------------------------------------
	$split = New-Object System.Windows.Forms.SplitContainer
	$split.Dock = 'Fill'
	$split.Orientation = 'Vertical'
	$ui.Split = $split

	# links: Kategorienliste (wie der Optionen-Dialog von Visual Studio), Felder, Hilfe
	$left = New-Object System.Windows.Forms.TableLayoutPanel
	$left.Dock = 'Fill'; $left.ColumnCount = 2; $left.RowCount = 2
	[void]$left.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Absolute', 230)))
	[void]$left.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
	[void]$left.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
	[void]$left.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 84)))

	$nav = New-Object System.Windows.Forms.ListBox
	$nav.Dock = 'Fill'
	$nav.DrawMode = 'OwnerDrawFixed'
	$nav.ItemHeight = 32
	$nav.IntegralHeight = $false
	$nav.Margin = New-Object System.Windows.Forms.Padding(0, 0, 6, 0)
	$nav.Add_DrawItem({ param($s, $e) Invoke-sobDrawNav $s $e })
	$nav.Add_SelectedIndexChanged({ Show-sobGroup $script:sobUi.Nav.SelectedItem })
	$ui.Nav = $nav

	$content = New-Object System.Windows.Forms.Panel
	$content.Dock = 'Fill'
	$ui.Pages = [ordered]@{}
	$ui.GroupCount = @{}

	foreach ($grp in (Get-sobParameterDefinition | Group-Object Group)) {
		$tbl = New-Object System.Windows.Forms.TableLayoutPanel
		$tbl.Dock = 'Fill'
		$tbl.AutoScroll = $true
		$tbl.Visible = $false
		$tbl.ColumnCount = 3
		$tbl.RowCount = 0
		$tbl.Padding = New-Object System.Windows.Forms.Padding(4, 6, 20, 4)
		[void]$tbl.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Absolute', 250)))
		[void]$tbl.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
		[void]$tbl.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Absolute', 90)))
		foreach ($d in $grp.Group) { New-sobField -Def $d -Table $tbl -Tip $tip }
		# Fuellzeile, damit die Zeilen oben bleiben
		$tbl.RowCount++
		[void]$tbl.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
		$content.Controls.Add($tbl)
		$ui.Pages[$grp.Name] = $tbl
		$ui.GroupCount[$grp.Name] = 0
		[void]$nav.Items.Add($grp.Name)
	}
	$left.Controls.Add($nav, 0, 0)
	$left.Controls.Add($content, 1, 0)

	$ui.Help = New-Object System.Windows.Forms.Label
	$ui.Help.Dock = 'Fill'
	$ui.Help.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 6)
	$ui.Help.Margin = New-Object System.Windows.Forms.Padding(0, 6, 0, 0)
	$ui.Help.Text = 'Click a field for help. Only parameters you set go into the command - "(default)" or empty means the Ola default.'
	$left.Controls.Add($ui.Help, 0, 1)
	$left.SetColumnSpan($ui.Help, 2)
	$split.Panel1.Controls.Add($left)

	# rechts: Format, Job-Optionen, Ausgabe, Pruefung
	$right = New-Object System.Windows.Forms.TableLayoutPanel
	$right.Dock = 'Fill'; $right.ColumnCount = 1; $right.RowCount = 5
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 34)))
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 62)))
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 40)))
	[void]$right.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 38)))

	$fFmt = New-Object System.Windows.Forms.FlowLayoutPanel
	$fFmt.Dock = 'Fill'; $fFmt.WrapContents = $false
	$ui.Formats = [ordered]@{}
	foreach ($f in @(@('TSql', 'T-SQL'), @('Sqlcmd', 'sqlcmd (CmdExec)'), @('PowerShell', 'PowerShell (dbatools)'), @('AgentJob', 'SQL Agent job'))) {
		$rb = New-Object System.Windows.Forms.RadioButton
		$rb.Text = $f[1]; $rb.Tag = $f[0]; $rb.AutoSize = $true
		$rb.Margin = New-Object System.Windows.Forms.Padding(3, 6, 10, 3)
		$rb.Add_CheckedChanged({ if ($this.Checked) { Update-sobJobPanel; Update-sobOutput } })
		$ui.Formats[$f[0]] = $rb
		$fFmt.Controls.Add($rb)
	}
	$ui.Formats['TSql'].Checked = $true
	$right.Controls.Add($fFmt, 0, 0)

	# Job-Optionen
	$gJob = New-Object System.Windows.Forms.GroupBox
	$gJob.Text = 'SQL Agent job'
	$gJob.Dock = 'Fill'
	$gJob.Height = 136
	$tJob = New-Object System.Windows.Forms.TableLayoutPanel
	$tJob.Dock = 'Fill'; $tJob.ColumnCount = 1; $tJob.RowCount = 3
	$f1 = New-Object System.Windows.Forms.FlowLayoutPanel; $f1.AutoSize = $true; $f1.WrapContents = $false
	$f2 = New-Object System.Windows.Forms.FlowLayoutPanel; $f2.AutoSize = $true; $f2.WrapContents = $false
	$ui.JobName = New-Object System.Windows.Forms.TextBox; $ui.JobName.Width = 230
	$ui.JobCategory = New-Object System.Windows.Forms.TextBox; $ui.JobCategory.Width = 150; $ui.JobCategory.Text = 'Database Maintenance'
	$ui.JobOwner = New-Object System.Windows.Forms.TextBox; $ui.JobOwner.Width = 80; $ui.JobOwner.Text = 'sa'
	$ui.JobOutput = New-Object System.Windows.Forms.CheckBox; $ui.JobOutput.Text = 'Output file (SQLLOGDIR)'; $ui.JobOutput.Checked = $true; $ui.JobOutput.AutoSize = $true
	$ui.Schedule = New-Object System.Windows.Forms.ComboBox; $ui.Schedule.DropDownStyle = 'DropDownList'; $ui.Schedule.Width = 110
	[void]$ui.Schedule.Items.AddRange(@('no schedule', 'daily', 'weekly', 'interval'))
	$ui.Schedule.SelectedIndex = 0
	$ui.Time = New-Object System.Windows.Forms.ComboBox; $ui.Time.Width = 70; $ui.Time.MaxDropDownItems = 16
	for ($m = 0; $m -lt 1440; $m += 30) { [void]$ui.Time.Items.Add(('{0:00}:{1:00}' -f [math]::Floor($m / 60), ($m % 60))) }
	$ui.Time.Text = '01:00'
	$ui.Interval = New-Object System.Windows.Forms.NumericUpDown
	$ui.Interval.Minimum = 1; $ui.Interval.Maximum = 1440; $ui.Interval.Value = 15; $ui.Interval.Width = 60
	$ui.Days = [ordered]@{}
	foreach ($d in @(@('Monday', 'Mo'), @('Tuesday', 'Tu'), @('Wednesday', 'We'), @('Thursday', 'Th'), @('Friday', 'Fr'), @('Saturday', 'Sa'), @('Sunday', 'Su'))) {
		$cb = New-Object System.Windows.Forms.CheckBox; $cb.Text = $d[1]; $cb.Tag = $d[0]; $cb.AutoSize = $true
		$cb.Margin = New-Object System.Windows.Forms.Padding(0, 6, 0, 3)
		if ($d[0] -eq 'Sunday') { $cb.Checked = $true }
		$cb.Add_CheckedChanged({ Update-sobOutput })
		$ui.Days[$d[0]] = $cb
	}
	foreach ($c in $ui.JobName, $ui.JobCategory, $ui.JobOwner, $ui.Schedule, $ui.Time, $ui.Interval) { $c.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3) }
	$ui.JobOutput.Margin = New-Object System.Windows.Forms.Padding(6, 2, 3, 3)
	$f1.Controls.AddRange(@((New-sobLabel 'Name:'), $ui.JobName, (New-sobLabel 'Category:'), $ui.JobCategory, (New-sobLabel 'Owner:'), $ui.JobOwner))
	$ui.LblEvery = New-sobLabel 'every'
	$ui.LblMin = New-sobLabel 'min. from'
	$ui.LblAt = New-sobLabel 'at'
	$f2.Controls.AddRange(@((New-sobLabel 'Schedule:'), $ui.Schedule, $ui.LblEvery, $ui.Interval, $ui.LblMin, $ui.LblAt, $ui.Time) + @($ui.Days.Values))
	foreach ($l in @($f1.Controls) + @($f2.Controls) | Where-Object { $_ -is [System.Windows.Forms.Label] }) { $l.Margin = New-Object System.Windows.Forms.Padding(3, 6, 3, 3) }
	$tJob.Controls.Add($f1, 0, 0)
	$tJob.Controls.Add($f2, 0, 1)
	$tJob.Controls.Add($ui.JobOutput, 0, 2)
	$gJob.Controls.Add($tJob)
	$ui.JobBox = $gJob
	foreach ($c in $ui.JobName, $ui.JobCategory, $ui.JobOwner) { $c.Add_TextChanged({ Update-sobOutput }) }
	$ui.JobOutput.Add_CheckedChanged({ Update-sobOutput })
	$ui.Schedule.Add_SelectedIndexChanged({ Update-sobJobPanel; Update-sobOutput })
	$ui.Time.Add_TextChanged({ Update-sobOutput })
	$ui.Interval.Add_ValueChanged({ Update-sobOutput })
	$right.Controls.Add($gJob, 0, 1)

	# Ausgabe-Reiter
	# Ausgabe: zwei Umschaltflaechen statt TabControl (dessen Reiterstreifen bleibt sonst hell)
	$outBox = New-Object System.Windows.Forms.TableLayoutPanel
	$outBox.Dock = 'Fill'; $outBox.ColumnCount = 1; $outBox.RowCount = 2; $outBox.Margin = New-Object System.Windows.Forms.Padding(0)
	[void]$outBox.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 30)))
	[void]$outBox.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
	$fTabs = New-Object System.Windows.Forms.FlowLayoutPanel
	$fTabs.Dock = 'Fill'; $fTabs.WrapContents = $false; $fTabs.Margin = New-Object System.Windows.Forms.Padding(0)
	$ui.OutButtons = @()
	$i = 0
	foreach ($t in 'Command', 'Dry run / server output') {
		$tb = New-sobButton $t 210
		$tb.Tag = $i++
		$tb.Margin = New-Object System.Windows.Forms.Padding(0, 0, 2, 0)
		$tb.Add_Click({ Show-sobOutTab $this.Tag })
		$ui.OutButtons += $tb
		$fTabs.Controls.Add($tb)
	}
	$outHost = New-Object System.Windows.Forms.Panel
	$outHost.Dock = 'Fill'; $outHost.Margin = New-Object System.Windows.Forms.Padding(0)
	foreach ($n in 'Output', 'DryRun') {
		$rtb = New-Object System.Windows.Forms.RichTextBox
		$rtb.Dock = 'Fill'; $rtb.ReadOnly = $true; $rtb.WordWrap = $true; $rtb.ScrollBars = 'Vertical'; $rtb.DetectUrls = $false
		$rtb.Font = New-Object System.Drawing.Font('Consolas', 10)
		$ui[$n] = $rtb
		$outHost.Controls.Add($rtb)
	}
	$outBox.Controls.Add($fTabs, 0, 0)
	$outBox.Controls.Add($outHost, 0, 1)
	$right.Controls.Add($outBox, 0, 2)

	$fAct = New-Object System.Windows.Forms.FlowLayoutPanel
	$fAct.Dock = 'Fill'; $fAct.WrapContents = $false
	$ui.Copy = New-sobButton 'Copy' 90
	$ui.SaveSql = New-sobButton 'Save as...' 100
	$ui.DryRunBtn = New-sobButton 'Dry run' 100
	$ui.Tip.SetToolTip($ui.DryRunBtn, "Runs the command on the server with @Execute = 'N': Ola checks all parameters (including edition, directories and certificates) and only prints the BACKUP commands.")
	$ui.CreateJob = New-sobButton 'Create job...' 110
	$ui.Valid = New-sobLabel ''
	$ui.Valid.Margin = New-Object System.Windows.Forms.Padding(10, 11, 3, 3)
	$ui.Valid.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
	foreach ($b in $ui.Copy, $ui.SaveSql, $ui.DryRunBtn, $ui.CreateJob) { $b.Margin = New-Object System.Windows.Forms.Padding(3, 6, 3, 3) }
	$fAct.Controls.AddRange(@($ui.Copy, $ui.SaveSql, $ui.DryRunBtn, $ui.CreateJob, $ui.Valid))
	$right.Controls.Add($fAct, 0, 3)

	$gv = New-Object System.Windows.Forms.DataGridView
	$gv.Dock = 'Fill'
	$gv.ReadOnly = $true
	$gv.RowHeadersVisible = $false
	$gv.AllowUserToAddRows = $false; $gv.AllowUserToDeleteRows = $false; $gv.AllowUserToResizeRows = $false
	$gv.SelectionMode = 'FullRowSelect'; $gv.MultiSelect = $false
	$gv.ColumnHeadersHeightSizeMode = 'DisableResizing'; $gv.ColumnHeadersHeight = 26
	foreach ($col in @(@('Type', 70), @('Parameter', 220), @('Message', 0))) {
		$i = $gv.Columns.Add($col[0], $col[0])
		if ($col[1]) { $gv.Columns[$i].Width = $col[1] } else { $gv.Columns[$i].AutoSizeMode = 'Fill' }
	}
	$gv.Add_CellDoubleClick({ param($s, $e) if ($e.RowIndex -ge 0) { Select-sobField ([string]$s.Rows[$e.RowIndex].Cells[1].Value) } })
	# lange Meldungen umbrechen statt abschneiden
	$gv.Columns[2].DefaultCellStyle.WrapMode = 'True'
	$gv.AutoSizeRowsMode = 'AllCells'
	$ui.Issues = $gv
	$right.Controls.Add($gv, 0, 4)
	$split.Panel2.Controls.Add($right)

	$root.Controls.Add($split, 0, 2)
	$form.Controls.Add($root)

	# --- Ereignisse ---------------------------------------------------------------------------
	$ui.Auth.Add_SelectedIndexChanged({
			$sql = $script:sobUi.Auth.SelectedIndex -eq 1
			$script:sobUi.Login.Enabled = $sql
			$script:sobUi.Password.Enabled = $sql
		})
	$ui.Connect.Add_Click({ Connect-sobServer })
	$ui.Preset.Add_SelectedIndexChanged({ if ($script:sobUi.Preset.SelectedIndex -gt 0) { Set-sobPreset $script:sobUi.Preset.SelectedItem } })
	$ui.Reset.Add_Click({ Set-sobValues @{} })
	$ui.Load.Add_Click({ Import-sobSettings })
	$ui.Save.Add_Click({ Export-sobSettings })
	$ui.ProcDb.Add_TextChanged({ Update-sobOutput })
	$ui.ProcSchema.Add_TextChanged({ Update-sobOutput })
	$ui.Copy.Add_Click({
			if ($script:sobUi.Output.Text) { [System.Windows.Forms.Clipboard]::SetText($script:sobUi.Output.Text); Set-sobStatus 'Command copied to the clipboard.' }
		})
	$ui.SaveSql.Add_Click({ Save-sobCommandFile })
	$ui.DryRunBtn.Add_Click({ Invoke-sobGuiDryRun })
	$ui.CreateJob.Add_Click({ Invoke-sobGuiCreateJob })
	$form.Add_Shown({
			$script:sobUi.Split.SplitterDistance = [int]($script:sobUi.Split.Width * 0.56)
			foreach ($f in $script:sobUi.Fields.Values) {
				if ($f.Control -is [System.Windows.Forms.TextBox]) { Set-sobCueBanner $f.Control (Get-sobCue $f.Def) }
			}
			Set-sobCueBanner $script:sobUi.JobName 'automatic: DatabaseBackup - <selection> - <type>'
		})

	$ui.Bold = New-Object System.Drawing.Font($form.Font, [System.Drawing.FontStyle]::Bold)
	Set-sobTheme $form
	Set-sobDarkToolTip $tip
	$ui.Help.BackColor = $script:sobColors.Surface
	$ui.Help.ForeColor = $script:sobColors.Text
	$ui.Nav.BackColor = $script:sobColors.Bg
	$nav.SelectedIndex = 0
	Show-sobOutTab 0
	$ui.Loading = $false
	Update-sobJobPanel
	$form
}

function Get-sobCue($Def) {
	if ($Def.Name -eq 'Databases') { return 'e.g. USER_DATABASES, -Test%' }
	if ($Def.Name -eq 'Directory') { return 'empty = default backup directory of the instance' }
	if ($Def.Name -eq 'CleanupTime') { return 'hours' }
	if ($Def.Type -eq 'Date') { return 'yyyy-MM-dd HH:mm' }
	if ($null -ne $Def.Default) { return "default: $($Def.Default)" }
	if ($Def.Type -eq 'Int') { return 'number' }
	''
}

# ===========================================================================================
# Werte lesen / setzen
# ===========================================================================================
function Get-sobFieldValue($Field) {
	$c = $Field.Control
	if ($c -is [System.Windows.Forms.ComboBox] -and $c.DropDownStyle -eq 'DropDownList') {
		if ($c.SelectedIndex -le 0) { return '' }
		return [string]$c.SelectedItem
	}
	[string]$c.Text
}

function Set-sobFieldValue($Field, [string]$Value) {
	$c = $Field.Control
	if ($c -is [System.Windows.Forms.ComboBox] -and $c.DropDownStyle -eq 'DropDownList') {
		$i = if ($Value) { $c.Items.IndexOf($Value) } else { 0 }
		$c.SelectedIndex = [math]::Max(0, $i)
	} else {
		$c.Text = $Value
	}
}

function Get-sobValues {
	$h = @{}
	foreach ($f in $script:sobUi.Fields.Values) {
		$v = Get-sobFieldValue $f
		if ($f.Def.Type -ne 'Text') { $v = $v.Trim() }
		if ($v.Trim() -ne '') { $h[$f.Def.Name] = $v }
	}
	$h
}

function Set-sobValues([hashtable]$Values) {
	$ui = $script:sobUi
	$ui.Loading = $true
	try {
		foreach ($f in $ui.Fields.Values) {
			$v = if ($Values.ContainsKey($f.Def.Name)) { [string]$Values[$f.Def.Name] } else { '' }
			Set-sobFieldValue $f $v
		}
	} finally { $ui.Loading = $false }
	Update-sobOutput
}

function Set-sobPreset([string]$Name) {
	$p = (Get-sobPreset)[$Name]
	if (-not $p) { return }
	$v = @{} + $p
	# eingetragenes Ziel nicht verwerfen
	$cur = Get-sobValues
	foreach ($k in 'Directory', 'URL', 'Credential', 'MirrorDirectory') { if ($cur.ContainsKey($k)) { $v[$k] = $cur[$k] } }
	if ($v.ContainsKey('URL')) { [void]$v.Remove('CleanupTime') }
	Set-sobValues $v
	if ($Name -like '*LOG*') {
		$script:sobUi.Schedule.SelectedIndex = 3; $script:sobUi.Interval.Value = 15
	} elseif ($Name -like '*FULL*') { $script:sobUi.Schedule.SelectedIndex = 1 }
	Set-sobStatus "Template '$Name' loaded."
}

function Get-sobFormat {
	foreach ($k in $script:sobUi.Formats.Keys) { if ($script:sobUi.Formats[$k].Checked) { return $k } }
	'TSql'
}

function Get-sobCommandArgs {
	$ui = $script:sobUi
	$a = @{
		ProcedureDatabase = if ($ui.ProcDb.Text.Trim()) { $ui.ProcDb.Text.Trim() } else { 'master' }
		ProcedureSchema   = if ($ui.ProcSchema.Text.Trim()) { $ui.ProcSchema.Text.Trim() } else { 'dbo' }
		JobCategory       = if ($ui.JobCategory.Text.Trim()) { $ui.JobCategory.Text.Trim() } else { 'Database Maintenance' }
		JobOwner          = if ($ui.JobOwner.Text.Trim()) { $ui.JobOwner.Text.Trim() } else { 'sa' }
		JobOutputFile     = $ui.JobOutput.Checked
		ScheduleType      = @('None', 'Daily', 'Weekly', 'Interval')[[math]::Max(0, $ui.Schedule.SelectedIndex)]
		ScheduleTime      = $ui.Time.Text.Trim()
		IntervalMinutes   = [int]$ui.Interval.Value
	}
	if ($ui.JobName.Text.Trim()) { $a.JobName = $ui.JobName.Text.Trim() }
	$days = @($ui.Days.Values | Where-Object { $_.Checked } | ForEach-Object { $_.Tag })
	if ($days.Count) { $a.ScheduleWeekDays = $days } elseif ($a.ScheduleType -eq 'Weekly') { $a.ScheduleWeekDays = @('Sunday') }
	if ($ui.Info) { $a.SqlInstance = $ui.Info.Server }
	$a
}

# ===========================================================================================
# Aktualisierung
# ===========================================================================================
function Update-sobJobPanel {
	$ui = $script:sobUi
	if (-not $ui -or $ui.Loading) { return }
	$job = (Get-sobFormat) -eq 'AgentJob'
	$ui.JobBox.Visible = $job
	$ui.CreateJob.Visible = $job
	$s = $ui.Schedule.SelectedIndex
	$ui.Time.Enabled = $s -gt 0
	foreach ($c in $ui.LblEvery, $ui.Interval, $ui.LblMin) { $c.Visible = $s -eq 3 }
	$ui.LblAt.Visible = $s -ne 3
	foreach ($cb in $ui.Days.Values) { $cb.Visible = $s -eq 2 }
}

function Update-sobOutput {
	$ui = $script:sobUi
	if (-not $ui -or $ui.Loading) { return }
	$values = Get-sobValues

	# gesetzte Parameter hervorheben, Anzahl pro Reiter
	$count = @{}
	foreach ($f in $ui.Fields.Values) {
		$set = $values.ContainsKey($f.Def.Name)
		$f.Label.Font = if ($set) { $ui.Bold } else { $ui.Form.Font }
		$f.Label.ForeColor = if ($set) { $script:sobColors.SynKeyword } else { $script:sobColors.Text }
		if ($set) { $count[$f.Def.Group] = 1 + [int]$count[$f.Def.Group] }
	}
	foreach ($g in @($ui.Pages.Keys)) { $ui.GroupCount[$g] = [int]$count[$g] }
	$ui.Nav.Invalidate()
	$ui.SetCount.Text = '{0} parameter(s) set' -f $values.Count

	# Pruefung
	$issues = @(Test-sqmOlaBackupParameter -Parameter $values)
	$ui.Issues.Rows.Clear()
	foreach ($i in ($issues | Sort-Object @{ e = { $_.Severity -ne 'Error' } })) {
		$r = $ui.Issues.Rows.Add($(if ($i.Severity -eq 'Error') { 'Error' } else { 'Warning' }), $i.Parameter, $i.Message)
		$ui.Issues.Rows[$r].DefaultCellStyle.ForeColor = if ($i.Severity -eq 'Error') { $script:sobColors.Critical } else { $script:sobColors.Warning }
	}
	$ui.Issues.ClearSelection()
	$errs = @($issues | Where-Object Severity -eq 'Error').Count
	$warns = $issues.Count - $errs
	if ($errs) {
		$ui.Valid.Text = "$errs error(s), $warns warning(s)"
		$ui.Valid.ForeColor = $script:sobColors.Critical
	} else {
		$ui.Valid.Text = if ($warns) { "valid, $warns warning(s)" } else { 'valid' }
		$ui.Valid.ForeColor = $script:sobColors.Ok
	}

	# Befehl
	try {
		$a = Get-sobCommandArgs
		$fmt = Get-sobFormat
		$ui.Output.ForeColor = $script:sobColors.Text
		$ui.Output.Text = New-sqmOlaBackupCommand -Parameter $values -Format $fmt @a
		Set-sobSyntaxColor $ui.Output -Language $(if ($fmt -eq 'PowerShell') { 'PowerShell' } else { 'Sql' })
	} catch {
		$ui.Output.ForeColor = $script:sobColors.Critical
		$ui.Output.Text = "-- Cannot build the command:`r`n-- $($_.Exception.Message)"
	}
}

function Show-sobOutTab([int]$Index) {
	$ui = $script:sobUi
	$ui.OutIndex = $Index
	$ui.Output.Visible = $Index -eq 0
	$ui.DryRun.Visible = $Index -eq 1
	for ($i = 0; $i -lt $ui.OutButtons.Count; $i++) {
		$b = $ui.OutButtons[$i]
		$b.BackColor = if ($i -eq $Index) { $script:sobColors.Accent } else { $script:sobColors.Surface }
		$b.FlatAppearance.BorderColor = if ($i -eq $Index) { $script:sobColors.Accent } else { $script:sobColors.Border }
	}
}

function Show-sobGroup([string]$Group) {
	foreach ($g in @($script:sobUi.Pages.Keys)) { $script:sobUi.Pages[$g].Visible = ($g -eq $Group) }
}

function Invoke-sobDrawNav($List, $e) {
	if ($e.Index -lt 0) { return }
	$c = $script:sobColors
	$name = [string]$List.Items[$e.Index]
	$sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
	$g = $e.Graphics
	$back = New-Object System.Drawing.SolidBrush($(if ($sel) { $c.Selection } else { $c.Bg }))
	$g.FillRectangle($back, $e.Bounds); $back.Dispose()
	if ($sel) {
		$bar = New-Object System.Drawing.SolidBrush($c.Accent)
		$g.FillRectangle($bar, $e.Bounds.X, $e.Bounds.Y, 3, $e.Bounds.Height); $bar.Dispose()
	}
	$r = New-Object System.Drawing.Rectangle(($e.Bounds.X + 12), $e.Bounds.Y, ($e.Bounds.Width - 50), $e.Bounds.Height)
	$flags = [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
	[System.Windows.Forms.TextRenderer]::DrawText($g, $name, $List.Font, $r, $c.Text, $flags)
	$n = [int]$script:sobUi.GroupCount[$name]
	if ($n) {
		$badge = New-Object System.Drawing.Rectangle(($e.Bounds.Right - 36), ($e.Bounds.Y + 7), 26, ($e.Bounds.Height - 14))
		$bb = New-Object System.Drawing.SolidBrush($c.Accent)
		$g.FillRectangle($bb, $badge); $bb.Dispose()
		[System.Windows.Forms.TextRenderer]::DrawText($g, [string]$n, $List.Font, $badge, [System.Drawing.Color]::White,
			[System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter)
	}
}

function Set-sobServerOutputColor {
	$box = $script:sobUi.DryRun
	$box.ForeColor = $script:sobColors.Text
	$box.SelectAll(); $box.SelectionColor = $script:sobColors.Text
	foreach ($m in [regex]::Matches($box.Text, '(?m)^--[^\n]*')) { $box.Select($m.Index, $m.Length); $box.SelectionColor = $script:sobColors.SynComment }
	foreach ($m in [regex]::Matches($box.Text, '(?m)^(BACKUP|RESTORE|EXECUTE|DELETE|xp_)[^\n]*', 'IgnoreCase')) { $box.Select($m.Index, $m.Length); $box.SelectionColor = $script:sobColors.SynKeyword }
	foreach ($m in [regex]::Matches($box.Text, '(?m)^Msg [^\n]*')) { $box.Select($m.Index, $m.Length); $box.SelectionColor = $script:sobColors.Critical }
	$box.Select(0, 0)
}

function Show-sobHelp([string]$Name) {
	$f = $script:sobUi.Fields[$Name]
	if (-not $f) { return }
	$d = $f.Def
	$std = if ($null -ne $d.Default) { $d.Default } else { 'NULL' }
	$typ = switch ($d.Type) { 'YN' { 'Y/N' } 'Int' { 'int' } 'Date' { 'datetime' } default { 'nvarchar' } }
	$script:sobUi.Help.Text = "@$($d.Name)  ($typ, default: $std)`r`n$($d.Help)"
}

function Select-sobField([string]$Name) {
	$ui = $script:sobUi
	$f = $ui.Fields[$Name]
	if (-not $f) { return }
	$ui.Nav.SelectedItem = $f.Def.Group
	[void]$f.Control.Focus()
	Show-sobHelp $Name
}

function Set-sobStatus([string]$Text, [switch]$IsError) {
	# Aktionsmeldungen (Vorlage, Laden, Speichern, Kopieren) - die Verbindungszeile bleibt stehen
	$script:sobUi.Message.Text = $Text
	$script:sobUi.Message.ForeColor = if ($IsError) { $script:sobColors.Critical } else { $script:sobColors.Ok }
}

function Set-sobFillLabel($Label) {
	<# Meldungszeile am Ende einer FlowLayoutPanel-Zeile: nimmt die Restbreite ein, kuerzt mit "..." und zeigt den vollen Text als Tooltip. #>
	$Label.AutoSize = $false
	$Label.AutoEllipsis = $true
	$Label.Height = $Label.Font.Height + 4
	$Label.Add_TextChanged({ $script:sobUi.Tip.SetToolTip($this, $this.Text) })
	$Label.Parent.Add_Layout({
			foreach ($l in @($this.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.AutoEllipsis })) {
				$w = [math]::Max(40, $this.ClientSize.Width - $l.Left - $l.Margin.Right - 2)
				if ($l.Width -ne $w) { $l.Width = $w }
			}
		})
}

function Set-sobConnStatus([string]$Text, [switch]$IsError) {
	$script:sobUi.Status.Text = $Text
	$script:sobUi.Status.ForeColor = if ($IsError) { $script:sobColors.Critical } else { $script:sobColors.Ok }
}

# ===========================================================================================
# Verbindung
# ===========================================================================================
function Get-sobConnectionString {
	$ui = $script:sobUi
	$server = $ui.Server.Text.Trim()
	if (-not $server) { throw 'Please enter a server.' }
	$cred = $null
	if ($ui.Auth.SelectedIndex -eq 1) {
		if (-not $ui.Login.Text) { throw 'Please enter a login.' }
		$sec = New-Object System.Security.SecureString
		foreach ($ch in $ui.Password.Text.ToCharArray()) { $sec.AppendChar($ch) }
		$cred = New-Object System.Management.Automation.PSCredential($ui.Login.Text, $sec)
	}
	New-sobConnectionString -SqlInstance $server -SqlCredential $cred -TrustServerCertificate $ui.Trust.Checked
}

function Connect-sobServer {
	$ui = $script:sobUi
	$ui.Form.Cursor = 'WaitCursor'
	try {
		$cs = Get-sobConnectionString
		$procDb = if ($ui.ProcDb.Text.Trim()) { $ui.ProcDb.Text.Trim() } else { 'master' }
		$info = Get-sobServerInfo -ConnectionString $cs -ProcedureDatabase $procDb -ProcedureSchema $ui.ProcSchema.Text.Trim()
		$ui.Conn = $cs
		$ui.Info = $info
		foreach ($pair in @(@('ServerCertificate', $info.Certificates), @('ServerAsymmetricKey', $info.AsymmetricKeys), @('Credential', $info.Credentials))) {
			$c = $ui.Fields[$pair[0]].Control
			$keep = $c.Text
			$c.Items.Clear()
			foreach ($n in $pair[1]) { [void]$c.Items.Add($n) }
			$c.Text = $keep
		}
		$ola = if ($info.OlaVersion) { "Ola $($info.OlaVersion)" } else { "DatabaseBackup NOT found in [$procDb]" }
		$log = if ($info.OlaVersion -and -not $info.CommandLog) { ', without dbo.CommandLog' } else { '' }
		Set-sobConnStatus ("{0} - SQL {1} {2} - {3}{4}" -f $info.Server, $info.Version, $info.Edition, $ola, $log) -IsError:(-not $info.OlaVersion)
		if ($info.OlaVersion -and $info.OlaVersion.Substring(0, 10) -lt $script:sobOlaVersion) {
			$ui.Status.Text += " (older than $script:sobOlaVersion - newer parameters may be unknown)"
			$ui.Status.ForeColor = $script:sobColors.Warning
		}
		$auth = if ($ui.Auth.SelectedIndex -eq 1) { 'SQL' } else { 'Windows' }
		Save-sobConfig -Server $ui.Server.Text.Trim() -Auth $auth -Login $ui.Login.Text
		Update-sobOutput
	} catch {
		$ui.Conn = $null; $ui.Info = $null
		$ex = $_.Exception; while ($ex.InnerException) { $ex = $ex.InnerException }
		Set-sobConnStatus "Connection failed: $($ex.Message)" -IsError
	} finally { $ui.Form.Cursor = 'Default' }
}

# ===========================================================================================
# Dialoge
# ===========================================================================================
function Show-sobDatabasePicker([string]$Name) {
	$ui = $script:sobUi
	$isAg = $Name -eq 'AvailabilityGroups'
	$keywords = if ($isAg) { @('ALL_AVAILABILITY_GROUPS') } else { @('SYSTEM_DATABASES', 'USER_DATABASES', 'ALL_DATABASES', 'AVAILABILITY_GROUP_DATABASES') }
	$objects = if (-not $ui.Info) { @() } elseif ($isAg) { @($ui.Info.AvailabilityGroups) } else { @($ui.Info.Databases) }

	# aktuellen Wert zerlegen
	$items = @((Get-sobFieldValue $ui.Fields[$Name]).Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
	$selKw = @($items | Where-Object { $_ -in $keywords })
	$selInc = @($items | Where-Object { $_ -notin $keywords -and -not $_.StartsWith('-') -and $_ -in $objects })
	$selExc = @($items | Where-Object { $_.StartsWith('-') -and $_.Substring(1) -in $objects } | ForEach-Object { $_.Substring(1) })
	$other = @($items | Where-Object { $_ -notin $selKw -and $_ -notin $selInc -and -not ($_.StartsWith('-') -and $_.Substring(1) -in $selExc) })

	$dlg = New-Object System.Windows.Forms.Form
	$dlg.Text = if ($isAg) { 'Select availability groups' } else { 'Select databases' }
	$dlg.Size = New-Object System.Drawing.Size(720, 560)
	$dlg.StartPosition = 'CenterParent'
	$dlg.Font = $ui.Form.Font
	$dlg.MinimizeBox = $false; $dlg.MaximizeBox = $false

	$t = New-Object System.Windows.Forms.TableLayoutPanel
	$t.Dock = 'Fill'; $t.ColumnCount = 2; $t.RowCount = 6; $t.Padding = New-Object System.Windows.Forms.Padding(8)
	[void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
	[void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
	foreach ($rs in @(@('AutoSize', 0), @('AutoSize', 0), @('AutoSize', 0), @('Percent', 100), @('AutoSize', 0), @('Absolute', 40))) {
		[void]$t.RowStyles.Add((New-Object System.Windows.Forms.RowStyle($rs[0], $rs[1])))
	}
	$fk = New-Object System.Windows.Forms.FlowLayoutPanel; $fk.AutoSize = $true; $fk.Dock = 'Fill'
	$kwBoxes = @()
	foreach ($k in $keywords) {
		$cb = New-Object System.Windows.Forms.CheckBox; $cb.Text = $k; $cb.AutoSize = $true; $cb.Checked = $k -in $selKw
		$kwBoxes += $cb; $fk.Controls.Add($cb)
	}
	$t.Controls.Add((New-sobLabel 'Keywords:'), 0, 0); $t.SetColumnSpan($t.GetControlFromPosition(0, 0), 2)
	$t.Controls.Add($fk, 0, 1); $t.SetColumnSpan($fk, 2)
	$hint = if ($ui.Info) { '' } else { ' (connect to a server to fill the list)' }
	$t.Controls.Add((New-sobLabel "Include:$hint"), 0, 2)
	$t.Controls.Add((New-sobLabel 'Exclude (-name):'), 1, 2)
	$inc = New-Object System.Windows.Forms.CheckedListBox; $inc.Dock = 'Fill'; $inc.CheckOnClick = $true
	$exc = New-Object System.Windows.Forms.CheckedListBox; $exc.Dock = 'Fill'; $exc.CheckOnClick = $true
	foreach ($o in $objects) {
		[void]$inc.Items.Add($o, ($o -in $selInc))
		[void]$exc.Items.Add($o, ($o -in $selExc))
	}
	$t.Controls.Add($inc, 0, 3); $t.Controls.Add($exc, 1, 3)
	$fo = New-Object System.Windows.Forms.FlowLayoutPanel; $fo.AutoSize = $true; $fo.Dock = 'Fill'; $fo.WrapContents = $false
	$txt = New-Object System.Windows.Forms.TextBox; $txt.Width = 440; $txt.Text = ($other -join ', ')
	$fo.Controls.AddRange(@((New-sobLabel 'More patterns (%, -pattern):'), $txt))
	$t.Controls.Add($fo, 0, 4); $t.SetColumnSpan($fo, 2)
	$fb = New-Object System.Windows.Forms.FlowLayoutPanel; $fb.Dock = 'Fill'; $fb.FlowDirection = 'RightToLeft'
	$ok = New-sobButton 'Apply' 100; $ok.DialogResult = 'OK'
	$cancel = New-sobButton 'Cancel' 90; $cancel.DialogResult = 'Cancel'
	$fb.Controls.AddRange(@($cancel, $ok))
	$t.Controls.Add($fb, 0, 5); $t.SetColumnSpan($fb, 2)
	$dlg.Controls.Add($t)
	$dlg.AcceptButton = $ok; $dlg.CancelButton = $cancel
	Set-sobTheme $dlg

	if ($dlg.ShowDialog($ui.Form) -eq 'OK') {
		$parts = @()
		$parts += @($kwBoxes | Where-Object Checked | ForEach-Object { $_.Text })
		$parts += @($inc.CheckedItems | ForEach-Object { [string]$_ })
		$parts += @($txt.Text.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
		$parts += @($exc.CheckedItems | ForEach-Object { '-' + [string]$_ })
		Set-sobFieldValue $ui.Fields[$Name] (($parts | Select-Object -Unique) -join ', ')
	}
	$dlg.Dispose()
}

function Show-sobFolderPicker([string]$Name) {
	$ui = $script:sobUi
	$fbd = New-Object System.Windows.Forms.FolderBrowserDialog
	$fbd.Description = "Directory for @$Name (the path must be valid for the SQL Server service account). Separate several directories with commas."
	$cur = (Get-sobFieldValue $ui.Fields[$Name]).Split(',')[0].Trim()
	if ($cur -and (Test-Path -LiteralPath $cur -ErrorAction SilentlyContinue)) { $fbd.SelectedPath = $cur }
	if ($fbd.ShowDialog($ui.Form) -eq 'OK') {
		$existing = (Get-sobFieldValue $ui.Fields[$Name]).Trim()
		$new = $fbd.SelectedPath
		if ($existing -and [System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) { $new = "$existing, $new" }
		Set-sobFieldValue $ui.Fields[$Name] $new
	}
	$fbd.Dispose()
}

function Show-sobTokenMenu($Button) {
	$ui = $script:sobUi
	$name = $Button.Tag
	$field = $ui.Fields[$name]
	$menu = New-Object System.Windows.Forms.ContextMenuStrip
	$std = $menu.Items.Add('Insert Ola default for editing')
	$std.Tag = $name
	$std.Add_Click({ $f = $script:sobUi.Fields[$this.Tag]; Set-sobFieldValue $f $f.Def.Default; [void]$f.Control.Focus() })
	[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
	$isFile = $name -like '*FileName'
	foreach ($tk in $script:sobTokens) {
		if (-not $isFile -and $tk -in '{FileNumber}', '{NumberOfFiles}', '{FileExtension}') { continue }
		$it = $menu.Items.Add($tk)
		$it.Tag = $name
		$it.Add_Click({
				$c = $script:sobUi.Fields[$this.Tag].Control
				$pos = $c.SelectionStart
				$c.Text = $c.Text.Insert($pos, $this.Text)
				$c.SelectionStart = $pos + $this.Text.Length
				[void]$c.Focus()
			})
	}
	Set-sobDarkMenu $menu
	$menu.Show($Button, (New-Object System.Drawing.Point(0, $Button.Height)))
}

# ===========================================================================================
# Speichern / Laden / Ausfuehren
# ===========================================================================================
function Export-sobSettings {
	$ui = $script:sobUi
	$sfd = New-Object System.Windows.Forms.SaveFileDialog
	$sfd.Filter = 'sqmOlaBackupBuilder settings (*.json)|*.json'
	$sfd.FileName = 'OlaBackup.json'
	if ($sfd.ShowDialog($ui.Form) -ne 'OK') { return }
	$vals = Get-sobValues
	$dropped = $vals.ContainsKey('EncryptionKey')
	[void]$vals.Remove('EncryptionKey')
	$a = Get-sobCommandArgs
	[void]$a.Remove('SqlInstance')
	[pscustomobject]@{
		Tool       = 'sqmOlaBackupBuilder'
		Version    = $script:sobModuleVersion
		OlaVersion = $script:sobOlaVersion
		Parameters = $vals
		Format     = Get-sobFormat
		Job        = $a
	} | ConvertTo-Json -Depth 4 | Set-Content -Path $sfd.FileName -Encoding UTF8
	Set-sobStatus ("Saved: {0}{1}" -f $sfd.FileName, $(if ($dropped) { ' (EncryptionKey deliberately not saved)' } else { '' }))
}

function Import-sobSettings {
	$ui = $script:sobUi
	$ofd = New-Object System.Windows.Forms.OpenFileDialog
	$ofd.Filter = 'sqmOlaBackupBuilder settings (*.json)|*.json'
	if ($ofd.ShowDialog($ui.Form) -ne 'OK') { return }
	try {
		$j = Get-Content $ofd.FileName -Raw -Encoding UTF8 | ConvertFrom-Json
		$h = @{}
		foreach ($p in $j.Parameters.PSObject.Properties) { $h[$p.Name] = [string]$p.Value }
		if ($j.Format -and $ui.Formats.Contains([string]$j.Format)) { $ui.Formats[[string]$j.Format].Checked = $true }
		if ($j.Job) {
			if ($j.Job.JobName) { $ui.JobName.Text = $j.Job.JobName }
			if ($j.Job.JobCategory) { $ui.JobCategory.Text = $j.Job.JobCategory }
			if ($j.Job.JobOwner) { $ui.JobOwner.Text = $j.Job.JobOwner }
			$ui.JobOutput.Checked = [bool]$j.Job.JobOutputFile
			$ui.Schedule.SelectedIndex = [math]::Max(0, [array]::IndexOf(@('None', 'Daily', 'Weekly', 'Interval'), [string]$j.Job.ScheduleType))
			if ($j.Job.ScheduleTime) { $ui.Time.Text = [string]$j.Job.ScheduleTime }
			if ($j.Job.IntervalMinutes) { $ui.Interval.Value = [int]$j.Job.IntervalMinutes }
			if ($j.Job.ScheduleWeekDays) { foreach ($k in $ui.Days.Keys) { $ui.Days[$k].Checked = $k -in @($j.Job.ScheduleWeekDays) } }
			if ($j.Job.ProcedureDatabase) { $ui.ProcDb.Text = $j.Job.ProcedureDatabase }
			if ($j.Job.ProcedureSchema) { $ui.ProcSchema.Text = $j.Job.ProcedureSchema }
		}
		Set-sobValues $h
		Set-sobStatus "Loaded: $($ofd.FileName)"
	} catch { Set-sobStatus "Loading failed: $($_.Exception.Message)" -IsError }
}

function Save-sobCommandFile {
	$ui = $script:sobUi
	$sfd = New-Object System.Windows.Forms.SaveFileDialog
	$fmt = Get-sobFormat
	$sfd.Filter = switch ($fmt) { 'PowerShell' { 'PowerShell (*.ps1)|*.ps1' } 'Sqlcmd' { 'Batch (*.cmd)|*.cmd|Text (*.txt)|*.txt' } default { 'T-SQL (*.sql)|*.sql' } }
	$sfd.FileName = switch ($fmt) { 'PowerShell' { 'OlaBackup.ps1' } 'Sqlcmd' { 'OlaBackup.cmd' } 'AgentJob' { 'OlaBackup-Job.sql' } default { 'OlaBackup.sql' } }
	if ($sfd.ShowDialog($ui.Form) -ne 'OK') { return }
	# UTF-8 mit BOM: SSMS und PowerShell 5.1 erkennen Umlaute dann zuverlaessig
	[System.IO.File]::WriteAllText($sfd.FileName, $ui.Output.Text, (New-Object System.Text.UTF8Encoding($true)))
	Set-sobStatus "Saved: $($sfd.FileName)"
}

function Invoke-sobGuiDryRun {
	$ui = $script:sobUi
	if (-not $ui.Conn) { Connect-sobServer; if (-not $ui.Conn) { return } }
	$vals = Get-sobValues
	$vals['Execute'] = 'N'
	$a = Get-sobCommandArgs
	$ui.Form.Cursor = 'WaitCursor'
	try {
		$cmd = New-sqmOlaBackupCommand -Parameter $vals -Format TSql -ProcedureDatabase $a.ProcedureDatabase -ProcedureSchema $a.ProcedureSchema
		$r = Invoke-sobSqlBatch -ConnectionString $ui.Conn -Command $cmd
		$head = if ($r.Success) { "-- Dry run OK on $($ui.Info.Server): Ola accepted all parameters. Nothing was backed up." } else { "-- Dry run on $($ui.Info.Server): Ola reported errors." }
		$ui.DryRun.Text = $head + "`r`n`r`n" + ($r.Messages -join "`r`n")
		Set-sobServerOutputColor
		Show-sobOutTab 1
	} catch {
		$ui.DryRun.Text = "-- Dry run not possible: $($_.Exception.Message)"
		Set-sobServerOutputColor
		Show-sobOutTab 1
	} finally { $ui.Form.Cursor = 'Default' }
}

function Invoke-sobGuiCreateJob {
	$ui = $script:sobUi
	if (-not $ui.Conn) { Connect-sobServer; if (-not $ui.Conn) { return } }
	$errs = @(Test-sqmOlaBackupParameter -Parameter (Get-sobValues) | Where-Object Severity -eq 'Error')
	if ($errs.Count) {
		[void][System.Windows.Forms.MessageBox]::Show($ui.Form, "The parameters contain $($errs.Count) error(s) - please fix them first.", 'Create job', 'OK', 'Warning')
		return
	}
	$jobSql = $ui.Output.Text
	$jobName = if ($jobSql -match "DECLARE @JobName sysname = N'((?:[^']|'')*)'") { $Matches[1].Replace("''", "'") } else { '?' }
	$q = "Create job '$jobName' on $($ui.Info.Server)?`r`n`r`nAn existing job with the same name is NOT overwritten."
	if ([System.Windows.Forms.MessageBox]::Show($ui.Form, $q, 'Create job', 'YesNo', 'Question') -ne 'Yes') { return }
	$ui.Form.Cursor = 'WaitCursor'
	try {
		$all = New-Object System.Collections.Generic.List[string]
		$ok = $true
		foreach ($batch in [regex]::Split($jobSql, '(?im)^\s*GO\s*$')) {
			if (-not $batch.Trim()) { continue }
			$r = Invoke-sobSqlBatch -ConnectionString $ui.Conn -Command $batch
			foreach ($m in $r.Messages) { $all.Add($m) }
			if (-not $r.Success) { $ok = $false; break }
		}
		$ui.DryRun.Text = $(if ($ok) { "-- Job '$jobName' created on $($ui.Info.Server)." } else { '-- Job creation failed:' }) + "`r`n`r`n" + ($all -join "`r`n")
		Set-sobServerOutputColor
		Show-sobOutTab 1
	} finally { $ui.Form.Cursor = 'Default' }
}
