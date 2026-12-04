# Azure Landing Zones Platform Landing Zone Connectivity with Hub and Spoke Virtual Network

This module deploys a hub and spoke virtual network topology aligned to the Azure Landing Zones (ALZ) and Microsoft Cloud Adoption Framework (CAF) for Azure. The module is designed to be used in conjunction with the [Azure Verified Modules](https://aka.ms/AVM) initiative and is part of the [Microsoft Cloud Adoption Framework Azure Landing Zones](https://aka.ms/alz).

This module is leveraged by the [Azure Landing Zones IaC Accelerator](https://aka.ms/alz), head over there to learn more. It is part of the Azure Verified Modules for Platform Landing Zone (ALZ) set of modules.

> **Deprecation notice:** The `id` attribute on entries of the curated `virtual_networks` output (exposed by the `hub-virtual-network-mesh` submodule and consumed internally by this root module) is deprecated in favour of `resource_id` and will be removed in a future major version. New code should read `module.<name>.virtual_networks[<key>].resource_id` or use the top-level `resource_id` map output.

## Upgrading Azure Bastion

Azure Bastion now supports the `Premium` SKU through `hub_virtual_networks[*].bastion.private_only_enabled` and `hub_virtual_networks[*].bastion.session_recording_enabled`. Delivering this required upgrading the underlying `Azure/avm-res-network-bastionhost/azurerm` module from `0.6.0` to `0.9.0`, which moves the bastion host from the `azurerm` provider to the `azapi` provider and therefore changes its address in state.

Existing deployments with a bastion host must migrate state before applying, otherwise the host is destroyed and recreated, interrupting connectivity. For each hub key that has a bastion, add the following to your root configuration, apply once, then remove the blocks:

```terraform
removed {
  from = module.<your_module_name>.module.bastion_host["<hub_key>"].azurerm_bastion_host.this

  lifecycle {
    destroy = false
  }
}

import {
  id = "/subscriptions/<subscription_id>/resourceGroups/<resource_group_name>/providers/Microsoft.Network/bastionHosts/<bastion_name>"
  to = module.<your_module_name>.module.bastion_host["<hub_key>"].azapi_resource.bastion[0]
}
```

The child module sets `replace_triggers_external_values = [var.sku]` on the bastion resource. Because of [azapi#858](https://github.com/Azure/terraform-provider-azapi/issues/858), an import combined with that argument can still plan a replacement. Review the plan before applying and, if a replacement is proposed, either accept the recreate or complete the import against a copy of the child module with that argument temporarily removed.

Two other changes accompany this upgrade:

- `bastion.parent_id` is the preferred way to place the bastion host in a specific resource group. When it is unset, `bastion.resource_group_name` remains a deprecated fallback for host placement and is still honoured for the bastion public IP.
- `bastion.copy_paste_enabled` now defaults to `true`, matching the upstream module. Setting it to `false` requires the `Standard` or `Premium` SKU.

## Associating existing NSGs with generated subnets

Within a `hub_virtual_networks` entry, supply an existing NSG resource ID for the generated Bastion subnet or the default Private DNS Resolver inbound subnet:

```terraform
bastion = {
  subnet_network_security_group_id = "/subscriptions/<subscription_id>/resourceGroups/<resource_group_name>/providers/Microsoft.Network/networkSecurityGroups/<bastion_nsg_name>"
}

private_dns_resolver = {
  subnet_network_security_group_id = "/subscriptions/<subscription_id>/resourceGroups/<resource_group_name>/providers/Microsoft.Network/networkSecurityGroups/<resolver_nsg_name>"
}
```

Both IDs default to `null`, preserving the existing no-NSG configuration. Supplying an ID does not enable a disabled service or create an NSG. This module manages the subnet association, not the NSG or its rules; keep those under their existing owner. Removing an ID removes the configured association, so preserve the ID when adopting an existing subnet that must retain its NSG and review the plan before applying.

Configure all [required Bastion ingress and egress rules](https://learn.microsoft.com/azure/bastion/bastion-nsg) before attaching its NSG. Missing rules can interrupt connectivity and platform updates. Resolver rules must allow the intended DNS query traffic; review the [resolver subnet requirements](https://learn.microsoft.com/azure/dns/dns-private-resolver-overview#subnet-restrictions), and verify DNS resolution after applying.

The resolver ID applies only to the generated default inbound endpoint subnet when `enabled_resources.private_dns_resolver` and `private_dns_resolver.default_inbound_endpoint_enabled` are both `true`. For custom inbound endpoint subnets declared under `hub_virtual_network.subnets`, use the existing `network_security_group = { id = "<existing_nsg_resource_id>" }` subnet setting. This option does not configure outbound endpoint subnets.

## Configuring subnet Service Endpoints

Configure subnet Service Endpoints with the names-only `service_endpoints` set of service names:

```terraform
subnets = {
  workload = {
    name              = "workload"
    address_prefixes  = ["192.168.1.0/24"]
    service_endpoints = ["Microsoft.KeyVault", "Microsoft.Storage"]
  }
}
```

> **Deprecation notice:** The `service_endpoints_with_location` subnet field is deprecated and will be removed in a future major version. Existing values are still accepted and mapped to service names; `locations` is ignored because Azure expands service endpoint locations implicitly. Setting both fields on the same subnet fails validation.
