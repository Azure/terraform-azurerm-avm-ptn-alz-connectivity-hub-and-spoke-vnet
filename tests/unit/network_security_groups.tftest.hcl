# Tests for Azure/Azure-Landing-Zones#380: network security group creation and association.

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
  location         = "eastus"
}

# A subnet must not set both `id` and `key`.
run "subnet_nsg_id_and_key_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name                   = "snet-app"
              address_prefixes       = ["10.0.2.0/24"]
              network_security_group = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-existing", key = "app" }
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# A subnet must set one of `id` or `key`.
run "subnet_nsg_without_id_or_key_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name                   = "snet-app"
              address_prefixes       = ["10.0.2.0/24"]
              network_security_group = {}
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# A subnet `key` must exist in the same hub's map.
run "subnet_nsg_unknown_key_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name                   = "snet-app"
              address_prefixes       = ["10.0.2.0/24"]
              network_security_group = { key = "missing" }
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# GatewaySubnet must not get a network security group.
run "nsg_on_gateway_subnet_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            gw = {
              name                   = "GatewaySubnet"
              address_prefixes       = ["10.0.2.0/27"]
              network_security_group = { key = "app" }
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# AzureFirewallSubnet must not get a network security group.
run "nsg_on_firewall_subnet_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            fw = {
              name                   = "AzureFirewallSubnet"
              address_prefixes       = ["10.0.2.0/26"]
              network_security_group = { key = "app" }
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# The key `bastion-default` is reserved for the built-in Bastion network security group.
run "reserved_nsg_key_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          bastion-default = { name = "nsg-clash" }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name             = "snet-app"
              address_prefixes = ["10.0.2.0/24"]
            }
          }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# Bastion `id` and built-in creation are mutually exclusive.
run "bastion_nsg_id_with_creation_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name             = "snet-app"
              address_prefixes = ["10.0.2.0/24"]
            }
          }
        }
        bastion = {
          network_security_group                  = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-existing" }
          network_security_group_creation_enabled = true
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# A Bastion `key` must exist in the same hub's map.
run "bastion_nsg_unknown_key_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name             = "snet-app"
              address_prefixes = ["10.0.2.0/24"]
            }
          }
        }
        bastion = {
          network_security_group = { key = "missing" }
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# A `bastion` subnet override and Bastion NSG settings must not be combined.
run "bastion_override_with_bastion_nsg_rejected" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            bastion = {
              name                   = "AzureBastionSubnet"
              address_prefixes       = ["10.0.1.0/26"]
              network_security_group = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-existing" }
            }
          }
        }
        bastion = {
          network_security_group_creation_enabled = true
        }
      }
    }
  }

  expect_failures = [
    var.hub_virtual_networks,
  ]
}

# Default behaviour is unchanged: nothing is created or associated unless opted in.
run "defaults_create_no_network_security_groups" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name             = "snet-app"
              address_prefixes = ["10.0.2.0/24"]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = length(local.network_security_groups) == 0
    error_message = "No network security group may be created by default."
  }

  assert {
    condition     = local.bastion_network_security_group_associations["primary"] == null
    error_message = "The Bastion subnet must not get a network security group by default."
  }

  assert {
    condition     = local.hub_user_subnets["primary"]["app"].network_security_group == null
    error_message = "User subnets without a network security group must stay without one."
  }
}

# Existing `id` associations, `key` resolution and the built-in Bastion network security group.
run "nsg_created_and_associated" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        network_security_groups = {
          app = {
            name = "nsg-app"
            security_rules = {
              deny_internet_inbound = {
                name                       = "DenyInternetInbound"
                access                     = "Deny"
                direction                  = "Inbound"
                priority                   = 4000
                protocol                   = "*"
                source_address_prefix      = "Internet"
                source_port_range          = "*"
                destination_address_prefix = "*"
                destination_port_range     = "*"
              }
            }
          }
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name                   = "snet-app"
              address_prefixes       = ["10.0.2.0/24"]
              network_security_group = { key = "app" }
            }
            existing = {
              name                   = "snet-existing"
              address_prefixes       = ["10.0.3.0/24"]
              network_security_group = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-existing" }
            }
          }
        }
        bastion = {
          network_security_group_creation_enabled = true
        }
      }
    }
  }

  assert {
    condition     = toset(keys(local.network_security_groups)) == toset(["primary-app", "primary-bastion-default"])
    error_message = "The hub network security group and the Bastion network security group must be created."
  }

  assert {
    condition     = local.hub_user_subnets["primary"]["existing"].network_security_group.id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test/providers/Microsoft.Network/networkSecurityGroups/nsg-existing"
    error_message = "An existing network security group ID must be passed through unchanged."
  }

  assert {
    condition     = local.hub_user_subnets["primary"]["app"].network_security_group != null
    error_message = "A subnet that sets `key` must be associated with a network security group."
  }

  assert {
    condition     = local.bastion_network_security_group_associations["primary"] != null
    error_message = "The Bastion subnet must be associated with the created network security group."
  }

  assert {
    condition     = local.network_security_groups["primary-bastion-default"].name == "nsg-bas-hub-westeurope-001"
    error_message = "The Bastion network security group must use the default naming convention."
  }

  assert {
    condition     = length(local.bastion_network_security_group_rules["primary"]) == 8
    error_message = "A public Bastion must get all eight documented rules."
  }

  assert {
    condition     = local.network_security_groups["primary-app"].parent_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
    error_message = "Network security groups must default to the hub's default_parent_id."
  }
}

# A private-only Bastion has no inbound traffic from the Internet.
run "private_only_bastion_has_no_internet_inbound_rule" {
  command = plan

  variables {
    hub_virtual_networks = {
      primary = {
        location          = "westeurope"
        default_parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-hub-test"
        enabled_resources = {
          firewall                              = false
          firewall_policy                       = false
          virtual_network_gateway_express_route = false
          virtual_network_gateway_vpn           = false
          private_dns_zones                     = false
          private_dns_resolver                  = false
          dns_resolver_policy                   = false
        }
        hub_virtual_network = {
          route_table_firewall_enabled     = false
          route_table_user_subnets_enabled = false
          subnets = {
            app = {
              name             = "snet-app"
              address_prefixes = ["10.0.2.0/24"]
            }
          }
        }
        bastion = {
          sku                                     = "Premium"
          private_only_enabled                    = true
          network_security_group_creation_enabled = true
        }
      }
    }
  }

  assert {
    condition     = !contains(keys(local.bastion_network_security_group_rules["primary"]), "allow_https_inbound")
    error_message = "A private-only Bastion must not allow HTTPS from the Internet."
  }

  assert {
    condition     = length(local.bastion_network_security_group_rules["primary"]) == 7
    error_message = "A private-only Bastion must get the seven remaining documented rules."
  }
}
