# One deployment target per OU, keyed by the resolved OU ID (as wiz-stackset),
# so adding or removing an OU creates or destroys only that OU's instance, and
# a name path that resolves to a different OU replaces the instance instead of
# being hidden by ignore_changes below.
resource "aws_cloudformation_stack_set_instance" "cortex_ou" {
  for_each = local.cortex_target_ous_by_id

  call_as                   = "DELEGATED_ADMIN"
  stack_set_name            = aws_cloudformation_stack_set.cortex.name
  stack_set_instance_region = var.cortex_deployment_region
  retain_stack              = var.cortex_retain_on_target_destroy

  deployment_targets {
    organizational_unit_ids = [each.key]
  }

  operation_preferences {
    concurrency_mode        = var.cortex_concurrency_mode
    failure_tolerance_count = var.cortex_failure_tolerance_count
    max_concurrent_count    = var.cortex_max_concurrent_count
    region_concurrency_type = "PARALLEL"
  }

  timeouts {
    create = "6h"
    update = "6h"
    delete = "6h"
  }

  # As wiz-stackset: the provider does not read deployment_targets back, and its
  # update call for operation_preferences does not support OU targets.
  lifecycle {
    ignore_changes = [deployment_targets, operation_preferences]
  }
}
