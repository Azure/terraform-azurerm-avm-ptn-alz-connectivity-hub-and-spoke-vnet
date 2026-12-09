locals {
  # Network security groups defined in each hub's `network_security_groups` map.
  network_security_groups_user = merge([
    for hub_key, hub in var.hub_virtual_networks : {
      for nsg_key, nsg in hub.network_security_groups : "${hub_key}-${nsg_key}" => {
        name           = nsg.name
        location       = hub.location
        parent_id      = coalesce(nsg.parent_id, hub.default_parent_id, hub.hub_virtual_network.parent_id)
        security_rules = nsg.security_rules
        tags           = nsg.tags == null ? var.tags : nsg.tags
      }
    }
  ]...)

  # The optional Azure Bastion network security group with the rules documented at
  # https://learn.microsoft.com/azure/bastion/bastion-nsg
  network_security_groups_bastion = {
    for hub_key, hub in var.hub_virtual_networks : "${hub_key}-bastion-default" => {
      name           = coalesce(hub.bastion.network_security_group_name, local.default_names[hub_key].bastion_network_security_group_name)
      location       = hub.location
      parent_id      = coalesce(hub.bastion.network_security_group_parent_id, hub.bastion.parent_id, hub.default_parent_id, hub.hub_virtual_network.parent_id)
      security_rules = local.bastion_network_security_group_rules[hub_key]
      tags           = hub.bastion.network_security_group_tags == null ? var.tags : hub.bastion.network_security_group_tags
    } if local.bastions_enabled[hub_key] && hub.bastion.network_security_group_creation_enabled
  }

  network_security_groups = merge(local.network_security_groups_user, local.network_security_groups_bastion)

  # IDs that are only known once the network security group and all of its rules exist.
  network_security_group_ids = { for key, value in terraform_data.network_security_group_ready : key => value.output }

  bastion_network_security_group_rules = {
    for hub_key, hub in var.hub_virtual_networks : hub_key => merge(
      hub.bastion.private_only_enabled ? {} : {
        allow_https_inbound = {
          name                       = "AllowHttpsInbound"
          access                     = "Allow"
          direction                  = "Inbound"
          priority                   = 120
          protocol                   = "Tcp"
          source_address_prefix      = "Internet"
          source_port_range          = "*"
          destination_address_prefix = "*"
          destination_port_range     = "443"
        }
      },
      {
        allow_gateway_manager_inbound = {
          name                       = "AllowGatewayManagerInbound"
          access                     = "Allow"
          direction                  = "Inbound"
          priority                   = 130
          protocol                   = "Tcp"
          source_address_prefix      = "GatewayManager"
          source_port_range          = "*"
          destination_address_prefix = "*"
          destination_port_range     = "443"
        }
        allow_azure_load_balancer_inbound = {
          name                       = "AllowAzureLoadBalancerInbound"
          access                     = "Allow"
          direction                  = "Inbound"
          priority                   = 140
          protocol                   = "Tcp"
          source_address_prefix      = "AzureLoadBalancer"
          source_port_range          = "*"
          destination_address_prefix = "*"
          destination_port_range     = "443"
        }
        allow_bastion_host_communication_inbound = {
          name                       = "AllowBastionHostCommunication"
          access                     = "Allow"
          direction                  = "Inbound"
          priority                   = 150
          protocol                   = "*"
          source_address_prefix      = "VirtualNetwork"
          source_port_range          = "*"
          destination_address_prefix = "VirtualNetwork"
          destination_port_ranges    = ["8080", "5701"]
        }
        allow_ssh_rdp_outbound = {
          name                       = "AllowSshRdpOutbound"
          access                     = "Allow"
          direction                  = "Outbound"
          priority                   = 100
          protocol                   = "*"
          source_address_prefix      = "*"
          source_port_range          = "*"
          destination_address_prefix = "VirtualNetwork"
          destination_port_ranges    = hub.bastion.network_security_group_outbound_ports
        }
        allow_azure_cloud_outbound = {
          name                       = "AllowAzureCloudOutbound"
          access                     = "Allow"
          direction                  = "Outbound"
          priority                   = 110
          protocol                   = "Tcp"
          source_address_prefix      = "*"
          source_port_range          = "*"
          destination_address_prefix = "AzureCloud"
          destination_port_range     = "443"
        }
        allow_bastion_communication_outbound = {
          name                       = "AllowBastionCommunication"
          access                     = "Allow"
          direction                  = "Outbound"
          priority                   = 120
          protocol                   = "*"
          source_address_prefix      = "VirtualNetwork"
          source_port_range          = "*"
          destination_address_prefix = "VirtualNetwork"
          destination_port_ranges    = ["8080", "5701"]
        }
        allow_http_outbound = {
          name                       = "AllowHttpOutbound"
          access                     = "Allow"
          direction                  = "Outbound"
          priority                   = 130
          protocol                   = "*"
          source_address_prefix      = "*"
          source_port_range          = "*"
          destination_address_prefix = "Internet"
          destination_port_range     = "80"
        }
      }
    )
  }

  # Network security group to associate with the module-generated AzureBastionSubnet, or null.
  # Whether an association exists is decided from configuration only, so it is known during plan.
  bastion_network_security_group_associations = {
    for hub_key, hub in var.hub_virtual_networks : hub_key => (
      hub.bastion.network_security_group_creation_enabled ? { id = try(local.network_security_group_ids["${hub_key}-bastion-default"], null) } : (
        hub.bastion.network_security_group == null ? null : {
          id = hub.bastion.network_security_group.key != null ? try(local.network_security_group_ids["${hub_key}-${hub.bastion.network_security_group.key}"], null) : hub.bastion.network_security_group.id
        }
      )
    )
  }

  # User subnets with `network_security_group.key` resolved to an ID. Subnets that set `id` or no
  # network security group are passed through unchanged.
  hub_user_subnets = {
    for hub_key, hub in var.hub_virtual_networks : hub_key => {
      for subnet_key, subnet in hub.hub_virtual_network.subnets : subnet_key => merge(subnet, {
        network_security_group = subnet.network_security_group == null ? null : {
          id = subnet.network_security_group.key != null ? try(local.network_security_group_ids["${hub_key}-${subnet.network_security_group.key}"], null) : subnet.network_security_group.id
        }
      })
    }
  }
}
