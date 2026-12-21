output "vnet_ids" {
  description = "Virtual network IDs, keyed by network name (hub included)."
  value       = { for name, vnet in azurerm_virtual_network.this : name => vnet.id }
}

output "hub_subnet_ids" {
  description = "Hub subnet IDs, keyed by subnet name."
  value       = { for name, prefix in var.hub.subnets : name => azurerm_subnet.this["hub/${name}"].id }
}

