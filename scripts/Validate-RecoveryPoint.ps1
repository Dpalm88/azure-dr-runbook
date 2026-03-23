<#
.SYNOPSIS
    Validates that a recent recovery point exists for the DR lab VM.

.DESCRIPTION
    Queries the Recovery Services Vault for the latest recovery point
    for the target VM and checks that it falls within the expected age
    threshold. Exits with a non-zero code if no recent recovery point
    is found — suitable for use in monitoring pipelines or CI checks.

.PARAMETER ResourceGroupName
    Resource group containing the vault.

.PARAMETER VaultName
    Name of the Recovery Services Vault.

.PARAMETER VMName
    Name of the VM to validate.

.PARAMETER MaxAgeHours
    Maximum acceptable age of the latest recovery point in hours. Default: 25
    (allows a small buffer beyond the 24-hour daily schedule).

.EXAMPLE
    .\Validate-RecoveryPoint.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -VMName "vm-dr-fileserver"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ResourceGroupName,

    [Parameter(Mandatory)]
    [string]$VaultName,

    [Parameter(Mandatory)]
    [string]$VMName,

    [int]$MaxAgeHours = 25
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

# ── Authenticate check ────────────────────────────────────────────────────────
$context = Get-AzContext
if (-not $context) {
    Write-Log "No Azure context. Run Connect-AzAccount first." "ERROR"
    exit 1
}
Write-Log "Authenticated: $($context.Account)"

# ── Get vault ─────────────────────────────────────────────────────────────────
Write-Log "Connecting to vault: $VaultName"
$vault = Get-AzRecoveryServicesVault -ResourceGroupName $ResourceGroupName -Name $VaultName
Set-AzRecoveryServicesVaultContext -Vault $vault

# ── Get backup item ───────────────────────────────────────────────────────────
$container = Get-AzRecoveryServicesBackupContainer `
    -ContainerType AzureVM `
    -FriendlyName $VMName `
    -VaultId $vault.ID

$backupItem = Get-AzRecoveryServicesBackupItem `
    -Container $container `
    -WorkloadType AzureVM `
    -VaultId $vault.ID

# ── Get recovery points ───────────────────────────────────────────────────────
Write-Log "Fetching recovery points for: $VMName"
$recoveryPoints = Get-AzRecoveryServicesBackupRecoveryPoint `
    -Item $backupItem `
    -VaultId $vault.ID `
    | Sort-Object -Property RecoveryPointTime -Descending

if (-not $recoveryPoints) {
    Write-Log "No recovery points found for '$VMName'." "ERROR"
    exit 2
}

$latest = $recoveryPoints[0]
$ageHours = [math]::Round(((Get-Date) - $latest.RecoveryPointTime).TotalHours, 1)

Write-Log "Recovery points found: $($recoveryPoints.Count)"
Write-Log "Latest recovery point:"
Write-Log "  Time      : $($latest.RecoveryPointTime)"
Write-Log "  Age       : $ageHours hours"
Write-Log "  Type      : $($latest.RecoveryPointType)"
Write-Log "  ID        : $($latest.RecoveryPointId)"

# ── Age check ─────────────────────────────────────────────────────────────────
if ($ageHours -le $MaxAgeHours) {
    Write-Log "Recovery point is within threshold ($MaxAgeHours hrs). VALIDATION PASSED." "PASS"
    exit 0
} else {
    Write-Log "Latest recovery point is $ageHours hours old — exceeds threshold of $MaxAgeHours hours." "ERROR"
    Write-Log "Check the vault for failed or missed backup jobs." "WARN"
    exit 3
}
