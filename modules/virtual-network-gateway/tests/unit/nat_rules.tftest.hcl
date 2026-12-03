mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "azurerm" {}

variables {
  enable_telemetry                  = false
  location                          = "centralindia"
  name                              = "gateway-nat-test"
  parent_id                         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/gateway-nat-test"
  sku                               = "VpnGw2AZ"
  subnet_creation_enabled           = false
  type                              = "Vpn"
  virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/gateway-nat-test/providers/Microsoft.Network/virtualNetworks/hub/subnets/GatewaySubnet"
}

run "vpn_gateway_keeps_nat_rules_by_default" {
  command = apply

  assert {
    condition     = contains(keys(azapi_resource.vgw.body.properties), "natRules") && length(azapi_resource.vgw.body.properties.natRules) == 0
    error_message = "A VPN gateway body must carry a natRules placeholder so AzAPI can send back the NAT rules that exist in Azure."
  }

  assert {
    condition     = azapi_resource.vgw.body.properties.natRules == slice(tolist([{ name = "" }]), 0, 0)
    error_message = "The natRules placeholder must be a list of objects, because AzAPI cannot plan an empty tuple against a state that holds NAT rules."
  }

  assert {
    condition     = tolist(local.virtual_network_gateway_ignore_body_changes) == tolist(["properties.natRules"])
    error_message = "A VPN gateway must ignore properties.natRules by default so updates keep NAT rules managed outside the module."
  }
}

run "express_route_gateway_is_unchanged" {
  command = apply

  variables {
    sku  = "ErGw1AZ"
    type = "ExpressRoute"
  }

  assert {
    condition     = !contains(keys(azapi_resource.vgw.body.properties), "natRules")
    error_message = "An ExpressRoute gateway body must not gain a natRules placeholder."
  }

  assert {
    condition     = local.virtual_network_gateway_ignore_body_changes == null
    error_message = "properties.natRules applies to VPN gateways only, so an ExpressRoute gateway sends no ignore_body_changes."
  }
}

run "empty_list_turns_nat_rule_protection_off" {
  command = apply

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = []
    }
  }

  assert {
    condition     = !contains(keys(azapi_resource.vgw.body.properties), "natRules")
    error_message = "Without the natRules path the body must not send an empty natRules list."
  }

  assert {
    condition     = local.virtual_network_gateway_ignore_body_changes == null
    error_message = "An empty list must send ignore_body_changes as null."
  }
}

run "consumer_paths_replace_the_default" {
  command = apply

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = ["tags", "properties.natRules"]
    }
  }

  assert {
    condition     = tolist(local.virtual_network_gateway_ignore_body_changes) == tolist(["tags", "properties.natRules"])
    error_message = "A consumer list must replace the default."
  }

  assert {
    condition     = contains(keys(azapi_resource.vgw.body.properties), "natRules") && length(azapi_resource.vgw.body.properties.natRules) == 0
    error_message = "The placeholder must stay while properties.natRules is ignored."
  }
}

run "vpn_paths_without_nat_rules_send_no_placeholder" {
  command = apply

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = ["tags"]
    }
  }

  assert {
    condition     = !contains(keys(azapi_resource.vgw.body.properties), "natRules")
    error_message = "Without the natRules path the body must not send an empty natRules list."
  }

  assert {
    condition     = tolist(local.virtual_network_gateway_ignore_body_changes) == tolist(["tags"])
    error_message = "A consumer list without properties.natRules must be sent as given."
  }
}

run "express_route_drops_only_the_nat_rules_path" {
  command = apply

  variables {
    sku  = "ErGw1AZ"
    type = "ExpressRoute"
    ignore_body_changes = {
      network_virtual_network_gateways = ["tags", "properties.natRules"]
    }
  }

  assert {
    condition     = !contains(keys(azapi_resource.vgw.body.properties), "natRules")
    error_message = "An ExpressRoute gateway body must not gain a natRules placeholder."
  }

  assert {
    condition     = tolist(local.virtual_network_gateway_ignore_body_changes) == tolist(["tags"])
    error_message = "An ExpressRoute gateway must drop properties.natRules and keep the other paths."
  }
}

run "empty_path_is_rejected" {
  command = plan

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = [" "]
    }
  }

  expect_failures = [var.ignore_body_changes]
}

run "padded_path_is_rejected" {
  command = plan

  variables {
    ignore_body_changes = {
      network_virtual_network_gateways = [" properties.natRules"]
    }
  }

  expect_failures = [var.ignore_body_changes]
}
