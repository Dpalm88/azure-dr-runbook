<#
.SYNOPSIS
    Simulates a restore by triggering disk restore from a recovery point
    to an alternate staging VM. Does NOT overwrite the source VM.

.DESCRIPTION
    Performs a "restore disks" operation from the latest recovery point
    to a separate staging VM or as unattached managed disks. This is the
    safe way to test recoverability without touching the production VM.

    After running, you can:
      1. Attach the restored disk to a test VM and boot it
      2. Verify data integrity on the restored disk
      3. Document the result in docs/test-log.md

    This script logs results to the storage account for audit purposes.

.PARAMETER ResourceGroupName
    Resource group containing all DR lab resources.

.PARAMETER VaultName
    Name of the Recovery Services Vault.

.PARAMETER VMName
    Name of the source VM whose backup will be restored.

.PARAMETER StorageAccountName
    Storage account where restore staging disks will be placed.

.PARAMETER TargetResourceGroup
    Resource group to restore disks into. Defaults to the same RG.

.EXAMPLE
    .\Restore-Test.ps1 `
        -ResourceGroupName "rg-dr-lab" `
        -VaultName "rsv-dr-lab" `
        -VMName "vm-dr-fileserver" `
        -StorageAccountName "stdrlab001"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ResourceGroupName,

    [Parameter(Mandatory)]
    [string]$VaultName,

    [Parameter(Mandatory)]
    [string]$VMName,

    [Parameter(Mandatory)]
    [string]$StorageAccountName,

    [string]$TargetResourceGroup = $ResourceGroupName
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $color = switch ($Level) {
        "PASS"  { "Green" }
        "WARN"  { "Yellow" }
        "ERROR" { "Red" }
        default { "White" }
    }
    Write-Host "[$timestamp] [$Level] $Message" -ForegroundColor $color
}

$testRunId = "restore-test-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Write-Log "=== DR Restore Test: $testRunId ==="

# ── Authenticate check ────────────────────────────────────────────────────────
$context = Get-AzContext
if (-not $context) {
    Write-Log "No Azure context. Run Connect-AzAccount first." "ERROR"
    exit 1
}
Write-Log "Authenticated: $($context.Account)"

# ── Get vault and backup item ─────────────────────────────────────────────────
Write-Log "Locating vault: $VaultName"
$vault = Get-AzRecoveryServicesVault -ResourceGroupName $ResourceGroupName -Name $VaultName
Set-AzRecoveryServicesVaultContext -Vault $vault

$container = Get-AzRecoveryServicesBackupContainer `
    -ContainerType AzureVM `
    -FriendlyName $VMName `
    -VaultId $vault.ID

$backupItem = Get-AzRecoveryServicesBackupItem `
    -Container $container `
    -WorkloadType AzureVM `
    -VaultId $vault.ID

# ── Get latest recovery point ─────────────────────────────────────────────────
Write-Log "Getting latest recovery point..."
$recoveryPoint = Get-AzRecoveryServicesBackupRecoveryPoint `
    -Item $backupItem `
    -VaultId $vault.ID `
    | Sort-Object -Property RecoveryPointTime -Descending `
    | Select-Object -First 1

Write-Log "Using recovery point: $($recoveryPoint.RecoveryPointTime) ($($recoveryPoint.RecoveryPointType))"

# ── Restore disks to storage account ─────────────────────────────────────────
Write-Log "Initiating restore-disks job (no VM overwrite — disks only)..."
Write-Log "Target storage account: $StorageAccountName"

$storageAccount = Get-AzStorageAccount `
    -ResourceGroupName $ResourceGroupName `
    -Name $StorageAccountName

$restoreJob = Restore-AzRecoveryServicesBackupItem `
    -RecoveryPoint $recoveryPoint `
    -StorageAccountName $StorageAccountName `
    -StorageAccountResourceGroupName $ResourceGroupName `
    -TargetResourceGroupName $TargetResourceGroup `
    -VaultId $vault.ID

Write-Log "Restore job submitted."
Write-Log "  Job ID   : $($restoreJob.JobId)"
Write-Log "  Status   : $($restoreJob.Status)"
Write-Log ""
Write-Log "The restore operation will place unattached managed disks in: $TargetResourceGroup"
Write-Log "Next steps:"
Write-Log "  1. Wait for job to complete (monitor in portal > $VaultName > Backup Jobs)"
Write-Log "  2. Locate restored disk in resource group: $TargetResourceGroup"
Write-Log "  3. Attach to a test VM and verify data integrity"
Write-Log "  4. Record results in docs/test-log.md"
Write-Log "  5. Delete test disks after validation to avoid ongoing storage charges"
Write-Log ""

# ── Write summary to log ──────────────────────────────────────────────────────
$logEntry = @{
    TestRunId         = $testRunId
    Timestamp         = (Get-Date -Format "o")
    SourceVM          = $VMName
    VaultName         = $VaultName
    RecoveryPointTime = $recoveryPoint.RecoveryPointTime.ToString("o")
    RecoveryPointType = $recoveryPoint.RecoveryPointType
    JobId             = $restoreJob.JobId
    JobStatus         = $restoreJob.Status
    TargetRG          = $TargetResourceGroup
    StorageAccount    = $StorageAccountName
}

$logJson = $logEntry | ConvertTo-Json
$tempFile = [System.IO.Path]::GetTempFileName()
Set-Content -Path $tempFile -Value $logJson

$storageCtx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount
Set-AzStorageBlobContent `
    -Context $storageCtx `
    -Container "backup-reports" `
    -File $tempFile `
    -Blob "restore-tests/$testRunId.json" `
    -Force | Out-Null

Remove-Item $tempFile
Write-Log "Test run log uploaded to: backup-reports/restore-tests/$testRunId.json" "PASS"
