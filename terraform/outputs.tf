output "vm_public_ip" {
  description = "Public IP address of the DR file server — use for RDP and script targeting"
  value       = azurerm_public_ip.dr_vm_pip.ip_address
}

output "vm_private_ip" {
  description = "Private IP address of the DR file server"
  value       = azurerm_network_interface.dr_vm_nic.private_ip_address
}

output "recovery_vault_name" {
  description = "Recovery Services Vault name — used by PowerShell scripts"
  value       = azurerm_recovery_services_vault.dr_vault.name
}

output "recovery_vault_id" {
  description = "Full resource ID of the Recovery Services Vault"
  value       = azurerm_recovery_services_vault.dr_vault.id
}

output "resource_group_name" {
  description = "Resource group containing all DR lab resources"
  value       = azurerm_resource_group.dr_lab.name
}

output "storage_account_name" {
  description = "Storage account name for backup reports"
  value       = azurerm_storage_account.dr_logs.name
}

output "vm_name" {
  description = "VM name — used by PowerShell scripts to target backup operations"
  value       = azurerm_windows_virtual_machine.dr_fileserver.name
}

output "backup_policy_name" {
  description = "Name of the daily backup policy applied to the VM"
  value       = azurerm_backup_policy_vm.daily_policy.name
}
