# azure-dr-runbook

Azure Backup and Disaster Recovery lab for a Windows Server workload. Built to demonstrate the skills a sysadmin owns at a healthcare or critical-operations org — backup policy configuration, recovery validation automation, restore testing, and a DR runbook.

## What's in this repo

```
azure-dr-runbook/
├── terraform/
│   ├── main.tf               # Resource group, VNet, Windows Server VM, RSV, storage
│   ├── variables.tf          # All configurable inputs
│   └── outputs.tf            # VM IP, vault name, RG name for use in scripts
├── scripts/
│   ├── Trigger-Backup.ps1           # Ad-hoc backup job
│   ├── Validate-RecoveryPoint.ps1   # Verify latest recovery point age vs RPO
│   ├── Restore-Test.ps1             # Simulate restore (disks only, no VM overwrite)
│   └── Get-BackupReport.ps1         # Compliance-style report for all protected VMs
└── docs/
    ├── DR-Runbook.md         # Full DR procedure, RTO/RPO targets, escalation path
    └── test-log.md           # Audit trail of quarterly restore tests
```

## Architecture

```
Resource Group: rg-dr-lab
├── VNet (10.10.0.0/16)
│   └── Subnet (10.10.1.0/24)
│       └── Windows Server 2022 VM (Standard_B2s)
│           └── NSG (RDP inbound)
├── Recovery Services Vault
│   └── Daily backup policy (02:00 UTC, 30-day retention)
│       └── VM backup protected item
└── Storage Account
    └── Container: backup-reports
        ├── compliance-reports/
        └── restore-tests/
```

**RTO target:** 4 hours  
**RPO target:** 24 hours (daily backup)

## Prerequisites

- Azure subscription (free tier works — B2s VM + LRS storage stays minimal)
- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.3
- [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli) or Azure Cloud Shell
- Az PowerShell module: `Install-Module -Name Az -AllowClobber -Scope CurrentUser`

## Deploy

```bash
cd terraform

# Authenticate
az login

# Initialize providers
terraform init

# Preview changes
terraform plan -var="admin_password=YourSecureP@ss1"

# Deploy
terraform apply -var="admin_password=YourSecureP@ss1"
```

> **Note:** The storage account name (`stdrlab001` by default) must be globally unique.
> If it's taken, override with `-var="storage_account_name=youruniquename"`.

Outputs after apply:

```
vm_public_ip          = "x.x.x.x"
recovery_vault_name   = "rsv-dr-lab"
resource_group_name   = "rg-dr-lab"
storage_account_name  = "stdrlab001"
vm_name               = "vm-dr-fileserver"
```

## Run the scripts

All scripts require an active `Connect-AzAccount` session.

```powershell
# 1. Trigger a manual backup
.\scripts\Trigger-Backup.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -VMName "vm-dr-fileserver"

# 2. Validate the latest recovery point meets RPO
.\scripts\Validate-RecoveryPoint.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -VMName "vm-dr-fileserver"

# 3. Run a restore simulation (restores disks only — does not touch the live VM)
.\scripts\Restore-Test.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -VMName "vm-dr-fileserver" -StorageAccountName "stdrlab001"

# 4. Generate a compliance report for all protected VMs
.\scripts\Get-BackupReport.ps1 -ResourceGroupName "rg-dr-lab" -VaultName "rsv-dr-lab" -StorageAccountName "stdrlab001"
```

## DR procedure

See [docs/DR-Runbook.md](docs/DR-Runbook.md) for the full procedure including:
- Step-by-step recovery walkthrough
- Stakeholder notification matrix
- Quarterly test checklist
- Escalation path

## Teardown

```bash
cd terraform
terraform destroy -var="admin_password=YourSecureP@ss1"
```

Destroys all resources. The vault uses soft-delete — if `terraform destroy` fails on the vault, disable soft-delete in the portal first.

## Skills demonstrated

- Azure infrastructure provisioning with Terraform (RSV, VM, VNet, storage)
- Azure Backup policy configuration and VM protection
- PowerShell automation using the Az module
- DR planning: RTO/RPO definition, escalation paths, test cadence
- Compliance documentation and audit logging
