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
      condition     = filesha256(local.cortex_reference_path) == local.cortex_reference_sha256
      error_message = "cortex-aws-member.sanitised.json differs from the reviewed vendor reference. Review the change with upstream-check/sanitise.py and update cortex_reference_sha256."
    }
    precondition {
      condition     = local.cortex_reference_clean
      error_message = "cortex-aws-member.sanitised.json contains a 12-digit number, URL, signature or UUID. Re-sanitise it with upstream-check/sanitise.py; never commit identifiers."
    }
    precondition {
      condition     = toset(keys(local.cortex_member_template.Parameters)) == toset(keys(local.cortex_template_overrides.parameters))
      error_message = "The HCL template's parameter names differ from cortex_template_overrides.parameters."
    }
    precondition {
      condition     = toset(keys(local.cortex_parameters)) == toset(keys(local.cortex_member_template.Parameters))
      error_message = "Stack parameter values do not match the template's parameter names. Every template parameter needs a value and every value a parameter."
    }
    precondition {
      condition     = jsonencode(local.cortex_member_template) == jsonencode(local.cortex_expected_template)
      error_message = "The HCL template differs from the sanitised vendor reference with cortex_template_overrides applied. Record the difference in cortex_template_overrides or correct the HCL."
    }
    precondition {
      condition     = length(var.cortex_target_ou_paths) > 0
      error_message = "No target OU paths. The caller should not create this module until at least one OU is listed."
    }
    precondition {
      condition     = length(local.cortex_blocked_targets) == 0
      error_message = "A target OU path is blocked (cortex_blocked_ou_paths). Remove it from the targets or get approval and unblock it."
    }
    precondition {
      condition     = !var.cortex_registration_org_wide_read || (length(var.cortex_blocked_ou_paths) > 0 && alltrue([for path in var.cortex_blocked_ou_paths : length(split("/", path)) == 1]))
      error_message = "Organisation-wide registration read needs at least one blocked path, and every blocked path must be a top-level OU, so the Deny covers it."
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
