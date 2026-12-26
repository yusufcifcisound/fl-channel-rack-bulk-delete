$ErrorActionPreference = "Stop"

$StartupDir = [Environment]::GetFolderPath("Startup")
$ShortcutPath = Join-Path $StartupDir "FL Channel Rack Bulk Delete.lnk"
$TargetVbs = Join-Path $PSScriptRoot "start.vbs"

$WshShell = New-Object -ComObject WScript.Shell
$Shortcut = $WshShell.CreateShortcut($ShortcutPath)
$Shortcut.TargetPath = "wscript.exe"
$Shortcut.Arguments = "`"$TargetVbs`""
$Shortcut.WorkingDirectory = $PSScriptRoot
$Shortcut.Description = "FL Studio Channel Rack Bulk Delete"
$Shortcut.Save()

Write-Host "Added to Windows Startup:" -ForegroundColor Green
Write-Host "  $ShortcutPath"
