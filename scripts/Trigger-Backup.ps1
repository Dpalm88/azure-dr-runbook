<#
.SYNOPSIS
    Triggers an ad-hoc Azure Backup job for the DR lab VM.

.DESCRIPTION
    Locates the backup container and item for the target VM within the
    Recovery Services Vault, then kicks off an on-demand backup job.
    Useful for testing the backup pipeline outside the scheduled window
    or before performing maintenance.

.PARAMETER ResourceGroupName
    Resource group containing the vault and VM.

.PARAMETER VaultName
    Name of the Recovery Services Vault.

.PARAMETER VMName
    Name of the VM to back up.

.PARAMETER RetentionDays
    Number of days to retain this specific recovery point. Default: 30.

.EXAMPLE
    .\Trigger-Backup.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -VMName "vm-dr-fileserver"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ResourceGroupName,

    [Parameter(Mandatory)]
    [string]$VaultName,

    [Parameter(Mandatory)]
    [string]$VMName,

    [int]$RetentionDays = 30
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host "[$timestamp] [$Level] $Message"
}

# ── Authenticate check ────────────────────────────────────────────────────────
Write-Log "Verifying Azure context..."
$context = Get-AzContext
if (-not $context) {
    Write-Log "No Azure context found. Run Connect-AzAccount first." "ERROR"
    exit 1
}
Write-Log "Authenticated as: $($context.Account) | Subscription: $($context.Subscription.Name)"

# ── Get vault ─────────────────────────────────────────────────────────────────
Write-Log "Locating Recovery Services Vault: $VaultName"
$vault = Get-AzRecoveryServicesVault -ResourceGroupName $ResourceGroupName -Name $VaultName
if (-not $vault) {
    Write-Log "Vault '$VaultName' not found in resource group '$ResourceGroupName'." "ERROR"
    exit 1
}
Set-AzRecoveryServicesVaultContext -Vault $vault

# ── Get backup container ──────────────────────────────────────────────────────
Write-Log "Looking up backup container for VM: $VMName"
$container = Get-AzRecoveryServicesBackupContainer `
    -ContainerType AzureVM `
    -FriendlyName $VMName `
    -VaultId $vault.ID

if (-not $container) {
    Write-Log "No backup container found for VM '$VMName'. Is the VM registered with the vault?" "ERROR"
    exit 1
}

# ── Get backup item ───────────────────────────────────────────────────────────
Write-Log "Getting backup item..."
$backupItem = Get-AzRecoveryServicesBackupItem `
    -Container $container `
    -WorkloadType AzureVM `
    -VaultId $vault.ID

# ── Trigger backup ────────────────────────────────────────────────────────────
Write-Log "Triggering ad-hoc backup. Retention: $RetentionDays days."
$expiryDate = (Get-Date).AddDays($RetentionDays)
$job = Backup-AzRecoveryServicesBackupItem `
    -Item $backupItem `
    -VaultId $vault.ID `
    -ExpiryDateTimeUTC $expiryDate

Write-Log "Backup job started."
Write-Log "  Job ID   : $($job.JobId)"
Write-Log "  Job State: $($job.Status)"
Write-Log ""
Write-Log "Monitor progress in the Azure portal under:"
Write-Log "  $VaultName > Backup Jobs"
Write-Log ""
Write-Log "Or run Validate-RecoveryPoint.ps1 after the job completes to verify the recovery point."
