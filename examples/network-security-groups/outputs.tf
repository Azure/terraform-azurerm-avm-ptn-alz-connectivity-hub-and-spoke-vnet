output "network_security_group_resource_ids" {
  description = "The resource IDs of the network security groups created by the module."
  value       = module.test.network_security_group_resource_ids
}

output "virtual_network_resource_ids" {
  description = "The resource IDs of the hub virtual networks."
  value       = module.test.virtual_network_resource_ids
}
