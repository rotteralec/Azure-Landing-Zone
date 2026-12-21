# Run once, locally, by a subscription Owner. Creates everything the pipeline
# needs but should not be able to change: state storage, identities, and roles.

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  # The state account has shared keys disabled, so always use Entra auth.
  storage_use_azuread = true

  # azurerm 5.x registers nothing by default. Doing it here means the pipeline
  # identities never need subscription-level permissions.
  resource_providers_to_register = [
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.PolicyInsights",
    "Microsoft.Storage",
    "microsoft.insights",
  ]

  features {}
}

data "azurerm_client_config" "current" {}

locals {
  suffix = substr(sha256(data.azurerm_client_config.current.subscription_id), 0, 12)

  tags = {
    managed_by = "terraform"
    project    = "azure-landing-zone"
  }

  github_issuer   = "https://token.actions.githubusercontent.com"
  github_audience = ["api://AzureADTokenExchange"]
}

resource "azurerm_resource_group" "bootstrap" {
  name     = "rg-lz-bootstrap"
  location = var.location
  tags     = local.tags
}

# One resource group per environment. The pipeline deploys into these but
# cannot create or modify anything outside them.
resource "azurerm_resource_group" "environment" {
  for_each = var.environments

  name     = "rg-lz-${each.key}"
  location = var.location
  tags     = merge(local.tags, { environment = each.key })
}

# --- Terraform state ---------------------------------------------------------

resource "azurerm_storage_account" "state" {
  #checkov:skip=CKV_AZURE_59:GitHub-hosted runners have no fixed IPs. Access is Entra-only, with shared keys disabled.
  #checkov:skip=CKV_AZURE_206:LRS plus versioning is enough for a lab.
  #checkov:skip=CKV_AZURE_33:No queues are used in this account.
  #checkov:skip=CKV_AZURE_244:SFTP is off, so local users have no way to sign in.
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys are accepted for this lab.
  #checkov:skip=CKV2_AZURE_33:A private endpoint would require self-hosted runners.
  #checkov:skip=CKV2_AZURE_41:Shared keys are disabled, so account SAS tokens cannot be issued.
  name                = "stlz${local.suffix}"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = azurerm_resource_group.bootstrap.location
  tags                = local.tags

  account_tier             = "Standard"
  account_replication_type = "LRS"

  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }
}

resource "azurerm_storage_container" "state" {
  #checkov:skip=CKV2_AZURE_21:Blob read logging is out of scope for this lab.
  for_each = var.environments

  name                  = "tfstate-${each.key}"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# Lets whoever runs bootstrap also run Terraform locally against remote state.
resource "azurerm_role_assignment" "operator_state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

# --- Plan identity: read-only, used by pull requests and drift checks --------

resource "azurerm_user_assigned_identity" "plan" {
  name                = "id-lz-github-plan"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = azurerm_resource_group.bootstrap.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "plan" {
  for_each = {
    pull-request = "pull_request"
    main         = "ref:refs/heads/main"
  }

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.plan.id
  issuer                    = local.github_issuer
  audience                  = local.github_audience
  subject                   = "${var.github_subject_prefix}:${each.value}"
}

resource "azurerm_role_assignment" "plan_reader" {
  for_each = var.environments

  scope                = azurerm_resource_group.environment[each.key].id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "plan_state" {
  for_each = var.environments

  scope                = azurerm_storage_container.state[each.key].id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

# --- Apply identities: one per environment, behind GitHub approval -----------

resource "azurerm_user_assigned_identity" "apply" {
  for_each = var.environments

  name                = "id-lz-github-apply-${each.key}"
  resource_group_name = azurerm_resource_group.bootstrap.name
  location            = azurerm_resource_group.bootstrap.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "apply" {
  for_each = var.environments

  name                      = "github-environment-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.apply[each.key].id
  issuer                    = local.github_issuer
  audience                  = local.github_audience
  subject                   = "${var.github_subject_prefix}:environment:${each.key}"
}

resource "azurerm_role_assignment" "apply_contributor" {
  for_each = var.environments

  scope                = azurerm_resource_group.environment[each.key].id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.apply[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

# Contributor cannot write policy assignments.
resource "azurerm_role_assignment" "apply_policy" {
  for_each = var.environments

  scope                = azurerm_resource_group.environment[each.key].id
  role_definition_name = "Resource Policy Contributor"
  principal_id         = azurerm_user_assigned_identity.apply[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "apply_state" {
  for_each = var.environments

  scope                = azurerm_storage_container.state[each.key].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.apply[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

