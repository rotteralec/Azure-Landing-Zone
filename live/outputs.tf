output "key_vault_name" {
  description = "Name of the Key Vault."
  value       = module.key_vault.name
}

output "spoke_names" {
  description = "Deployed spokes."
  value       = keys(var.spokes)
}

