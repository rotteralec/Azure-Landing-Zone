output "tenant_id" {
  description = "Entra tenant ID."
  value       = data.azurerm_client_config.current.tenant_id
}

output "subscription_id" {
  description = "Azure subscription ID."
  value       = data.azurerm_client_config.current.subscription_id
}

output "state_storage_account" {
  description = "Storage account holding Terraform state."
  value       = azurerm_storage_account.state.name
}

output "plan_client_id" {
  description = "Client ID of the read-only plan identity."
  value       = azurerm_user_assigned_identity.plan.client_id
}

output "apply_client_ids" {
  description = "Client ID of the apply identity for each environment."
  value       = { for name, identity in azurerm_user_assigned_identity.apply : name => identity.client_id }
}

