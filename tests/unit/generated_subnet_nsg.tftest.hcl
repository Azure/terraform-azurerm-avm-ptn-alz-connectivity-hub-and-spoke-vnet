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
    enabled_resources = { ddos_protection_plan = false }
  }
  hub_virtual_networks = {
    primary = {
      location                  = "westeurope"
      default_parent_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
      default_hub_address_space = "10.0.0.0/16"
      enabled_resources = {
        firewall                              = false
        firewall_policy                       = false
        bastion                               = true
        virtual_network_gateway_express_route = false
        virtual_network_gateway_vpn           = false
        private_dns_zones                     = false
        private_dns_resolver                  = true
        dns_resolver_policy                   = false
      }
    }
  }
}

run "omitted_nsg_ids_remain_null" {
  command = plan

  assert {
    condition     = local.subnets["primary"].bastion.network_security_group == null
    error_message = "Bastion must not receive an NSG when no ID is supplied."
  }

  assert {
    condition     = local.subnets["primary"].dns_resolver.network_security_group == null
    error_message = "The default resolver inbound subnet must not receive an NSG when no ID is supplied."
  }
}

run "existing_nsg_ids_pass_to_generated_subnets" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        bastion = {
          subnet_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-bastion"
        }
        private_dns_resolver = {
          subnet_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-resolver"
        }
      })
    }
  }

  assert {
    condition     = local.subnets["primary"].bastion.network_security_group.id == var.hub_virtual_networks["primary"].bastion.subnet_network_security_group_id
    error_message = "The existing Bastion NSG ID must be passed to the generated subnet."
  }

  assert {
    condition     = local.subnets["primary"].dns_resolver.network_security_group.id == var.hub_virtual_networks["primary"].private_dns_resolver.subnet_network_security_group_id
    error_message = "The existing resolver NSG ID must be passed to the generated inbound subnet."
  }

  assert {
    condition     = module.hub_and_spoke_vnet.virtual_networks["primary"].subnets["primary-bastion"].resource.body.properties.networkSecurityGroup.id == var.hub_virtual_networks["primary"].bastion.subnet_network_security_group_id
    error_message = "The Bastion NSG ID must reach the subnet ARM resource body."
  }

  assert {
    condition     = module.hub_and_spoke_vnet.virtual_networks["primary"].subnets["primary-dns_resolver"].resource.body.properties.networkSecurityGroup.id == var.hub_virtual_networks["primary"].private_dns_resolver.subnet_network_security_group_id
    error_message = "The resolver NSG ID must reach the subnet ARM resource body."
  }
}

run "disabled_features_do_not_generate_subnets" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        enabled_resources = merge(var.hub_virtual_networks["primary"].enabled_resources, {
          bastion = false
        })
        bastion = {
          subnet_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-bastion"
        }
        private_dns_resolver = {
          default_inbound_endpoint_enabled = false
          subnet_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-resolver"
        }
      })
    }
  }

  assert {
    condition     = !contains(keys(local.subnets["primary"]), "bastion") && !contains(keys(local.subnets["primary"]), "dns_resolver")
    error_message = "Supplying NSG IDs must not create disabled Bastion or default resolver inbound subnets."
  }
}

run "bastion_non_nsg_resource_id_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        bastion = {
          subnet_network_security_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/routeTables/not-an-nsg"
        }
      })
    }
  }

  expect_failures = [var.hub_virtual_networks]
}

run "resolver_invalid_resource_id_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = merge(var.hub_virtual_networks["primary"], {
        private_dns_resolver = {
          subnet_network_security_group_id = "not-an-arm-id"
        }
      })
    }
  }

  expect_failures = [var.hub_virtual_networks]
}