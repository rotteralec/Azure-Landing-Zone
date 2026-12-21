# Runs with a mocked provider: no Azure account, credentials, or cost.

mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-lz-test"
      location = "eastus2"
    }
  }

  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}





run "network_is_fully_peered_and_filtered" {
  command = plan

  module {
    source = "../modules/network"
  }

  variables {
    name                = "lz-test"
    resource_group_name = "rg-lz-test"
    location            = "eastus2"
    tags                = {}

    hub = {
      address_space = "10.0.0.0/24"
      subnets = {
        private-endpoints = "10.0.0.0/26"
      }
    }

    spokes = {
      one = {
        address_space = "10.0.1.0/24"
        subnets = {
          a = "10.0.1.0/26"
          b = "10.0.1.64/26"
        }
      }
      two = {
        address_space = "10.0.2.0/24"
        subnets = {
          a = "10.0.2.0/26"
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_virtual_network_peering.hub_to_spoke) == 2 && length(azurerm_virtual_network_peering.spoke_to_hub) == 2
    error_message = "Every spoke needs a peering in both directions."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 4
    error_message = "Every subnet needs a network security group."
  }
}

run "prod_requires_purge_protection" {
  command = plan

  variables {
    environment                = "prod"
    key_vault_purge_protection = false

    hub = {
      address_space = "10.0.0.0/24"
      subnets = {
        private-endpoints = "10.0.0.0/26"
      }
    }

    spokes = {}
  }

  expect_failures = [var.key_vault_purge_protection]
}
