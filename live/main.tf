data "azurerm_client_config" "current" {}

# Created by bootstrap. The pipeline only has rights inside this group.
data "azurerm_resource_group" "this" {
  name = "rg-lz-${var.environment}"
}

locals {
  name     = "lz-${var.environment}"
  location = data.azurerm_resource_group.this.location

  # Key Vault names are globally unique. Hashing the group ID keeps it stable.
  unique = substr(sha256(lower(data.azurerm_resource_group.this.id)), 0, 8)

  tags = {
    environment = var.environment
    managed_by  = "terraform"
    project     = "azure-landing-zone"
  }
}

module "policy" {
  source = "../modules/policy"

  resource_group_id = data.azurerm_resource_group.this.id
  allowed_locations = [local.location]
  required_tag      = "environment"
}

module "network" {
  source = "../modules/network"

  name                = local.name
  resource_group_name = data.azurerm_resource_group.this.name
  location            = local.location
  hub                 = var.hub
  spokes              = var.spokes
  tags                = local.tags
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${local.name}"
  resource_group_name = data.azurerm_resource_group.this.name
  location            = local.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = var.log_daily_quota_gb
  tags                = local.tags

  # Entra auth only. The workspace keys still land in state, but they are useless.
  local_authentication_enabled = false
}

# The zone is shared, so it lives here instead of inside the Key Vault module.
resource "azurerm_private_dns_zone" "key_vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = data.azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "key_vault" {
  for_each = module.network.vnet_ids

  name                = "link-${each.key}"
  private_dns_zone_id = azurerm_private_dns_zone.key_vault.id
  virtual_network_id  = each.value
  tags                = local.tags
}

module "key_vault" {
  source = "../modules/key-vault"

  name                       = "kv-${local.name}-${local.unique}"
  resource_group_name        = data.azurerm_resource_group.this.name
  location                   = local.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  purge_protection_enabled   = var.key_vault_purge_protection
  subnet_id                  = module.network.hub_subnet_ids["private-endpoints"]
  private_dns_zone_id        = azurerm_private_dns_zone.key_vault.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  tags                       = local.tags
}
