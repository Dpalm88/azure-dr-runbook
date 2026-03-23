<#
.SYNOPSIS
    Generates a compliance-style backup status report for all protected VMs.

.DESCRIPTION
    Queries the Recovery Services Vault for all protected VM backup items,
    checks the status and age of the latest recovery point for each,
    evaluates against RTO/RPO targets, and outputs a formatted report.

    Saves the report as JSON to the storage account for audit trail purposes.
    Exit codes are designed for use in monitoring or alerting pipelines.

.PARAMETER ResourceGroupName
    Resource group containing the vault and storage account.

.PARAMETER VaultName
    Name of the Recovery Services Vault.

.PARAMETER StorageAccountName
    Storage account where the report will be saved.

.PARAMETER MaxAgeHours
    RPO threshold in hours. Items with older recovery points are flagged. Default: 25.

.EXAMPLE
    .\Get-BackupReport.ps1 `
        -ResourceGroupName "rg-dr-lab" `
        -VaultName "rsv-dr-lab" `
        -StorageAccountName "stdrlab001"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ResourceGroupName,

    [Parameter(Mandatory)]
    [string]$VaultName,

    [Parameter(Mandatory)]
    [string]$StorageAccountName,

    [int]$MaxAgeHours = 25
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host "[$timestamp] [$Level] $Message"
}

# ── Authenticate check ────────────────────────────────────────────────────────
$context = Get-AzContext
if (-not $context) {
    Write-Log "No Azure context. Run Connect-AzAccount first." "ERROR"
    exit 1
}

# ── Get vault ─────────────────────────────────────────────────────────────────
Write-Log "Connecting to vault: $VaultName"
$vault = Get-AzRecoveryServicesVault -ResourceGroupName $ResourceGroupName -Name $VaultName
Set-AzRecoveryServicesVaultContext -Vault $vault

# ── Get all protected VMs ─────────────────────────────────────────────────────
Write-Log "Fetching all protected VM backup items..."
$backupItems = Get-AzRecoveryServicesBackupItem `
    -WorkloadType AzureVM `
    -VaultId $vault.ID

if (-not $backupItems) {
    Write-Log "No protected VMs found in vault." "WARN"
    exit 0
}

Write-Log "Found $($backupItems.Count) protected VM(s)."
Write-Log ""

$reportItems = @()
$hasFailures = $false

foreach ($item in $backupItems) {
    Write-Log "Checking: $($item.Name)"

    $recoveryPoints = Get-AzRecoveryServicesBackupRecoveryPoint `
        -Item $item `
        -VaultId $vault.ID `
        | Sort-Object -Property RecoveryPointTime -Descending

    if ($recoveryPoints) {
        $latest   = $recoveryPoints[0]
        $ageHours = [math]::Round(((Get-Date) - $latest.RecoveryPointTime).TotalHours, 1)
        $status   = if ($ageHours -le $MaxAgeHours) { "COMPLIANT" } else { "OVERDUE" }
        if ($status -eq "OVERDUE") { $hasFailures = $true }

        $entry = [PSCustomObject]@{
            VMName             = $item.Name
            ProtectionStatus   = $item.ProtectionStatus
            LastBackupStatus   = $item.LastBackupStatus
            LastBackupTime     = $item.LastBackupTime
            LatestRecoveryPoint = $latest.RecoveryPointTime
            RecoveryPointType  = $latest.RecoveryPointType
            AgeHours           = $ageHours
            TotalRecoveryPoints = $recoveryPoints.Count
            RPOStatus          = $status
            RPOThresholdHours  = $MaxAgeHours
        }
    } else {
        $hasFailures = $true
        $entry = [PSCustomObject]@{
            VMName             = $item.Name
            ProtectionStatus   = $item.ProtectionStatus
            LastBackupStatus   = $item.LastBackupStatus
            LastBackupTime     = $item.LastBackupTime
            LatestRecoveryPoint = $null
            RecoveryPointType  = $null
            AgeHours           = $null
            TotalRecoveryPoints = 0
            RPOStatus          = "NO_RECOVERY_POINTS"
            RPOThresholdHours  = $MaxAgeHours
        }
    }

    $reportItems += $entry

    $symbol = if ($entry.RPOStatus -eq "COMPLIANT") { "[PASS]" } else { "[FAIL]" }
    Write-Log "  $symbol $($entry.VMName) | Latest RP: $($entry.LatestRecoveryPoint) | Age: $($entry.AgeHours)h | Status: $($entry.RPOStatus)"
}

# ── Summary ───────────────────────────────────────────────────────────────────
Write-Log ""
Write-Log "=== REPORT SUMMARY ==="
Write-Log "  Report time    : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') UTC"
Write-Log "  Vault          : $VaultName"
Write-Log "  Total VMs      : $($reportItems.Count)"
Write-Log "  Compliant      : $(($reportItems | Where-Object RPOStatus -eq 'COMPLIANT').Count)"
Write-Log "  Non-compliant  : $(($reportItems | Where-Object RPOStatus -ne 'COMPLIANT').Count)"
Write-Log "  RPO threshold  : $MaxAgeHours hours"
Write-Log ""

# ── Save report to storage ────────────────────────────────────────────────────
$reportTimestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$reportBlob      = "compliance-reports/backup-report-$reportTimestamp.json"

$report = @{
    GeneratedAt      = (Get-Date -Format "o")
    Vault            = $VaultName
    ResourceGroup    = $ResourceGroupName
    RPOThresholdHours = $MaxAgeHours
    Items            = $reportItems
}

$tempFile = [System.IO.Path]::GetTempFileName()
$report | ConvertTo-Json -Depth 5 | Set-Content -Path $tempFile

$storageCtx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount
Set-AzStorageBlobContent `
    -Context $storageCtx `
    -Container "backup-reports" `
    -File $tempFile `
    -Blob $reportBlob `
    -Force | Out-Null

Remove-Item $tempFile
Write-Log "Report saved to: backup-reports/$reportBlob"

exit ($hasFailures ? 1 : 0)
