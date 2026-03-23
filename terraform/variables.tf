variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "westus2"
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
  default     = "rg-dr-lab"
}

variable "vm_name" {
  description = "Name of the Windows Server VM"
  type        = string
  default     = "vm-dr-fileserver"
}

variable "vm_size" {
  description = "VM SKU — B2s keeps cost minimal on free tier"
  type        = string
  default     = "Standard_B2s"
}

variable "admin_username" {
  description = "Local admin username for the VM"
  type        = string
  default     = "dradmin"
}

variable "admin_password" {
  description = "Local admin password — pass in via -var or environment variable, never hardcode"
  type        = string
  sensitive   = true
}

variable "vault_name" {
  description = "Name of the Recovery Services Vault"
  type        = string
  default     = "rsv-dr-lab"
}

variable "backup_policy_name" {
  description = "Name of the VM backup policy"
  type        = string
  default     = "policy-daily-dr"
}

variable "storage_account_name" {
  description = "Storage account for logs — must be globally unique, lowercase, 3-24 chars"
  type        = string
  default     = "stdrlab001"
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    project     = "azure-dr-runbook"
    environment = "lab"
    owner       = "dpalm"
    purpose     = "dr-backup-demo"
  }
}
