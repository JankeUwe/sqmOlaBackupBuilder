<#
	===========================================================================
	 Module Manifest
	-------------------------------------------------------------------------
	 Module Name: sqmOlaBackupBuilder
	===========================================================================
#>

@{
	RootModule			   = 'sqmOlaBackupBuilder.psm1'
	ModuleVersion		   = '0.1.1.0'
	GUID				   = '73e75557-f1d6-473c-9baf-eb015de698e7'
	Author				   = 'Uwe Janke'
	CompanyName		       = 'dtcSoftware'
	Copyright			   = '(c) 2026 Uwe Janke. MIT License.'
	Description		       = 'WinForms GUI to click together Ola Hallengren DatabaseBackup calls with all parameters: per-field help, presets, live validation against the procedure rules, output as T-SQL, sqlcmd, PowerShell or a complete SQL Agent job, dry run with @Execute = N.'
	PowerShellVersion	   = '5.1'
	DotNetFrameworkVersion = '4.5'
	CLRVersion			   = '4.0'
	ProcessorArchitecture  = 'None'

	FunctionsToExport	   = @(
		'New-sqmOlaBackupCommand'
		'Test-sqmOlaBackupParameter'
		'Show-sqmOlaBackupGui'
	)
	CmdletsToExport	       = @()
	VariablesToExport	   = @()
	AliasesToExport	       = @()

	PrivateData		       = @{
		PSData = @{
			Tags	   = @('SQLServer', 'Backup', 'OlaHallengren', 'MaintenanceSolution', 'DatabaseBackup', 'WinForms')
			LicenseUri = 'https://github.com/JankeUwe/sqmOlaBackupBuilder/blob/main/LICENSE'
			ProjectUri = 'https://github.com/JankeUwe/sqmOlaBackupBuilder'
		}
	}
}
