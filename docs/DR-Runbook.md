# DR Runbook — Azure VM Backup & Recovery

**System:** vm-dr-fileserver (Windows Server 2022)
**Vault:** rsv-dr-lab
**Owner:** IT Systems Administrator
**Last tested:** *(update after each test — see [test-log.md](test-log.md))*
**Review cadence:** Quarterly

---

## RTO / RPO Targets

| Metric | Target | Notes |
|--------|--------|-------|
| **RPO** (Recovery Point Objective) | 24 hours | Daily backup at 02:00 UTC |
| **RTO** (Recovery Time Objective) | 4 hours | Time to restore and verify a full VM |
| **Max backup age for compliance** | 25 hours | Allows 1-hour buffer beyond schedule |

---

## Backup Architecture

```
Windows Server VM (vm-dr-fileserver)
        │
        ▼
Recovery Services Vault (rsv-dr-lab)
  ├── Daily backup at 02:00 UTC
  ├── Daily retention: 30 days
  ├── Weekly retention: 4 weeks (Sunday)
  └── Monthly retention: 3 months (last Sunday)
        │
        ▼
Backup Reports (stdrlab001 / backup-reports/)
  ├── compliance-reports/
  └── restore-tests/
```

---

## Normal Operations

### Verify backup is current (run after any maintenance window)

```powershell
.\scripts\Validate-RecoveryPoint.ps1 `
    -ResourceGroupName "rg-dr-lab" `
    -VaultName "rsv-dr-lab" `
    -VMName "vm-dr-fileserver"
```

Exit 0 = healthy. Exit 3 = recovery point too old, investigate.

### Trigger manual backup before planned maintenance

```powershell
.\scripts\Trigger-Backup.ps1 `
    -ResourceGroupName "rg-dr-lab" `
    -VaultName "rsv-dr-lab" `
    -VMName "vm-dr-fileserver"
```

### Generate compliance report

```powershell
.\scripts\Get-BackupReport.ps1 `
    -ResourceGroupName "rg-dr-lab" `
    -VaultName "rsv-dr-lab" `
    -StorageAccountName "stdrlab001"
```

Report is saved to the storage account under `backup-reports/compliance-reports/`.

---

## Disaster Recovery Procedure

### Scenario: VM is unresponsive or data is corrupted

**Step 1 — Confirm the incident**

- Can you RDP to the VM? If not, check the Azure portal for VM health status.
- Is this a data loss scenario or an infrastructure failure?
- Is this a scheduled maintenance window or an unplanned outage?

**Step 2 — Notify stakeholders**

| Who | When |
|-----|------|
| IT Director | Immediately upon confirmed data loss or unplanned outage > 30 min |
| Affected department heads | Within 1 hour |
| All-staff | Only if system-wide impact; coordinated through IT Director |

**Step 3 — Identify the recovery point**

```powershell
# List available recovery points
Connect-AzAccount
$vault = Get-AzRecoveryServicesVault -ResourceGroupName "rg-dr-lab" -Name "rsv-dr-lab"
Set-AzRecoveryServicesVaultContext -Vault $vault

$container = Get-AzRecoveryServicesBackupContainer -ContainerType AzureVM -FriendlyName "vm-dr-fileserver" -VaultId $vault.ID
$item = Get-AzRecoveryServicesBackupItem -Container $container -WorkloadType AzureVM -VaultId $vault.ID

Get-AzRecoveryServicesBackupRecoveryPoint -Item $item -VaultId $vault.ID | Sort-Object RecoveryPointTime -Descending | Select-Object -First 10
```

Select the recovery point closest to (but before) the incident.

**Step 4 — Restore the VM**

*Option A — Full VM restore (replaces existing VM):*

In Azure Portal:
1. Go to **Recovery Services Vault** > **Backup Items** > **Azure Virtual Machine**
2. Select `vm-dr-fileserver`
3. Click **Restore VM**
4. Choose recovery point
5. Select **Create new** or **Replace existing**
6. Confirm and start the restore

*Option B — Restore disks only (attach to running VM for partial recovery):*

```powershell
.\scripts\Restore-Test.ps1 `
    -ResourceGroupName "rg-dr-lab" `
    -VaultName "rsv-dr-lab" `
    -VMName "vm-dr-fileserver" `
    -StorageAccountName "stdrlab001"
```

Attach the restored disk to a temporary VM and copy specific files.

**Step 5 — Validate the restored system**

- [ ] VM boots successfully
- [ ] RDP access works
- [ ] Critical services/applications start
- [ ] File shares accessible
- [ ] Spot-check data integrity on key files
- [ ] Confirm no malware or corruption (if incident was security-related)

**Step 6 — Post-incident**

- [ ] Update test-log.md with incident details and recovery time
- [ ] Notify stakeholders that service is restored
- [ ] Schedule a post-mortem within 48 hours
- [ ] Review backup policy if RPO was missed

---

## Quarterly DR Test Procedure

Run this quarterly to validate recoverability before you need it in production.

1. **Trigger a manual backup** (`Trigger-Backup.ps1`)
2. **Run restore simulation** (`Restore-Test.ps1`) — restores to unattached disk, does NOT touch the live VM
3. **Attach restored disk to a test VM** in the portal and verify it boots
4. **Spot-check data** — open a few files, confirm they match expected state
5. **Document results** in [test-log.md](test-log.md)
6. **Clean up** — delete test VM and restored disks to avoid charges
7. **Run compliance report** (`Get-BackupReport.ps1`) and save to storage

---

## Prerequisites

```powershell
# Install Az PowerShell module (if not already installed)
Install-Module -Name Az -AllowClobber -Scope CurrentUser

# Authenticate
Connect-AzAccount

# Set subscription (if multiple)
Set-AzContext -SubscriptionId "<your-subscription-id>"
```

---

## Escalation Path

| Level | Contact | Condition |
|-------|---------|-----------|
| L1 | IT Sysadmin on call | Initial response, first 30 min |
| L2 | IT Director | No resolution after 1 hour, or data loss confirmed |
| L3 | Azure Support | Platform-level failure, vault inaccessible |

Azure Support portal: [portal.azure.com](https://portal.azure.com) → Help + Support → New support request
