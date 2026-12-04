mock_provider "azurerm" {}

mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "random" {}

mock_provider "modtm" {}

variables {
  enable_telemetry = false
  hub_virtual_networks = {
    primary = {
      name                             = "vnet-hub-test"
      address_space                    = ["10.0.0.0/16"]
      location                         = "westeurope"
      parent_id                        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
      route_table_firewall_enabled     = false
      route_table_user_subnets_enabled = false
      firewall = {
        sku_name                    = "AZFW_VNet"
        sku_tier                    = "Standard"
        subnet_address_prefix       = "10.0.0.0/26"
        management_ip_enabled       = false
        management_ip_configuration = {}
        default_ip_configuration = {
          public_ip_config = {}
        }
      }
    }
  }
}

run "disabled_firewall_route_table_is_not_associated" {
  command = plan

  module {
    source = "./modules/hub-virtual-network-mesh"
  }

  assert {
    condition     = length(module.hub_routing_firewall) == 0 && length(azurerm_route.firewall_default) == 0
    error_message = "Disabling the firewall route table must not create a route table or default route."
  }

  assert {
    condition     = local.firewall_subnets["primary-AzureFirewallSubnet"].route_table == null
    error_message = "The firewall subnet must not have a route table association when no table is configured."
  }
}

run "existing_firewall_route_table_is_preserved_when_generation_is_disabled" {
  command = plan

  module {
    source = "./modules/hub-virtual-network-mesh"
  }

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        firewall = merge(var.hub_virtual_networks["primary"].firewall, {
          subnet_route_table_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/routeTables/rt-existing-firewall"
        })
      })
    }
  }

  assert {
    condition     = length(module.hub_routing_firewall) == 0 && length(azurerm_route.firewall_default) == 0
    error_message = "An existing table ID must not enable generated firewall routing."
  }

  assert {
    condition     = local.firewall_subnets["primary-AzureFirewallSubnet"].route_table.id == var.hub_virtual_networks["primary"].firewall.subnet_route_table_id
    error_message = "The firewall subnet must retain the explicitly supplied route table ID."
  }

  assert {
    condition     = module.hub_virtual_network_subnets["primary-AzureFirewallSubnet"].resource.body.properties.routeTable.id == var.hub_virtual_networks["primary"].firewall.subnet_route_table_id
    error_message = "The existing route table ID must reach the subnet ARM resource body."
  }
}

run "generated_firewall_route_table_remains_associated" {
  command = plan

  module {
    source = "./modules/hub-virtual-network-mesh"
  }

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        route_table_firewall_enabled = true
      })
    }
  }

  assert {
    condition     = length(module.hub_routing_firewall) == 1 && length(azurerm_route.firewall_default) == 1
    error_message = "Enabling firewall routing must still create its route table and default route."
  }

  assert {
    condition     = local.firewall_subnets["primary-AzureFirewallSubnet"].route_table != null
    error_message = "Enabled generated firewall routing must retain its subnet association."
  }
}