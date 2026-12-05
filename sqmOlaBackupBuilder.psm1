<#
	===========================================================================
	 Module Name: sqmOlaBackupBuilder
	===========================================================================
#>

$script:sobModuleVersion = '0.1.2.0'
# Letzte Verbindungsangaben der GUI (ohne Passwort)
$script:sobConfigPath    = Join-Path $env:APPDATA 'sqmOlaBackupBuilder\config.json'
# Zustand der (einen) offenen GUI-Instanz - Event-Handler laufen im Modul-Kontext
$script:sobUi            = $null

# Farbpalette (Private\sobTheme.ps1) braucht die Typen schon beim Laden
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$PublicPath  = Join-Path $PSScriptRoot 'Public'
$PrivatePath = Join-Path $PSScriptRoot 'Private'

Get-ChildItem -Path $PrivatePath -Filter *.ps1 -ErrorAction SilentlyContinue | ForEach-Object { . $_.FullName }
Get-ChildItem -Path $PublicPath -Filter *.ps1 -ErrorAction SilentlyContinue | ForEach-Object { . $_.FullName }

# Export wird ausschliesslich durch FunctionsToExport in sqmOlaBackupBuilder.psd1 gesteuert.
