# Everything the gateway submodule and the hub routes create goes through AzAPI (TFFR3).

mock_provider "azapi" {
  mock_data "azapi_client_config" {
    defaults = {
      subscription_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "time" {}

variables {
  enable_telemetry = false

  location  = "eastus"
  name      = "vgw-test"
  parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test"
}

run "created_subnet_carries_its_route_table" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                         = "Vpn"
    sku                          = "VpnGw1AZ"
    route_table_creation_enabled = true
    subnet_address_prefix        = "10.0.0.0/27"
    subnet_creation_enabled      = true
    virtual_network_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test"
    vpn_active_active_enabled    = false
  }

  assert {
    condition     = azapi_resource.vgw_subnet[0].name == "GatewaySubnet" && azapi_resource.vgw_subnet[0].body.properties.addressPrefixes[0] == "10.0.0.0/27"
    error_message = "The GatewaySubnet must be created with the given address prefix."
  }

  assert {
    condition     = length(azapi_update_resource.vgw_subnet_route_table) == 0
    error_message = "Only one resource may write the subnet."
  }

  assert {
    condition     = azapi_resource.vgw_route_table[0].body.properties.disableBgpRoutePropagation == !var.route_table_bgp_route_propagation_enabled
    error_message = "BGP route propagation must be forwarded inverted."
  }
}

run "existing_subnet_gets_the_route_table" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "Vpn"
    sku                               = "VpnGw1AZ"
    route_table_creation_enabled      = true
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
  }

  assert {
    condition     = length(azapi_resource.vgw_subnet) == 0 && azapi_update_resource.vgw_subnet_route_table[0].resource_id == var.virtual_network_gateway_subnet_id
    error_message = "An existing subnet must be updated, not created."
  }

  assert {
    condition     = one(azapi_update_resource.vgw_subnet_route_table[0].locks) == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test"
    error_message = "The update must hold the lock of the virtual network."
  }
}

run "public_ip_keeps_every_setting" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "Vpn"
    sku                               = "VpnGw1AZ"
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
    vpn_active_active_enabled         = false
    ip_configurations = {
      full = {
        public_ip = {
          name                    = "pip-full"
          resource_group_name     = "rg-ips"
          zones                   = [3, 1]
          ddos_protection_mode    = "Enabled"
          ddos_protection_plan_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/ddosProtectionPlans/ddos"
          domain_name_label       = "label"
          ip_tags                 = { RoutingPreference = "Internet" }
        }
      }
    }
  }

  assert {
    condition     = azapi_resource.vgw_public_ip["full"].parent_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ips"
    error_message = "The public IP must go to its own resource group."
  }

  assert {
    condition = jsonencode(azapi_resource.vgw_public_ip["full"].body) == jsonencode({
      extendedLocation = null
      properties = {
        ddosSettings = {
          ddosProtectionPlan = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/ddosProtectionPlans/ddos" }
          protectionMode     = "Enabled"
        }
        dnsSettings              = { domainNameLabel = "label", reverseFqdn = null }
        idleTimeoutInMinutes     = 4
        ipTags                   = [{ ipTagType = "RoutingPreference", tag = "Internet" }]
        publicIPAddressVersion   = "IPv4"
        publicIPAllocationMethod = "Static"
        publicIPPrefix           = null
      }
      sku   = { name = "Standard", tier = "Regional" }
      zones = ["1", "3"]
    })
    error_message = "The public IP body does not match its inputs."
  }
}

run "removed_public_ip_settings_are_sent_as_null" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "Vpn"
    sku                               = "VpnGw1AZ"
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
  }

  assert {
    condition     = length(azapi_resource.vgw_public_ip) == 2 && azapi_resource.vgw_public_ip["001"].ignore_null_property == false
    error_message = "Two public IPs must be created, and their empty settings must be sent."
  }

  # Azure returns the zones and the IP tags in any order. That may neither replace the public IP nor show as a change.
  assert {
    condition     = !anytrue([for ref in azapi_resource.vgw_public_ip["001"].replace_triggers_refs : strcontains(ref, "zones")]) && contains(azapi_resource.vgw_public_ip["001"].replace_triggers_refs, "sort_by(properties.ipTags || `[]`, &ipTagType)")
    error_message = "The order of the zones or the IP tags must not replace the public IP."
  }

  assert {
    condition     = azapi_resource.vgw_public_ip["001"].body.properties.ipTags == [] && azapi_resource.vgw_public_ip["001"].list_unique_id_property["properties.ipTags"] == "ipTagType"
    error_message = "No IP tags must be sent as an empty list, as Azure returns them, and tags must be compared by their type."
  }

  # Without these nulls the provider sees no change when a setting is removed, and it stays in Azure.
  assert {
    condition = alltrue([
      contains(keys(azapi_resource.vgw_public_ip["001"].body), "extendedLocation"),
      contains(keys(azapi_resource.vgw_public_ip["001"].body), "zones"),
      contains(keys(azapi_resource.vgw_public_ip["001"].body.properties), "dnsSettings"),
      contains(keys(azapi_resource.vgw_public_ip["001"].body.properties), "ipTags"),
      contains(keys(azapi_resource.vgw_public_ip["001"].body.properties), "publicIPPrefix"),
      contains(keys(azapi_resource.vgw_public_ip["001"].body.properties.ddosSettings), "ddosProtectionPlan"),
    ])
    error_message = "A setting that is not given must be sent as null."
  }
}

run "gateway_side_resources" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "Vpn"
    sku                               = "VpnGw1AZ"
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
    lock                              = { kind = "CanNotDelete" }
    diagnostic_settings_virtual_network_gateway = {
      logs = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/law" }
    }
    local_network_gateways = {
      office = {
        address_space   = ["192.168.0.0/24"]
        gateway_address = "203.0.113.10"
        bgp_settings    = { asn = 65010, bgp_peering_address = "192.168.0.1" }
      }
    }
  }

  assert {
    condition     = azapi_resource.vgw_local_network_gateway["office"].body.properties.gatewayIpAddress == "203.0.113.10" && azapi_resource.vgw_local_network_gateway["office"].body.properties.bgpSettings.asn == 65010
    error_message = "The local network gateway does not match its inputs."
  }

  assert {
    condition     = azapi_resource.vgw_local_network_gateway["office"].body.properties.bgpSettings.peerWeight == 0
    error_message = "The peer weight must be sent as Azure's default, or every plan shows a change."
  }

  assert {
    condition     = azapi_resource.vgw_lock[0].name == "lock-CanNotDelete" && azapi_resource.vgw_lock[0].body.properties.level == "CanNotDelete"
    error_message = "The lock does not match its inputs."
  }

  assert {
    condition     = one(azapi_resource.vgw_diagnostic_setting["logs"].body.properties.logs).categoryGroup == "allLogs" && one(azapi_resource.vgw_diagnostic_setting["logs"].body.properties.metrics).category == "AllMetrics"
    error_message = "The diagnostic setting must collect all logs and metrics by default."
  }
}

run "log_groups_azure_adds_are_no_change" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "Vpn"
    sku                               = "VpnGw1AZ"
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
    diagnostic_settings_virtual_network_gateway = {
      law = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/law" }
    }
  }

  assert {
    condition     = toset(azapi_resource.vgw_diagnostic_setting["law"].ignore_other_items_in_list) == toset(["properties.logs", "properties.metrics"]) && azapi_resource.vgw_diagnostic_setting["law"].list_unique_id_property["properties.logs"] == "category, categoryGroup" && azapi_resource.vgw_diagnostic_setting["law"].list_unique_id_property["properties.metrics"] == "category"
    error_message = "Azure returns every log group and metric category, also the disabled ones. Those must not show as a change."
  }
}

run "removed_settings_are_sent_as_null" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                         = "ExpressRoute"
    sku                          = "ErGw1AZ"
    subnet_address_prefix        = "10.0.0.0/27"
    subnet_creation_enabled      = true
    route_table_creation_enabled = false
    virtual_network_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test"
    diagnostic_settings_virtual_network_gateway = {
      logs = { workspace_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/law" }
    }
    local_network_gateways = {
      office = {
        address_space   = ["192.168.0.0/24"]
        gateway_address = "203.0.113.10"
      }
    }
    express_route_circuits = {
      primary = {
        id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-circuit/providers/Microsoft.Network/expressRouteCircuits/erc-test"
        peering = {
          peering_type                  = "AzurePrivatePeering"
          peer_asn                      = 65020
          primary_peer_address_prefix   = "192.168.1.0/30"
          secondary_peer_address_prefix = "192.168.2.0/30"
          vlan_id                       = 100
        }
      }
    }
  }

  # Without these nulls the provider sees no change when a setting is removed, and it stays in Azure.
  assert {
    condition = alltrue([
      azapi_resource.vgw_local_network_gateway["office"].ignore_null_property == false,
      azapi_resource.vgw_diagnostic_setting["logs"].ignore_null_property == false,
      azapi_resource.vgw_express_route_circuit_peering["primary"].ignore_null_property == false,
    ])
    error_message = "Settings that are not given must be sent as null."
  }

  assert {
    condition     = contains(keys(azapi_resource.vgw_subnet[0].body.properties), "routeTable") && azapi_resource.vgw_subnet[0].ignore_null_property == false
    error_message = "A subnet without a route table must say so, otherwise turning the route table off never detaches it."
  }
}

run "express_route_peering_keeps_its_key_out_of_the_body" {
  command = plan

  module {
    source = "./modules/virtual-network-gateway"
  }

  variables {
    type                              = "ExpressRoute"
    sku                               = "ErGw1AZ"
    subnet_creation_enabled           = false
    virtual_network_gateway_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/GatewaySubnet"
    express_route_circuits = {
      primary = {
        id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-circuit/providers/Microsoft.Network/expressRouteCircuits/erc-test"
        peering = {
          peering_type                  = "AzurePrivatePeering"
          peer_asn                      = 65020
          primary_peer_address_prefix   = "192.168.1.0/30"
          secondary_peer_address_prefix = "192.168.2.0/30"
          shared_key                    = "example"
          vlan_id                       = 100
        }
      }
    }
  }

  assert {
    condition     = azapi_resource.vgw_express_route_circuit_peering["primary"].parent_id == var.express_route_circuits["primary"].id && azapi_resource.vgw_express_route_circuit_peering["primary"].body.properties.vlanId == 100
    error_message = "The peering must be created under the given circuit."
  }

  assert {
    condition     = !can(azapi_resource.vgw_express_route_circuit_peering["primary"].body.properties.sharedKey) && length(azapi_resource.vgw_express_route_circuit_peering["primary"].sensitive_body_version) == 1
    error_message = "The shared key must only be sent in the sensitive body."
  }
}
