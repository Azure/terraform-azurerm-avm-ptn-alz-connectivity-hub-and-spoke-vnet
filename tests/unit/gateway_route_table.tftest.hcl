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
  location         = "westeurope"

  hub_and_spoke_networks_settings = {
    enabled_resources = {
      ddos_protection_plan = false
    }
  }

  hub_virtual_networks = {
    primary = {
      location                  = "westeurope"
      default_hub_address_space = "10.0.0.0/16"
      default_parent_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"

      enabled_resources = {
        bastion                               = false
        virtual_network_gateway_express_route = false
        virtual_network_gateway_vpn           = false
        private_dns_zones                     = false
        private_dns_resolver                  = false
        dns_resolver_policy                   = false
      }

      virtual_network_gateways = {
        subnet_address_prefix                      = "10.0.1.0/27"
        route_table_creation_enabled               = true
        route_table_gateway_firewall_route_enabled = true
      }
    }
  }
}

run "disabled_gateways_do_not_create_routes" {
  command = plan

  assert {
    condition     = length(module.gateway_route_table) == 0
    error_message = "Disabled gateways must not create a gateway route table."
  }

  assert {
    condition     = length(module.gateway_route_table_routes) == 0
    error_message = "Disabled gateways must not create routes referencing an absent gateway route table."
  }
}

run "disabled_gateways_do_not_create_custom_routes" {
  command = plan

  variables {
    hub_virtual_networks = {
      for key, hub in var.hub_virtual_networks : key => merge(hub, {
        virtual_network_gateways = merge(hub.virtual_network_gateways, {
          route_table_custom_routes = {
            custom = {
              address_prefix      = "10.42.0.0/16"
              next_hop_ip_address = "10.0.0.5"
            }
          }
        })
      })
    }
  }

  assert {
    condition     = length(module.gateway_route_table) == 0 && length(module.gateway_route_table_routes) == 0
    error_message = "Disabled gateways must not create default or custom routes without a gateway route table."
  }
}

run "disabled_route_table_creation_ignores_custom_routes" {
  command = plan

  variables {
    hub_virtual_networks = {
      for key, hub in var.hub_virtual_networks : key => merge(hub, {
        enabled_resources = merge(hub.enabled_resources, {
          virtual_network_gateway_vpn = true
        })
        virtual_network_gateways = merge(hub.virtual_network_gateways, {
          route_table_creation_enabled = false
          route_table_custom_routes = {
            custom = {
              address_prefix      = "10.42.0.0/16"
              next_hop_ip_address = "10.0.0.5"
            }
          }
        })
      })
    }
  }

  assert {
    condition     = length(module.gateway_route_table) == 0 && length(module.gateway_route_table_routes) == 0
    error_message = "Disabling route-table creation must omit the table and all its routes even when a gateway and custom routes are configured."
  }
}

run "vpn_gateway_preserves_default_and_custom_routes" {
  command = plan

  variables {
    hub_virtual_networks = {
      for key, hub in var.hub_virtual_networks : key => merge(hub, {
        enabled_resources = merge(hub.enabled_resources, {
          virtual_network_gateway_vpn = true
        })
        virtual_network_gateways = merge(hub.virtual_network_gateways, {
          route_table_custom_routes = {
            custom = {
              name                = "custom-route"
              address_prefix      = "10.42.0.0/16"
              next_hop_ip_address = "10.0.0.5"
            }
          }
        })
      })
    }
  }

  assert {
    condition     = toset(keys(module.gateway_route_table)) == toset(["primary"]) && toset(keys(module.gateway_route_table_routes)) == toset(["primary-default_route", "primary-custom"])
    error_message = "An enabled VPN gateway must retain its route table and stable default and custom route keys."
  }

  assert {
    condition     = local.gateway_route_table_routes_flattened["primary-default_route"].address_prefix == "10.0.1.0/27" && local.gateway_route_table_routes_flattened["primary-default_route"].next_hop_type == "VirtualAppliance"
    error_message = "The default gateway route must retain its destination prefix and next-hop type."
  }

  assert {
    condition     = local.gateway_route_table_routes_flattened["primary-custom"].name == "custom-route" && local.gateway_route_table_routes_flattened["primary-custom"].address_prefix == "10.42.0.0/16" && local.gateway_route_table_routes_flattened["primary-custom"].next_hop_ip_address == "10.0.0.5"
    error_message = "An enabled VPN gateway must preserve explicitly configured custom route values."
  }
}

run "express_route_gateway_preserves_default_route" {
  command = plan

  variables {
    hub_virtual_networks = {
      for key, hub in var.hub_virtual_networks : key => merge(hub, {
        enabled_resources = merge(hub.enabled_resources, {
          virtual_network_gateway_express_route = true
        })
      })
    }
  }

  assert {
    condition     = toset(keys(module.gateway_route_table)) == toset(["primary"]) && toset(keys(module.gateway_route_table_routes)) == toset(["primary-default_route"])
    error_message = "An enabled ExpressRoute gateway must retain its route table and default route."
  }
}

run "disabled_default_route_preserves_custom_route" {
  command = plan

  variables {
    hub_virtual_networks = {
      for key, hub in var.hub_virtual_networks : key => merge(hub, {
        enabled_resources = merge(hub.enabled_resources, {
          virtual_network_gateway_vpn = true
        })
        virtual_network_gateways = merge(hub.virtual_network_gateways, {
          route_table_gateway_firewall_route_enabled = false
          route_table_custom_routes = {
            custom = {
              address_prefix      = "10.42.0.0/16"
              next_hop_type       = "VirtualAppliance"
              next_hop_ip_address = "10.0.0.5"
            }
          }
        })
      })
    }
  }

  assert {
    condition     = toset(keys(module.gateway_route_table)) == toset(["primary"]) && toset(keys(module.gateway_route_table_routes)) == toset(["primary-custom"])
    error_message = "Disabling the default firewall route must not suppress a custom route on an enabled gateway route table."
  }

  assert {
    condition     = local.gateway_route_table_routes_flattened["primary-custom"].next_hop_type == "VirtualAppliance"
    error_message = "A custom route must preserve its explicit next-hop type."
  }
}

run "mixed_hubs_create_routes_only_for_enabled_gateway" {
  command = plan

  variables {
    hub_virtual_networks = merge(var.hub_virtual_networks, {
      secondary = merge(var.hub_virtual_networks.primary, {
        default_hub_address_space = "10.1.0.0/16"
        enabled_resources = merge(var.hub_virtual_networks.primary.enabled_resources, {
          virtual_network_gateway_vpn = true
        })
        virtual_network_gateways = merge(var.hub_virtual_networks.primary.virtual_network_gateways, {
          subnet_address_prefix = "10.1.1.0/27"
        })
      })
    })
  }

  assert {
    condition     = toset(keys(module.gateway_route_table)) == toset(["secondary"]) && toset(keys(module.gateway_route_table_routes)) == toset(["secondary-default_route"])
    error_message = "Disabling gateways in one hub must omit only that hub's routes while retaining another hub's enabled gateway routes."
  }
}