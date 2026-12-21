module "hub_virtual_networks" {
  source   = "Azure/avm-res-network-virtualnetwork/azurerm"
  version  = "0.23.0"
  for_each = var.hub_virtual_networks

  location      = each.value.location
  parent_id     = each.value.parent_id
  address_space = each.value.address_space
  ddos_protection_plan = each.value.ddos_protection_plan_id == null ? null : {
    id     = each.value.ddos_protection_plan_id
    enable = true
  }
  dns_servers = each.value.dns_servers == null ? null : {
    dns_servers = each.value.dns_servers
  }
  enable_telemetry        = var.enable_telemetry
  flow_timeout_in_minutes = each.value.flow_timeout_in_minutes
  ignore_body_changes = {
    virtual_networks = var.ignore_body_changes.virtual_networks
  }
  lock     = each.value.lock
  name     = each.value.name
  retry    = var.retry
  tags     = each.value.tags == null ? var.tags : each.value.tags
  timeouts = var.timeouts
}

module "hub_virtual_network_subnets" {
  source   = "Azure/avm-res-network-virtualnetwork/azurerm//modules/subnet"
  version  = "0.23.0"
  for_each = local.subnets

  name                            = each.value.name
  parent_id                       = each.value.virtual_network_id
  address_prefixes                = each.value.address_prefixes
  default_outbound_access_enabled = each.value.default_outbound_access_enabled
  delegation                      = each.value.delegation
  enable_telemetry                = var.enable_telemetry
  ignore_body_changes = {
    virtual_networks_subnets = each.value.ignore_body_changes
  }
  location                                      = var.hub_virtual_networks[each.value.virtual_network_key].location
  nat_gateway                                   = each.value.nat_gateway
  network_security_group                        = each.value.network_security_group
  private_endpoint_network_policies             = each.value.private_endpoint_network_policies
  private_link_service_network_policies_enabled = each.value.private_link_service_network_policies_enabled
  retry                                         = var.retry
  route_table                                   = each.value.route_table
  service_endpoint_policies                     = each.value.service_endpoint_policies
  service_endpoints                             = each.value.service_endpoints
  timeouts                                      = var.timeouts
}

module "hub_virtual_network_peering" {
  source   = "Azure/avm-res-network-virtualnetwork/azurerm//modules/peering"
  version  = "0.23.0"
  for_each = local.peerings

  name                         = each.value.name
  parent_id                    = each.value.parent_id
  remote_virtual_network_id    = each.value.remote_virtual_network_id
  allow_forwarded_traffic      = each.value.allow_forwarded_traffic
  allow_gateway_transit        = each.value.allow_gateway_transit
  allow_virtual_network_access = each.value.allow_virtual_network_access
  create_reverse_peering       = false
  enable_telemetry             = var.enable_telemetry
  ignore_body_changes          = var.ignore_body_changes.virtual_networks_virtual_network_peerings
  location                     = each.value.location
  retry                        = var.retry
  timeouts                     = var.timeouts
  use_remote_gateways          = each.value.use_remote_gateways
}

check "service_endpoints_with_location_locations_ignored" {
  assert {
    condition = alltrue(flatten([
      for vnet in values(var.hub_virtual_networks) : [
        for subnet in values(vnet.subnets) : [
          for endpoint in coalesce(subnet.service_endpoints_with_location, []) :
          endpoint.locations == null || try(toset(endpoint.locations) == toset(["*"]), false)
        ]
      ]
    ]))
    error_message = "`service_endpoints_with_location[*].locations` is ignored because Azure applies service endpoint locations implicitly. Migrate to `service_endpoints`."
  }
}
