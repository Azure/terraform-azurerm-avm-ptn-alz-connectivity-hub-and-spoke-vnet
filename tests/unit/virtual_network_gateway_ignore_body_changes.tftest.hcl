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
  hub_and_spoke_networks_settings = {
    enabled_resources = {
      ddos_protection_plan = false
    }
  }
  hub_virtual_networks = {
    primary = {
      location          = "centralindia"
      default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
      enabled_resources = {
        firewall                              = false
        firewall_policy                       = false
        bastion                               = false
        virtual_network_gateway_express_route = false
        virtual_network_gateway_vpn           = true
        private_dns_zones                     = false
        private_dns_resolver                  = false
        dns_resolver_policy                   = false
      }
      hub_virtual_network = {
        address_space = ["10.0.0.0/16"]
      }
    }
  }
  location = "centralindia"
}

run "gateway_slot_defaults_to_nat_rules" {
  command = plan

  assert {
    condition     = var.ignore_body_changes.network_virtual_network_gateways.network_virtual_network_gateways == tolist(["properties.natRules"])
    error_message = "The root gateway slot must default to properties.natRules so gateway updates keep NAT rules managed outside the module."
  }

  assert {
    condition     = length(module.virtual_network_gateway) == 1
    error_message = "The VPN gateway must be planned."
  }
}

run "gateway_slot_accepts_consumer_paths" {
  command = plan

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = {
        network_virtual_network_gateways = []
      }
      virtual_networks = ["tags"]
    }
  }

  assert {
    condition     = length(var.ignore_body_changes.network_virtual_network_gateways.network_virtual_network_gateways) == 0
    error_message = "A consumer list must replace the root gateway default."
  }

  assert {
    condition     = length(module.virtual_network_gateway) == 1
    error_message = "The VPN gateway must still be planned when the consumer overrides the gateway slot."
  }
}

run "gateway_slot_rejects_empty_path" {
  command = plan

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = {
        network_virtual_network_gateways = [" "]
      }
    }
  }

  expect_failures = [
    var.ignore_body_changes,
  ]
}
