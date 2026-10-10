function Show-sqmOlaBackupGui {
	<#
	.SYNOPSIS
		Startet die WinForms-Oberflaeche zum Zusammenklicken von Ola Hallengrens DatabaseBackup.
	.DESCRIPTION
		Alle Parameter von dbo.DatabaseBackup (Ola-Version 2026-06-29) auf Reitern, mit Hilfe zu jedem
		Feld, Vorlagen, Live-Pruefung gegen Olas Regeln und sofortiger Ausgabe als T-SQL, sqlcmd,
		PowerShell oder kompletter SQL-Agent-Job. Optional mit Server verbinden: Datenbankliste,
		Zertifikate, Credentials, Trockenlauf mit @Execute = 'N' und Job-Anlage.
	.PARAMETER PassThru
		Formular nur aufbauen, nicht-modal anzeigen und zurueckgeben (fuer automatisierte Tests).
	.EXAMPLE
		Show-sqmOlaBackupGui
	.EXAMPLE
		Show-sqmOlaBackupGui -SqlInstance DEV01 -SqlCredential (Get-Credential DEV)
	#>
	[CmdletBinding()]
	param(
		[string]$SqlInstance,
		[System.Management.Automation.PSCredential]$SqlCredential,
		[switch]$PassThru
	)
	Add-Type -AssemblyName System.Windows.Forms
	Add-Type -AssemblyName System.Drawing
	[System.Windows.Forms.Application]::EnableVisualStyles()

	$form = New-sobMainForm
	$ui = $script:sobUi

	$cfg = Read-sobConfig
	foreach ($s in @($cfg.Servers)) { if ($s) { [void]$ui.Server.Items.Add($s) } }
	$ui.Server.Text = if ($SqlInstance) { $SqlInstance } elseif ($cfg.Servers) { @($cfg.Servers)[0] } else { '' }
	if ($SqlCredential) {
		$ui.Auth.SelectedIndex = 1
		$ui.Login.Text = $SqlCredential.UserName
		$ui.Password.Text = $SqlCredential.GetNetworkCredential().Password
	} elseif ($cfg.Auth -eq 'SQL') {
		$ui.Auth.SelectedIndex = 1
		$ui.Login.Text = $cfg.Login
	} else {
		$ui.Auth.SelectedIndex = 0
	}
	Update-sobOutput

	if ($PassThru) {
		$form.Show()
		[System.Windows.Forms.Application]::DoEvents()
		if ($SqlInstance) { Connect-sobServer }
		return $form
	}
	if ($SqlInstance) { $form.Add_Shown({ Connect-sobServer }) }
	[void]$form.ShowDialog()
	$form.Dispose()
	$script:sobUi = $null
}
