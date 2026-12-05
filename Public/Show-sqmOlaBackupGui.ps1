function Show-sqmOlaBackupGui {
	<#
	.SYNOPSIS
		Starts the WinForms GUI to build calls of Ola Hallengren's DatabaseBackup.
	.DESCRIPTION
		All parameters of dbo.DatabaseBackup (Ola version 2026-06-29) in categories, with help for every
		field, templates, live validation against Ola's rules and instant output as T-SQL, sqlcmd,
		PowerShell or a complete SQL Agent job. Optionally connect to a server: database list,
		certificates, credentials, dry run with @Execute = 'N' and job creation.
	.PARAMETER SqlInstance
		Server to connect to right after the start.
	.PARAMETER SqlCredential
		SQL login for the connection; without it Windows authentication is used.
	.PARAMETER PassThru
		Only build the form, show it modeless and return it (for automated tests).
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
