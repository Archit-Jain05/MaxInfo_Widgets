# Folder picker for the Pulse photo card (run hidden by Photo.ini's [Pick] with PowerShell 7, whose
# FolderBrowserDialog is the modern Explorer-style one). Prints the chosen folder; nothing if cancelled.
param([string]$Start)
Add-Type -AssemblyName System.Windows.Forms
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$Start = $Start.Trim('"')   # a drive root like "D:\" arrives with its closing quote escaped
# an invisible topmost owner, shown, so the dialog opens on top of whatever has focus
$owner = New-Object System.Windows.Forms.Form -Property @{
    TopMost = $true; ShowInTaskbar = $false; FormBorderStyle = 'None'; Opacity = 0; StartPosition = 'CenterScreen'; Size = '1,1' }
$owner.Show(); $owner.Activate()
$dialog = New-Object System.Windows.Forms.FolderBrowserDialog -Property @{
    Description = 'Folder for the photo card'; UseDescriptionForTitle = $true; InitialDirectory = $Start }
if ($dialog.ShowDialog($owner) -eq 'OK') { [Console]::Out.Write($dialog.SelectedPath) }
