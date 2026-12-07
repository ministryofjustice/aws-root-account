output "cortex_stackset_id" {
  value       = aws_cloudformation_stack_set.cortex.stack_set_id
  description = "StackSet identifier; not evidence that every target account is healthy."
}

output "cortex_stackset_name" {
  value       = aws_cloudformation_stack_set.cortex.name
  description = "StackSet name, for list-stack-instances and imports."
}

output "cortex_target_ou_paths" {
  value       = keys(local.cortex_target_ou_ids)
  description = "Normalised OU name paths deployed to."
}

output "cortex_platform_role_name" {
  value       = var.cortex_platform_role_name
  description = "Role each stack instance creates for Cortex to assume."
}

output "cortex_scanner_role_name" {
  value       = var.cortex_registry_serverless_scanning_enabled ? var.cortex_scanner_role_name : null
  description = "Scanner role name; null while registry/serverless scanning is disabled."
}

output "cortex_discovery_policy_json" {
  value       = jsonencode(local.cortex_discovery_policy)
  description = "Discovery policy document, reused by the management-account role."
}

output "cortex_reviewed_vendor_template" {
  value = {
    file            = local.cortex_vendor_template_file
    sha256          = local.cortex_vendor_template_sha256
    module_versions = local.cortex_vendor_module_versions
  }
  description = "Vendor template the policies were derived from."
}

output "cortex_registration_org_policy_json" {
  value       = jsonencode(local.cortex_registration_org_policy)
  description = "Organizations read policy for the registration role, scoped to the target OUs and their accounts where IAM allows."
}
