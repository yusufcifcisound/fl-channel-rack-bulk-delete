$StartupDir = [Environment]::GetFolderPath("Startup")
$ShortcutPath = Join-Path $StartupDir "FL Channel Rack Bulk Delete.lnk"

if (Test-Path $ShortcutPath) {
    Remove-Item $ShortcutPath -Force
    Write-Host "Removed from Windows Startup: $ShortcutPath" -ForegroundColor Yellow
} else {
    Write-Host "Startup shortcut not found."
}
