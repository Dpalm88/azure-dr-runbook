terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
  required_version = ">= 1.3.0"
}

provider "azurerm" {
  features {}
}

# ── Resource Group ──────────────────────────────────────────────────────────
resource "azurerm_resource_group" "dr_lab" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

# ── Networking ──────────────────────────────────────────────────────────────
resource "azurerm_virtual_network" "dr_vnet" {
  name                = "vnet-dr-lab"
  address_space       = ["10.10.0.0/16"]
  location            = azurerm_resource_group.dr_lab.location
  resource_group_name = azurerm_resource_group.dr_lab.name
  tags                = var.tags
}

resource "azurerm_subnet" "dr_subnet" {
  name                 = "snet-dr-servers"
  resource_group_name  = azurerm_resource_group.dr_lab.name
  virtual_network_name = azurerm_virtual_network.dr_vnet.name
  address_prefixes     = ["10.10.1.0/24"]
}

resource "azurerm_network_security_group" "dr_nsg" {
  name                = "nsg-dr-lab"
  location            = azurerm_resource_group.dr_lab.location
  resource_group_name = azurerm_resource_group.dr_lab.name
  tags                = var.tags

  # RDP restricted — change source_address_prefix to your IP in production
  security_rule {
    name                       = "allow-rdp"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "dr_nsg_assoc" {
  subnet_id                 = azurerm_subnet.dr_subnet.id
  network_security_group_id = azurerm_network_security_group.dr_nsg.id
}

resource "azurerm_public_ip" "dr_vm_pip" {
  name                = "pip-dr-fileserver"
  resource_group_name = azurerm_resource_group.dr_lab.name
  location            = azurerm_resource_group.dr_lab.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "dr_vm_nic" {
  name                = "nic-dr-fileserver"
  location            = azurerm_resource_group.dr_lab.location
  resource_group_name = azurerm_resource_group.dr_lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.dr_subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.dr_vm_pip.id
  }
}

# ── Windows Server VM ────────────────────────────────────────────────────────
resource "azurerm_windows_virtual_machine" "dr_fileserver" {
  name                = var.vm_name
  resource_group_name = azurerm_resource_group.dr_lab.name
  location            = azurerm_resource_group.dr_lab.location
  size                = var.vm_size
  admin_username      = var.admin_username
  admin_password      = var.admin_password
  tags                = var.tags

  network_interface_ids = [azurerm_network_interface.dr_vm_nic.id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 128
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-Datacenter"
    version   = "latest"
  }
}

# ── Recovery Services Vault ──────────────────────────────────────────────────
resource "azurerm_recovery_services_vault" "dr_vault" {
  name                = var.vault_name
  location            = azurerm_resource_group.dr_lab.location
  resource_group_name = azurerm_resource_group.dr_lab.name
  sku                 = "Standard"
  soft_delete_enabled = true
  tags                = var.tags
}

# ── Backup Policy — daily at 2am UTC, 30-day retention ──────────────────────
resource "azurerm_backup_policy_vm" "daily_policy" {
  name                = var.backup_policy_name
  resource_group_name = azurerm_resource_group.dr_lab.name
  recovery_vault_name = azurerm_recovery_services_vault.dr_vault.name

  backup {
    frequency = "Daily"
    time      = "02:00"
  }

  retention_daily {
    count = 30
  }

  retention_weekly {
    count    = 4
    weekdays = ["Sunday"]
  }

  retention_monthly {
    count    = 3
    weekdays = ["Sunday"]
    weeks    = ["Last"]
  }
}

# ── Register VM for backup ───────────────────────────────────────────────────
resource "azurerm_backup_protected_vm" "dr_fileserver_backup" {
  resource_group_name = azurerm_resource_group.dr_lab.name
  recovery_vault_name = azurerm_recovery_services_vault.dr_vault.name
  source_vm_id        = azurerm_windows_virtual_machine.dr_fileserver.id
  backup_policy_id    = azurerm_backup_policy_vm.daily_policy.id
}

# ── Storage Account (logs + backup reports) ──────────────────────────────────
resource "azurerm_storage_account" "dr_logs" {
  name                     = var.storage_account_name
  resource_group_name      = azurerm_resource_group.dr_lab.name
  location                 = azurerm_resource_group.dr_lab.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = var.tags
}

resource "azurerm_storage_container" "backup_reports" {
  name                  = "backup-reports"
  storage_account_name  = azurerm_storage_account.dr_logs.name
  container_access_type = "private"
}
