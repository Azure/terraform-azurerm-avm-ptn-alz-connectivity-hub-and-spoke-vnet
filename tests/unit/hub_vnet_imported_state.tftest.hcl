# Regression test for Azure/Azure-Landing-Zones#4299.
# Verifies an imported hub VNet keeps resource identities while its parent body
# transitions away from claiming independently managed subnets and spoke peerings.

mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/virtualNetworks/vnet-hub-test"
    }
  }
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "azurerm" {}

mock_provider "random" {}

override_resource {
  target = module.hub_virtual_network_subnets["primary-app"].azapi_resource.subnet[0]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/virtualNetworks/vnet-hub-test/subnets/snet-app"
  }
}

variables {
  enable_telemetry = false

  hub_virtual_networks = {
    primary = {
      name          = "vnet-hub-test"
      address_space = ["10.0.0.0/16"]
      location      = "westeurope"
      parent_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
      subnets = {
        app = {
          name             = "snet-app"
          address_prefixes = ["10.0.1.0/24"]
        }
      }
    }
  }
}

run "seed_imported_hub_state" {
  command   = apply
  state_key = "imported_hub"

  module {
    source = "./tests/unit/fixtures/imported_hub_state"
  }
}

run "first_post_import_plan" {
  command   = plan
  state_key = "imported_hub"

  module {
    source = "./modules/hub-virtual-network-mesh"
  }

  assert {
    condition = (
      length(run.seed_imported_hub_state.imported_subnets) == 2 &&
      try(jsonencode(module.hub_virtual_networks["primary"].resource.body.properties.subnets), "") == ""
    )
    error_message = "The parent VNet must stop claiming imported subnet collections while the independently managed subnet retains its identity."
  }

  assert {
    condition = (
      length(run.seed_imported_hub_state.imported_peerings) == 1 &&
      try(jsonencode(module.hub_virtual_networks["primary"].resource.body.properties.virtualNetworkPeerings), "") == ""
    )
    error_message = "The parent VNet must stop claiming imported peering collections so independently managed peerings keep their own state."
  }

  assert {
    condition = (
      module.hub_virtual_networks["primary"].resource_id == run.seed_imported_hub_state.virtual_network_resource_id &&
      module.hub_virtual_network_subnets["primary-app"].resource_id == run.seed_imported_hub_state.subnet_resource_id
    )
    error_message = "Adopting the imported state must preserve both the VNet and the independent subnet identities."
  }

  assert {
    condition     = try(length(module.hub_virtual_network_subnets["primary-app"].resource.body.properties.serviceEndpoints), -1) == 0
    error_message = "A subnet without service endpoints must send an empty list, matching Azure, so the imported [] is not planned as null."
  }
  providers = {
    azapi   = azapi
    azurerm = azurerm
    random  = random
  }
}

run "apply_after_import" {
  command   = apply
  state_key = "imported_hub"

  module {
    source = "./modules/hub-virtual-network-mesh"
  }
  providers = {
    azapi   = azapi
    azurerm = azurerm
    random  = random
  }
}

run "tag_update_plan" {
  command   = plan
  state_key = "imported_hub"

  module {
    source = "./modules/hub-virtual-network-mesh"
  }

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks.primary, {
        tags = { regression = "after-import" }
      })
    }
  }

  assert {
    condition = (
      module.hub_virtual_networks["primary"].resource_id == run.seed_imported_hub_state.virtual_network_resource_id &&
      module.hub_virtual_network_subnets["primary-app"].resource_id == run.seed_imported_hub_state.subnet_resource_id &&
      try(jsonencode(module.hub_virtual_networks["primary"].resource.body.properties.subnets), "") == "" &&
      try(jsonencode(module.hub_virtual_networks["primary"].resource.body.properties.virtualNetworkPeerings), "") == "" &&
      module.hub_virtual_networks["primary"].resource.tags.regression == "after-import"
    )
    error_message = "A later tag update must preserve resource identities without reintroducing separately managed child collections into the parent body."
  }
  providers = {
    azapi   = azapi
    azurerm = azurerm
    random  = random
  }
}
