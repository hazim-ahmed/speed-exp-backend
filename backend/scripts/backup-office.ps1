[CmdletBinding()]
param(
  [string]$BackupRoot = ".\backups",
  [string]$ContainerName = "speed-exp-postgres-office",
  [string]$DbName = "speed_exp_office",
  [string]$DbUser = "speed_exp_office_user",
  [string]$AttachmentsPath = ".\storage\attachments",
  [string]$AttachmentsVolume = ""
)

$ErrorActionPreference = "Stop"

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$resolvedRoot = if ([System.IO.Path]::IsPathRooted($BackupRoot)) {
  $BackupRoot
} else {
  Join-Path (Get-Location).Path $BackupRoot
}

$backupDir = Join-Path $resolvedRoot "backup_$timestamp"
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$dumpPath = Join-Path $backupDir "database.dump"
$tmpContainerDump = "/tmp/speed_exp_backup_$timestamp.dump"

Write-Host "[backup] Dumping PostgreSQL database '$DbName' from container '$ContainerName'..."
docker exec $ContainerName pg_dump -U $DbUser -d $DbName -Fc --no-owner --no-acl -f $tmpContainerDump
if ($LASTEXITCODE -ne 0) {
  throw "pg_dump failed with exit code $LASTEXITCODE"
}

try {
  docker cp "${ContainerName}:${tmpContainerDump}" $dumpPath
  if ($LASTEXITCODE -ne 0) {
    throw "docker cp of database dump failed with exit code $LASTEXITCODE"
  }
} finally {
  docker exec $ContainerName rm -f $tmpContainerDump | Out-Null
}

$attachmentsArchiveName = ""
$attachmentsArchivePath = ""

if (-not [string]::IsNullOrWhiteSpace($AttachmentsVolume)) {
  $attachmentsArchiveName = "attachments.tar.gz"
  $attachmentsArchivePath = Join-Path $backupDir $attachmentsArchiveName
  Write-Host "[backup] Archiving Docker volume '$AttachmentsVolume'..."
  docker run --rm -v "${AttachmentsVolume}:/src:ro" -v "${backupDir}:/out" alpine sh -c "tar -czf /out/$attachmentsArchiveName -C /src ."
  if ($LASTEXITCODE -ne 0) {
    throw "Failed to archive Docker volume '$AttachmentsVolume' (exit code $LASTEXITCODE)"
  }
} else {
  $resolvedAttachments = if ([System.IO.Path]::IsPathRooted($AttachmentsPath)) {
    $AttachmentsPath
  } else {
    Join-Path (Get-Location).Path $AttachmentsPath
  }

  if (-not (Test-Path -LiteralPath $resolvedAttachments)) {
    throw "Attachments directory not found: $resolvedAttachments"
  }

  $attachmentsArchiveName = "attachments.zip"
  $attachmentsArchivePath = Join-Path $backupDir $attachmentsArchiveName
  Write-Host "[backup] Archiving attachments directory '$resolvedAttachments'..."

  $items = Get-ChildItem -LiteralPath $resolvedAttachments -Force
  if ($items.Count -eq 0) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::Open($attachmentsArchivePath, [System.IO.Compression.ZipArchiveMode]::Create)
    $zip.Dispose()
  } else {
    $sourceGlob = Join-Path $resolvedAttachments "*"
    Compress-Archive -Path $sourceGlob -DestinationPath $attachmentsArchivePath -Force
  }
}

$manifestLines = @()
foreach ($fileName in @("database.dump", $attachmentsArchiveName)) {
  $fullPath = Join-Path $backupDir $fileName
  $hash = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
  $manifestLines += "$hash  $fileName"
}

$manifestPath = Join-Path $backupDir "manifest.sha256"
[System.IO.File]::WriteAllLines($manifestPath, $manifestLines, (New-Object System.Text.UTF8Encoding($false)))

$metadata = @{
  createdAtUtc = (Get-Date).ToUniversalTime().ToString("o")
  containerName = $ContainerName
  dbName = $DbName
  dbUser = $DbUser
  attachmentsArchive = $attachmentsArchiveName
  dumpBytes = (Get-Item -LiteralPath $dumpPath).Length
  attachmentsBytes = (Get-Item -LiteralPath $attachmentsArchivePath).Length
} | ConvertTo-Json -Depth 3

$metadataPath = Join-Path $backupDir "metadata.json"
[System.IO.File]::WriteAllText($metadataPath, $metadata, (New-Object System.Text.UTF8Encoding($false)))

Write-Host "[backup] Completed successfully: $backupDir"
Write-Output $backupDir
