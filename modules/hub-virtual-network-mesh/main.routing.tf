module "hub_routing_firewall" {
  source   = "Azure/avm-res-network-routetable/azurerm"
  version  = "0.7.0"
  for_each = local.route_tables_firewall

  location                      = each.value.location
  name                          = coalesce(var.hub_virtual_networks[each.key].route_table_name_firewall, "rt-firewall-${each.key}")
  parent_id                     = var.hub_virtual_networks[each.key].parent_id
  bgp_route_propagation_enabled = true
  enable_telemetry              = var.enable_telemetry
  tags                          = each.value.tags == null ? var.tags : each.value.tags
}

resource "azapi_resource" "firewall_default" {
  for_each = local.default_route_internet

  name      = each.value.name
  parent_id = module.hub_routing_firewall[each.value.virtual_network_key].resource_id
  type      = "Microsoft.Network/routeTables/routes@2025-07-01"
  body = {
    properties = {
      addressPrefix    = each.value.address_prefix
      nextHopIpAddress = each.value.next_hop_in_ip_address
      nextHopType      = each.value.next_hop_type
    }
  }
  ignore_null_property = false
  # Azure accepts one change to a route table at a time.
  locks                  = [module.hub_routing_firewall[each.value.virtual_network_key].resource_id]
  response_export_values = []
  retry                  = var.retry

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_route.firewall_default
  to   = azapi_resource.firewall_default
}

resource "azapi_resource" "firewall_mesh" {
  for_each = local.final_route_map_firewall

  name      = each.value.name
  parent_id = module.hub_routing_firewall[each.value.virtual_network_key].resource_id
  type      = "Microsoft.Network/routeTables/routes@2025-07-01"
  body = {
    properties = {
      addressPrefix    = each.value.address_prefix
      nextHopIpAddress = each.value.next_hop_in_ip_address
      nextHopType      = each.value.next_hop_type
    }
  }
  ignore_null_property = false
  # Azure accepts one change to a route table at a time.
  locks                  = [module.hub_routing_firewall[each.value.virtual_network_key].resource_id]
  response_export_values = []
  retry                  = var.retry

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_route.firewall_mesh
  to   = azapi_resource.firewall_mesh
}

module "hub_routing_user_subnets" {
  source   = "Azure/avm-res-network-routetable/azurerm"
  version  = "0.7.0"
  for_each = local.route_tables_user_subnets

  location                      = each.value.location
  name                          = coalesce(var.hub_virtual_networks[each.key].route_table_name_user_subnets, "rt-user-subnets-${each.key}")
  parent_id                     = var.hub_virtual_networks[each.key].parent_id
  bgp_route_propagation_enabled = var.hub_virtual_networks[each.key].route_table_user_subnets_bgp_propagation_enabled
  enable_telemetry              = var.enable_telemetry
  tags                          = each.value.tags == null ? var.tags : each.value.tags
}

resource "azapi_resource" "user_subnets" {
  for_each = local.final_route_map_user_subnets

  name      = each.value.name
  parent_id = module.hub_routing_user_subnets[each.value.virtual_network_key].resource_id
  type      = "Microsoft.Network/routeTables/routes@2025-07-01"
  body = {
    properties = {
      addressPrefix    = each.value.address_prefix
      nextHopIpAddress = each.value.next_hop_in_ip_address
      nextHopType      = each.value.next_hop_type
    }
  }
  ignore_null_property = false
  # Azure accepts one change to a route table at a time.
  locks                  = [module.hub_routing_user_subnets[each.value.virtual_network_key].resource_id]
  response_export_values = []
  retry                  = var.retry

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_route.user_subnets
  to   = azapi_resource.user_subnets
}
