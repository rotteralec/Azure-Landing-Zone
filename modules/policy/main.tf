terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

locals {
  # Built-in Azure Policy definitions. These IDs are the same in every tenant.
  definitions = "/providers/Microsoft.Authorization/policyDefinitions"
}

resource "azurerm_resource_group_policy_assignment" "allowed_locations" {
  name                 = "allowed-locations"
  display_name         = "Allowed locations"
  resource_group_id    = var.resource_group_id
  policy_definition_id = "${local.definitions}/e56962a6-4747-49cd-b67b-bf8b01975c4c"

  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })
}

resource "azurerm_resource_group_policy_assignment" "key_vault_rbac" {
  name                 = "key-vault-rbac"
  display_name         = "Key Vaults must use RBAC"
  resource_group_id    = var.resource_group_id
  policy_definition_id = "${local.definitions}/12d4fa5e-1f9f-4c21-97a9-b99b3c6611b5"

  parameters = jsonencode({
    effect = { value = "Deny" }
  })
}

# Report only. Azure creates some child resources itself, without our tags.
resource "azurerm_resource_group_policy_assignment" "required_tag" {
  name                 = "require-${var.required_tag}-tag"
  display_name         = "Require the ${var.required_tag} tag"
  resource_group_id    = var.resource_group_id
  policy_definition_id = "${local.definitions}/871b6d14-10aa-478d-b590-94f262ecfa99"
  enforce              = false

  parameters = jsonencode({
    tagName = { value = var.required_tag }
  })
}

