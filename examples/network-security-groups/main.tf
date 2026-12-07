terraform {
  required_version = "~> 1.12"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.21"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "random_string" "suffix" {
  length  = 4
  numeric = true
  special = false
  upper   = false
}

locals {
  common_tags = {
    created_by  = "terraform"
    project     = "Azure Landing Zones"
    owner       = "avm"
    environment = "demo"
  }
  resource_groups = {
    hub_primary = {
      name     = "rg-hub-primary-${random_string.suffix.result}"
      location = "swedencentral"
    }
  }
}

module "resource_groups" {
  source   = "Azure/avm-res-resources-resourcegroup/azurerm"
  version  = "0.2.0"
  for_each = local.resource_groups

  location         = each.value.location
  name             = each.value.name
  enable_telemetry = var.enable_telemetry
  tags             = local.common_tags
}

# This is the module call
module "test" {
  source = "../../"

  location         = var.location
  enable_telemetry = var.enable_telemetry
  hub_and_spoke_networks_settings = {
    enabled_resources = {
      ddos_protection_plan = false
    }
  }
  hub_virtual_networks = {
    primary = {
      enabled_resources = {
        virtual_network_gateway_express_route = false
        virtual_network_gateway_vpn           = false
        bastion                               = true
        firewall                              = false
        firewall_policy                       = false
        private_dns_zones                     = false
        private_dns_resolver                  = false
      }
      location                  = local.resource_groups["hub_primary"].location
      default_hub_address_space = "192.168.0.0/16"
      default_parent_id         = module.resource_groups["hub_primary"].resource_id

      # Network security groups created by the module for this hub.
      # Subnets reference them by key with `network_security_group = { key = "<key>" }`.
      network_security_groups = {
        app = {
          name = "nsg-app-${random_string.suffix.result}"
          security_rules = {
            allow_https_from_vnet = {
              name                       = "Allow-Https-From-VNet"
              access                     = "Allow"
              direction                  = "Inbound"
              priority                   = 200
              protocol                   = "Tcp"
              source_address_prefix      = "VirtualNetwork"
              source_port_range          = "*"
              destination_address_prefix = "VirtualNetwork"
              destination_port_range     = "443"
            }
          }
        }
      }

      hub_virtual_network = {
        subnets = {
          app = {
            name                   = "snet-app"
            address_prefixes       = ["192.168.10.0/24"]
            network_security_group = { key = "app" }
          }
        }
      }

      # Create a network security group with the rules Azure Bastion requires
      # and associate it with the AzureBastionSubnet.
      bastion = {
        network_security_group_creation_enabled = true
      }
    }
  }
  tags = local.common_tags
}
