resource "azapi_resource" "vgw_subnet" {
  count = var.subnet_creation_enabled ? 1 : 0

  name      = "GatewaySubnet"
  parent_id = var.virtual_network_id
  type      = "Microsoft.Network/virtualNetworks/subnets@2025-07-01"
  body = {
    properties = {
      addressPrefixes                   = [var.subnet_address_prefix]
      privateEndpointNetworkPolicies    = "Disabled"
      privateLinkServiceNetworkPolicies = "Enabled"
      routeTable                        = var.route_table_creation_enabled ? { id = azapi_resource.vgw_route_table[0].id } : null
    }
  }
  ignore_null_property = false
  # Azure accepts one change to a virtual network at a time.
  locks                  = [var.virtual_network_id]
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
  from = azurerm_subnet.vgw
  to   = azapi_resource.vgw_subnet
}

resource "azapi_resource" "vgw_route_table" {
  count = var.route_table_creation_enabled ? 1 : 0

  location  = var.location
  name      = coalesce(var.route_table_name, "rt-${var.name}")
  parent_id = "${local.resource_group_id_prefix}${coalesce(var.route_table_resource_group_name, local.resource_group_name)}"
  type      = "Microsoft.Network/routeTables@2025-07-01"
  body = {
    properties = {
      disableBgpRoutePropagation = !var.route_table_bgp_route_propagation_enabled
      routes                     = []
    }
  }
  # Routes are created outside this module. The provider sends the live routes back on update, because a
  # request without them would delete them.
  ignore_body_changes    = ["properties.routes"]
  response_export_values = []
  retry                  = var.retry
  tags                   = merge(var.tags, var.route_table_tags)

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    ignore_changes = [body.properties.routes]
  }
}

moved {
  from = azurerm_route_table.vgw
  to   = azapi_resource.vgw_route_table
}

# A subnet created by this module gets its route table in its own body.
resource "azapi_update_resource" "vgw_subnet_route_table" {
  count = var.route_table_creation_enabled && !var.subnet_creation_enabled ? 1 : 0

  resource_id = var.virtual_network_gateway_subnet_id
  type        = "Microsoft.Network/virtualNetworks/subnets@2025-07-01"
  body = {
    properties = {
      routeTable = {
        id = azapi_resource.vgw_route_table[0].id
      }
    }
  }
  # Azure accepts one change to a virtual network at a time.
  locks                  = [join("/", slice(split("/", var.virtual_network_gateway_subnet_id), 0, 9))]
  response_export_values = []
  retry                  = var.retry

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

# The association is a property of the subnet. It is left in place and taken over by the resources above.
removed {
  from = azurerm_subnet_route_table_association.vgw

  lifecycle {
    destroy = false
  }
}

resource "azapi_resource" "vgw_public_ip" {
  for_each = local.azurerm_public_ip

  location             = var.location
  name                 = each.value.name
  parent_id            = "${local.resource_group_id_prefix}${coalesce(each.value.resource_group_name, local.resource_group_name)}"
  type                 = "Microsoft.Network/publicIPAddresses@2025-07-01"
  body                 = local.public_ip_bodies[each.key]
  ignore_null_property = false
  list_unique_id_property = {
    "properties.ipTags" = "ipTagType"
  }
  # The zones are checked below instead: Azure returns them in any order.
  replace_triggers_refs = [
    "extendedLocation.name",
    "sort_by(properties.ipTags || `[]`, &ipTagType)",
    "properties.publicIPAddressVersion",
    "properties.publicIPPrefix.id",
    "sku.name",
    "sku.tier",
  ]
  response_export_values = ["properties.ipAddress"]
  retry                  = var.retry
  tags                   = merge(var.tags, each.value.tags)

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    # Azure returns the zones in any order, which would show as a change in every plan.
    ignore_changes = [body.zones]

    postcondition {
      condition     = length(coalesce(each.value.zones, [])) == 0 || toset([for zone in coalesce(try(self.body.zones, null), []) : tostring(zone)]) == toset([for zone in coalesce(each.value.zones, []) : tostring(zone)])
      error_message = "The zones of a public IP cannot change in place. To replace the address, which gives it a new IP and cuts the connections that use it, run Terraform with `-replace` for this resource."
    }
  }
}

moved {
  from = azurerm_public_ip.vgw
  to   = azapi_resource.vgw_public_ip
}

resource "azapi_resource" "vgw" {
  location  = var.location
  name      = var.name
  parent_id = var.parent_id
  type      = "Microsoft.Network/virtualNetworkGateways@2024-07-01"
  body = {
    extendedLocation = local.extended_location
    properties       = local.virtual_network_gateway_properties_filtered
  }
  response_export_values = ["properties.bgpSettings"]
  retry                  = var.retry
  tags                   = var.tags

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    precondition {
      condition     = var.vpn_active_active_enabled == true && var.type == "Vpn" ? length(local.azurerm_virtual_network_gateway.ip_configuration) > 1 : true
      error_message = "An active-active gateway requires at least two IP configurations."
    }
  }
}

resource "azapi_resource" "vgw_diagnostic_setting" {
  for_each = var.diagnostic_settings_virtual_network_gateway

  name      = each.value.name != null ? each.value.name : "diag-${var.name}"
  parent_id = azapi_resource.vgw.id
  type      = "Microsoft.Insights/diagnosticSettings@2021-05-01-preview"
  body = {
    properties = {
      eventHubAuthorizationRuleId = each.value.event_hub_authorization_rule_resource_id
      eventHubName                = each.value.event_hub_name
      logAnalyticsDestinationType = each.value.log_analytics_destination_type
      logs = concat(
        [for category in sort(each.value.log_categories) : { category = category, categoryGroup = null, enabled = true }],
        [for group in sort(each.value.log_groups) : { category = null, categoryGroup = group, enabled = true }],
      )
      marketplacePartnerId = each.value.marketplace_partner_resource_id
      metrics              = [for category in sort(each.value.metric_categories) : { category = category, enabled = true }]
      storageAccountId     = each.value.storage_account_resource_id
      workspaceId          = each.value.workspace_resource_id
    }
  }
  ignore_null_property = false
  # Azure returns every log group and metric category, also the disabled ones.
  ignore_other_items_in_list = ["properties.logs", "properties.metrics"]
  list_unique_id_property = {
    "properties.logs"    = "category, categoryGroup"
    "properties.metrics" = "category"
  }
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
  from = azurerm_monitor_diagnostic_setting.vgw
  to   = azapi_resource.vgw_diagnostic_setting
}

# Handle migration from azurerm_virtual_network_gateway to azapi_resource
moved {
  from = azurerm_virtual_network_gateway.vgw
  to   = azapi_resource.vgw
}

resource "azapi_resource" "vgw_lock" {
  count = var.lock != null ? 1 : 0

  name      = coalesce(var.lock.name, "lock-${var.lock.kind}")
  parent_id = azapi_resource.vgw.id
  type      = "Microsoft.Authorization/locks@2020-05-01"
  body = {
    properties = {
      level = var.lock.kind
      notes = var.lock.kind == "CanNotDelete" ? "Cannot delete the resource or its child resources." : "Cannot delete or modify the resource or its child resources."
    }
  }
  response_export_values = []
  retry                  = var.retry

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  # Create the lock last and remove it first.
  depends_on = [time_sleep.vgw_lock_removal]
}

moved {
  from = azurerm_management_lock.vgw
  to   = azapi_resource.vgw_lock
}

# Azure enforces a deleted lock for a few seconds more. This pause is destroyed after the lock and before the
# resources it protects.
resource "time_sleep" "vgw_lock_removal" {
  count = var.lock != null ? 1 : 0

  destroy_duration = "30s"
  triggers = {
    virtual_network_gateway_id = azapi_resource.vgw.id
  }

  depends_on = [azapi_resource.vgw_diagnostic_setting]
}

resource "azapi_resource" "vgw_local_network_gateway" {
  for_each = local.azurerm_local_network_gateway

  location  = var.location
  name      = coalesce(each.value.name, "lgw-${var.name}-${each.key}")
  parent_id = "${local.resource_group_id_prefix}${coalesce(each.value.resource_group_name, local.resource_group_name)}"
  type      = "Microsoft.Network/localNetworkGateways@2025-07-01"
  body = {
    properties = {
      bgpSettings = each.value.bgp_settings == null ? null : {
        asn               = each.value.bgp_settings.asn
        bgpPeeringAddress = each.value.bgp_settings.bgp_peering_address
        peerWeight        = coalesce(each.value.bgp_settings.peer_weight, 0)
      }
      fqdn             = each.value.gateway_fqdn
      gatewayIpAddress = each.value.gateway_address
      localNetworkAddressSpace = {
        addressPrefixes = coalesce(each.value.address_space, [])
      }
    }
  }
  ignore_null_property   = false
  response_export_values = []
  retry                  = var.retry
  tags                   = merge(var.tags, each.value.tags)

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_local_network_gateway.vgw
  to   = azapi_resource.vgw_local_network_gateway
}

resource "azapi_resource" "vgw_connection" {
  for_each = local.azurerm_virtual_network_gateway_connection

  location  = var.location
  name      = coalesce(each.value.name, "con-${var.name}-${each.key}")
  parent_id = local.virtual_network_gateway_connection_parent_ids[each.key]
  type      = "Microsoft.Network/connections@2024-07-01"
  body = {
    properties = local.virtual_network_gateway_connection_properties[each.key]
  }
  replace_triggers_refs = [
    "properties.connectionType",
    "properties.peer.id",
    "properties.virtualNetworkGateway1.id",
    "properties.virtualNetworkGateway2.id",
  ]
  response_export_values = []
  retry                  = var.retry
  sensitive_body = {
    properties = local.virtual_network_gateway_connection_sensitive_properties[each.key]
  }
  sensitive_body_version = local.virtual_network_gateway_connection_sensitive_versions[each.key]
  tags                   = merge(var.tags, each.value.tags)

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_virtual_network_gateway_connection.vgw
  to   = azapi_resource.vgw_connection
}

resource "azapi_resource" "vgw_express_route_circuit_peering" {
  for_each = local.azurerm_express_route_circuit_peering

  name      = each.value.peering_type
  parent_id = var.express_route_circuits[each.key].id
  type      = "Microsoft.Network/expressRouteCircuits/peerings@2025-07-01"
  body = {
    properties = {
      microsoftPeeringConfig = each.value.microsoft_peering_config == null ? null : {
        advertisedCommunities    = each.value.microsoft_peering_config.advertised_communities
        advertisedPublicPrefixes = each.value.microsoft_peering_config.advertised_public_prefixes
        customerASN              = each.value.microsoft_peering_config.customer_asn
        routingRegistryName      = each.value.microsoft_peering_config.routing_registry_name
      }
      peerASN                    = each.value.peer_asn
      peeringType                = each.value.peering_type
      primaryPeerAddressPrefix   = each.value.primary_peer_address_prefix
      routeFilter                = each.value.route_filter_id == null ? null : { id = each.value.route_filter_id }
      secondaryPeerAddressPrefix = each.value.secondary_peer_address_prefix
      state                      = each.value.ipv4_enabled ? "Enabled" : "Disabled"
      vlanId                     = each.value.vlan_id
    }
  }
  ignore_null_property   = false
  response_export_values = []
  retry                  = var.retry
  sensitive_body = {
    properties = local.express_route_circuit_peering_sensitive_properties[each.key]
  }
  sensitive_body_version = local.express_route_circuit_peering_sensitive_versions[each.key]

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }
}

moved {
  from = azurerm_express_route_circuit_peering.vgw
  to   = azapi_resource.vgw_express_route_circuit_peering
}
