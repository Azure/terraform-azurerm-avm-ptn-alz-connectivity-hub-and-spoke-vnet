output "local_network_gateways" {
  description = "A curated output of the Local Network Gateways created by this module."
  value = {
    for k, v in azapi_resource.vgw_local_network_gateway : k => {
      id   = v.id
      name = v.name
    }
  }
}

output "public_ip_addresses" {
  description = "A curated output of the Public IP Addresses created by this module."
  value = {
    for k, v in azapi_resource.vgw_public_ip : k => {
      id         = v.id
      ip_address = try(v.output.properties.ipAddress, null)
      name       = v.name
    }
  }
}

output "resource_id" {
  description = "The ID of the Virtual Network Gateway."
  value       = azapi_resource.vgw.id
}

output "route_table" {
  description = "A curated output of the Route Table created by this module."
  value = {
    id   = try(azapi_resource.vgw_route_table[0].id, null)
    name = try(azapi_resource.vgw_route_table[0].name, null)

  }
}

output "subnet" {
  description = "A curated output of the GatewaySubnet created by this module."
  value = {
    id   = var.subnet_creation_enabled ? azapi_resource.vgw_subnet[0].id : var.virtual_network_gateway_subnet_id
    name = var.subnet_creation_enabled ? azapi_resource.vgw_subnet[0].name : basename(var.virtual_network_gateway_subnet_id)
  }
}

output "virtual_network_gateway" {
  description = "A curated output of the Virtual Network Gateway created by this module."
  value = {
    bgp_settings = try(azapi_resource.vgw.output.properties.bgpSettings, null)
    id           = azapi_resource.vgw.id
    name         = azapi_resource.vgw.name
  }
}

output "virtual_network_gateway_connections" {
  description = "A curated output of the Virtual Network Gateway Connections created by this module."
  value = {
    erc = {
      for k, v in azapi_resource.vgw_connection : trimprefix(k, "erc-") => {
        id   = v.id
        name = v.name
      } if substr(k, 0, 4) == "erc-"
    }
    lgw = {
      for k, v in azapi_resource.vgw_connection : trimprefix(k, "lgw-") => {
        id   = v.id
        name = v.name
      } if substr(k, 0, 4) == "lgw-"
    }
  }
}
