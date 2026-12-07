resource "aws_cloudformation_stack_set" "cortex" {
  name             = var.cortex_stackset_name
  description      = "Cortex Cloud member-account access; reviewed template ${local.cortex_reviewed_version}"
  call_as          = "DELEGATED_ADMIN"
  permission_model = "SERVICE_MANAGED"
  capabilities     = ["CAPABILITY_NAMED_IAM"]

  template_body = jsonencode(local.cortex_member_template)
  parameters    = local.cortex_parameters
  tags          = var.cortex_tags

  auto_deployment {
    enabled                          = true
    retain_stacks_on_account_removal = var.cortex_retain_on_account_removal
  }

  managed_execution {
    active = true
  }

  operation_preferences {
    failure_tolerance_count = var.cortex_failure_tolerance_count
    max_concurrent_count    = var.cortex_max_concurrent_count
    region_concurrency_type = "PARALLEL"
  }

  lifecycle {
    precondition {
      condition     = length(var.cortex_target_ou_paths) > 0
      error_message = "No target OU paths. The caller should not create this module until at least one OU is listed."
    }
    precondition {
      condition     = length(local.cortex_blocked_targets) == 0
      error_message = "A target OU path is blocked (cortex_blocked_ou_paths). Remove it from the targets or get approval and unblock it."
    }
    precondition {
      condition     = !var.cortex_registry_serverless_scanning_enabled || length(var.cortex_scanner_role_arns) > 0
      error_message = "Registry/serverless scanning needs identifiers.ScannerRoleArn in cortex_scanner_role_arns."
    }
    precondition {
      condition     = length(jsonencode(local.cortex_member_template)) <= 51200
      error_message = "Template exceeds the template_body limit; publish it to S3 and use template_url."
    }
    precondition {
      condition     = length(regexall("[0-9]{12}", jsonencode(local.cortex_member_template))) == 0
      error_message = "The template body contains a 12-digit literal. Pass account IDs as parameters."
    }
  }
}
