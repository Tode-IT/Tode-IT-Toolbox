# Find and check permissions for a Public Folder (e.g., Global Calendar)
$FolderSearch = "*Global*"
$FolderPath   = "\Global Calendar"
$UserEmail    = "User@domain.com"

Write-Host "Searching for Public Folders matching $FolderSearch..." -ForegroundColor Cyan
Get-PublicFolder -Recurse | Where-Object { $_.Name -like $FolderSearch } | Select-Object Name, Identity, FolderClass

Write-Host "Fetching permissions for $FolderPath..." -ForegroundColor Cyan
Get-PublicFolderClientPermission -Identity $FolderPath | Select-Object User, AccessRights

Write-Host "Checking Public Folder mailbox assignment for $UserEmail..." -ForegroundColor Cyan
Get-Mailbox -Identity $UserEmail | Select-Object DisplayName, DefaultPublicFolderMailbox, EffectivePublicFolderMailbox
