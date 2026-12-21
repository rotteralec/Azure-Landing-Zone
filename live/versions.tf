terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  # Storage account and container are passed with -backend-config.
  backend "azurerm" {
    key              = "landing-zone.tfstate"
    use_azuread_auth = true
  }
}

provider "azurerm" {
  # Providers are registered in bootstrap. This identity has no rights to do it.
  resource_provider_registrations = "none"

  features {}
}

