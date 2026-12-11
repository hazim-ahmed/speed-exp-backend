[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$BackupDir,
  [string]$ContainerName = "speed-exp-postgres-office",
  [string]$TargetDbName = "speed_exp_office",
  [string]$DbUser = "speed_exp_office_user",
  [string]$TargetAttachmentsPath = ".\storage\attachments",
  [string]$TargetAttachmentsVolume = "",
  [bool]$VerifyChecksums = $true
)

$ErrorActionPreference = "Stop"

$resolvedBackupDir = (Resolve-Path -LiteralPath $BackupDir).Path
$dumpPath = Join-Path $resolvedBackupDir "database.dump"
$manifestPath = Join-Path $resolvedBackupDir "manifest.sha256"

if (-not (Test-Path -LiteralPath $dumpPath)) {
  throw "Database dump not found: $dumpPath"
}

if ($VerifyChecksums) {
  if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "SHA-256 manifest not found: $manifestPath"
  }
  Write-Host "[restore] Verifying SHA-256 checksums..."
  $lines = Get-Content -LiteralPath $manifestPath | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
  foreach ($line in $lines) {
    $parts = $line -split "\s+", 2
    if ($parts.Count -ne 2) {
      throw "Malformed manifest line: $line"
    }
    $expectedHash = $parts[0].Trim().ToLowerInvariant()
    $fileName = $parts[1].Trim()
    $filePath = Join-Path $resolvedBackupDir $fileName
    if (-not (Test-Path -LiteralPath $filePath)) {
      throw "Manifest file missing: $filePath"
    }
    $actualHash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $expectedHash) {
      throw "Checksum mismatch for $fileName (expected $expectedHash, got $actualHash)"
    }
  }
  Write-Host "[restore] All SHA-256 checksums verified."
}

$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$tmpContainerDump = "/tmp/speed_exp_restore_$stamp.dump"

Write-Host "[restore] Restoring database dump into '$TargetDbName' on container '$ContainerName'..."
docker cp $dumpPath "${ContainerName}:${tmpContainerDump}"
if ($LASTEXITCODE -ne 0) {
  throw "docker cp to container failed with exit code $LASTEXITCODE"
}

try {
  docker exec $ContainerName pg_restore -U $DbUser -d $TargetDbName --clean --if-exists --no-owner --no-acl $tmpContainerDump
  if ($LASTEXITCODE -ne 0) {
    throw "pg_restore failed with exit code $LASTEXITCODE"
  }
} finally {
  docker exec $ContainerName rm -f $tmpContainerDump | Out-Null
}

$zipArchive = Join-Path $resolvedBackupDir "attachments.zip"
$tarArchive = Join-Path $resolvedBackupDir "attachments.tar.gz"

if (-not [string]::IsNullOrWhiteSpace($TargetAttachmentsVolume)) {
  if (-not (Test-Path -LiteralPath $tarArchive)) {
    throw "Expected attachments.tar.gz for Docker volume restore: $tarArchive"
  }
  Write-Host "[restore] Restoring attachments into Docker volume '$TargetAttachmentsVolume'..."
  docker run --rm -v "${TargetAttachmentsVolume}:/dst" -v "${resolvedBackupDir}:/in:ro" alpine sh -c "rm -rf /dst/* && tar -xzf /in/attachments.tar.gz -C /dst"
  if ($LASTEXITCODE -ne 0) {
    throw "Failed to restore attachments Docker volume (exit code $LASTEXITCODE)"
  }
} else {
  $resolvedTargetAttachments = if ([System.IO.Path]::IsPathRooted($TargetAttachmentsPath)) {
    $TargetAttachmentsPath
  } else {
    Join-Path (Get-Location).Path $TargetAttachmentsPath
  }

  New-Item -ItemType Directory -Path $resolvedTargetAttachments -Force | Out-Null

  if (Test-Path -LiteralPath $zipArchive) {
    Write-Host "[restore] Extracting attachments.zip into '$resolvedTargetAttachments'..."
    Expand-Archive -LiteralPath $zipArchive -DestinationPath $resolvedTargetAttachments -Force
  } elseif (Test-Path -LiteralPath $tarArchive) {
    Write-Host "[restore] Extracting attachments.tar.gz into '$resolvedTargetAttachments'..."
    tar -xzf $tarArchive -C $resolvedTargetAttachments
    if ($LASTEXITCODE -ne 0) {
      throw "tar extraction failed with exit code $LASTEXITCODE"
    }
  } else {
    throw "No attachments archive (attachments.zip or attachments.tar.gz) found in $resolvedBackupDir"
  }
}

Write-Host "[restore] Restore completed successfully into DB '$TargetDbName'."
