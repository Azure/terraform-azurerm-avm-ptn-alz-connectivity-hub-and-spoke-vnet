terraform {
  required_version = "~> 1.12"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.21"
    }
    # tflint-ignore: terraform_unused_required_providers
    modtm = {
      source  = "registry.terraform.io/azure/modtm"
      version = "~> 0.3"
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
      # Disable all optional hub resources to keep this example lightweight.
      enabled_resources = {
        firewall                              = false
        firewall_policy                       = false
        bastion                               = false
        virtual_network_gateway_express_route = false
        virtual_network_gateway_vpn           = false
        private_dns_zones                     = false
        private_dns_resolver                  = false
        dns_resolver_policy                   = false
      }
      location                  = local.resource_groups["hub_primary"].location
      default_hub_address_space = "192.168.0.0/16"
      default_parent_id         = module.resource_groups["hub_primary"].resource_id

      hub_virtual_network = {
        address_space = ["192.168.0.0/24"]

        # Configure subnet Service Endpoints using the preferred simple form.
        # Provide the service names directly - no location objects are required.
        subnets = {
          workload = {
            name              = "snet-workload"
            address_prefixes  = ["192.168.0.0/26"]
            service_endpoints = ["Microsoft.KeyVault", "Microsoft.Storage"]
          }
          # Without service endpoints, an empty list is sent to match what Azure returns.
          plain = {
            name             = "snet-plain"
            address_prefixes = ["192.168.0.64/26"]
          }
        }
      }
    }
  }
  tags = local.common_tags
}
