# Network security groups

Single hub that creates network security groups and associates them with subnets:

- A custom network security group (`app`) is created from `hub_virtual_networks[*].network_security_groups` and associated with a user subnet by `key`.
- A network security group with the rules Azure Bastion requires is created and associated with the `AzureBastionSubnet` by setting `bastion.network_security_group_creation_enabled = true`.

Network security groups are included in the subnet create request, so this configuration also deploys where Azure Policy denies subnets without a network security group (for example the Azure Landing Zones `Deny-Subnet-Without-Nsg` assignment).
