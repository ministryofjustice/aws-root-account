mock_provider "aws" {
  mock_data "aws_organizations_organizational_unit" {
    defaults = {
      id  = "ou-mock-00000000"
      arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-mock-00000000"
    }
  }
}

# Distinct mocked IDs so path resolution can be checked level by level.
override_data {
  target = data.aws_organizations_organizational_unit.cortex_level1["Platforms & Architecture"]
  values = { id = "ou-aaaa-11111111", arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-aaaa-11111111" }
}

override_data {
  target = data.aws_organizations_organizational_unit.cortex_level1["Technology Services"]
  values = { id = "ou-tttt-44444444", arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-tttt-44444444" }
}

override_data {
  target = data.aws_organizations_organizational_unit.cortex_level2["Platforms & Architecture/Modernisation Platform"]
  values = { id = "ou-aaaa-22222222", arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-aaaa-22222222" }
}

override_data {
  target = data.aws_organizations_organizational_unit.cortex_level3["Platforms & Architecture/Modernisation Platform/Member"]
  values = { id = "ou-aaaa-33333333", arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-aaaa-33333333" }
}

variables {
  cortex_organization_root_id = "r-abcd"
  cortex_target_ou_paths      = ["Platforms & Architecture/Modernisation Platform"]
  cortex_external_id          = "00000000-0000-0000-0000-000000000000"
  cortex_outpost_role_arn     = "arn:aws:iam::999999999999:role/gcp_saas_role"
  cortex_outpost_account_id   = "999999999999"
  cortex_kms_account_ads      = "888888888888"
}

run "pilot_defaults" {
  command = plan

  assert {
    condition = (
      aws_cloudformation_stack_set.cortex.name == "CortexCloudMemberAccountAccess" &&
      aws_cloudformation_stack_set.cortex.call_as == "DELEGATED_ADMIN" &&
      aws_cloudformation_stack_set.cortex.permission_model == "SERVICE_MANAGED" &&
      aws_cloudformation_stack_set.cortex.auto_deployment[0].enabled &&
      !aws_cloudformation_stack_set.cortex.auto_deployment[0].retain_stacks_on_account_removal
    )
    error_message = "StackSet must be service-managed via the delegated administrator with auto-deployment."
  }

  assert {
    condition = (
      keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-aaaa-22222222"] &&
      aws_cloudformation_stack_set_instance.cortex_ou["ou-aaaa-22222222"].deployment_targets[0].organizational_unit_ids == toset(["ou-aaaa-22222222"]) &&
      aws_cloudformation_stack_set_instance.cortex_ou["ou-aaaa-22222222"].stack_set_instance_region == "eu-west-2"
    )
    error_message = "A two-level OU path must resolve to the child OU ID and deploy to eu-west-2 only."
  }

  assert {
    condition = (
      aws_cloudformation_stack_set.cortex.operation_preferences[0].failure_tolerance_count == 0 &&
      aws_cloudformation_stack_set.cortex.operation_preferences[0].max_concurrent_count == 1
    )
    error_message = "Pilot rollout must tolerate zero failures, one account at a time."
  }

  assert {
    condition     = length(aws_cloudformation_stack_set.cortex.template_body) <= 51200
    error_message = "The rendered member template must fit the CloudFormation inline limit."
  }

  # Wiz parity (D-64): no ReadOnlyAccess or other vendor extras anywhere.
  assert {
    condition = (
      strcontains(aws_cloudformation_stack_set.cortex.template_body, "job-function/ViewOnlyAccess") &&
      strcontains(aws_cloudformation_stack_set.cortex.template_body, "policy/SecurityAudit") &&
      !strcontains(aws_cloudformation_stack_set.cortex.template_body, "ReadOnlyAccess") &&
      !strcontains(aws_cloudformation_stack_set.cortex.template_body, "athena:GetNamedQuery")
    )
    error_message = "Member roles must use ViewOnlyAccess + SecurityAudit, without ReadOnlyAccess or athena:GetNamedQuery."
  }

  # No Lambda, custom resource or nested StackSet; IAM only.
  assert {
    condition = alltrue([
      for r in values(jsondecode(aws_cloudformation_stack_set.cortex.template_body).Resources) :
      contains(["AWS::IAM::Role", "AWS::IAM::ManagedPolicy"], r.Type)
    ])
    error_message = "The member template may contain only IAM roles and managed policies."
  }

  assert {
    condition     = !contains(keys(jsondecode(aws_cloudformation_stack_set.cortex.template_body).Resources), "CortexPlatformScannerRole")
    error_message = "The scanner role must be absent unless registry/serverless scanning is enabled."
  }

  # Snapshot: the rendered template must equal the committed file, so any
  # template change shows as a readable diff in review.
  assert {
    condition     = aws_cloudformation_stack_set.cortex.template_body == jsonencode(jsondecode(file("${path.module}/tests/rendered-member-template.json")))
    error_message = "Rendered member template differs from tests/rendered-member-template.json. Review the change and update the snapshot."
  }

  assert {
    condition = (
      toset(keys(aws_cloudformation_stack_set.cortex.parameters)) == toset(["ExternalID", "OutpostRoleArn", "OutpostAccountId", "KmsAccountADS", "CortexPlatformRoleName"]) &&
      aws_cloudformation_stack_set.cortex.parameters["CortexPlatformRoleName"] == "CortexPlatformRole"
    )
    error_message = "Stack parameters must match the vendor parameter names, with no scanner parameters while scanning is off."
  }

  # Identifiers travel as parameters, never as template literals.
  assert {
    condition = (
      length(regexall("[0-9]{12}", aws_cloudformation_stack_set.cortex.template_body)) == 0 &&
      !strcontains(aws_cloudformation_stack_set.cortex.template_body, "00000000-0000-0000-0000-000000000000")
    )
    error_message = "Account IDs and ExternalIDs must not appear in the template body."
  }
}

run "resolves_one_level" {
  command = plan

  variables {
    cortex_target_ou_paths = ["Platforms & Architecture"]
  }

  assert {
    condition     = keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-aaaa-11111111"]
    error_message = "A one-level path must resolve to the top-level OU ID."
  }
}

run "resolves_three_levels" {
  command = plan

  variables {
    cortex_target_ou_paths = [" Platforms & Architecture / Modernisation Platform / Member "]
  }

  assert {
    condition = (
      keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-aaaa-33333333"] &&
      aws_cloudformation_stack_set_instance.cortex_ou["ou-aaaa-33333333"].deployment_targets[0].organizational_unit_ids == toset(["ou-aaaa-33333333"])
    )
    error_message = "A three-level path (with stray spaces) must resolve to the right OU ID."
  }
}

# Instances are keyed by OU ID: if the same name path resolves to a different
# OU, the instance address changes, so Terraform replaces it rather than
# hiding the change behind ignore_changes.
run "path_resolving_to_new_ou_changes_instance" {
  command = plan

  override_data {
    target = data.aws_organizations_organizational_unit.cortex_level2["Platforms & Architecture/Modernisation Platform"]
    values = { id = "ou-aaaa-99999999", arn = "arn:aws:organizations::111111111111:ou/o-abcdefghij/ou-aaaa-99999999" }
  }

  assert {
    condition = (
      keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-aaaa-99999999"] &&
      aws_cloudformation_stack_set_instance.cortex_ou["ou-aaaa-99999999"].deployment_targets[0].organizational_unit_ids == toset(["ou-aaaa-99999999"])
    )
    error_message = "A path resolving to a different OU must produce a differently keyed instance."
  }
}

run "reject_overlapping_targets" {
  command = plan
  variables {
    cortex_target_ou_paths = ["Platforms & Architecture", "Platforms & Architecture/Modernisation Platform"]
  }
  expect_failures = [var.cortex_target_ou_paths]
}

run "reject_overlapping_targets_reversed" {
  command = plan
  variables {
    cortex_target_ou_paths = ["platforms & architecture/modernisation platform/member", "Platforms & Architecture"]
  }
  expect_failures = [var.cortex_target_ou_paths]
}

run "reject_target_below_blocked" {
  command = plan
  variables {
    cortex_blocked_ou_paths = ["Platforms & Architecture"]
  }
  expect_failures = [aws_cloudformation_stack_set.cortex]
}

run "reject_target_above_blocked" {
  command = plan
  variables {
    cortex_target_ou_paths  = ["Platforms & Architecture"]
    cortex_blocked_ou_paths = ["Platforms & Architecture/Modernisation Platform"]
  }
  expect_failures = [aws_cloudformation_stack_set.cortex]
}

run "allow_sibling_of_blocked" {
  command = plan
  variables {
    cortex_target_ou_paths  = ["Technology Services"]
    cortex_blocked_ou_paths = ["Platforms & Architecture/Modernisation Platform", "Technology"]
  }
  assert {
    condition     = keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-tttt-44444444"]
    error_message = "A target outside every blocked path (including a name-prefix lookalike) must be allowed."
  }
}
run "scanner_role_when_enabled" {
  command = plan

  variables {
    cortex_registry_serverless_scanning_enabled = true
    cortex_scanner_role_arns = [
      "arn:aws:iam::999999999999:role/registry_scanner",
      "arn:aws:iam::999999999999:role/scanner_of_serverless",
    ]
  }

  assert {
    condition = (
      contains(keys(jsondecode(aws_cloudformation_stack_set.cortex.template_body).Resources), "CortexPlatformScannerRole") &&
      !strcontains(aws_cloudformation_stack_set.cortex.template_body, "ReadOnlyAccess")
    )
    error_message = "The scanner role must be created with inline ECR/Lambda reads only."
  }

  assert {
    condition     = aws_cloudformation_stack_set.cortex.template_body == jsonencode(jsondecode(file("${path.module}/tests/rendered-member-template-scanner.json")))
    error_message = "Rendered member template differs from tests/rendered-member-template-scanner.json. Review the change and update the snapshot."
  }

  assert {
    condition = (
      aws_cloudformation_stack_set.cortex.parameters["ScannerRoleArns"] == "arn:aws:iam::999999999999:role/registry_scanner,arn:aws:iam::999999999999:role/scanner_of_serverless" &&
      aws_cloudformation_stack_set.cortex.parameters["CortexPlatformScannerRoleName"] == "CortexPlatformScannerRole"
    )
    error_message = "Scanner parameters must carry the scanner ARNs and role name."
  }
}

run "reject_scanner_without_arns" {
  command = plan
  variables {
    cortex_registry_serverless_scanning_enabled = true
  }
  expect_failures = [aws_cloudformation_stack_set.cortex]
}

run "reject_blocked_ou_equal" {
  command = plan
  variables {
    cortex_blocked_ou_paths = ["platforms & architecture"]
  }
  expect_failures = [aws_cloudformation_stack_set.cortex]
}

run "reject_empty_targets" {
  command = plan
  variables {
    cortex_target_ou_paths = []
  }
  expect_failures = [aws_cloudformation_stack_set.cortex]
}

run "reject_deep_or_blank_paths" {
  command = plan
  variables {
    cortex_target_ou_paths = ["A/B/C/D", "A//B"]
  }
  expect_failures = [var.cortex_target_ou_paths]
}

run "reject_duplicate_paths" {
  command = plan
  variables {
    cortex_target_ou_paths = ["Platforms & Architecture", "platforms & architecture "]
  }
  expect_failures = [var.cortex_target_ou_paths]
}

run "reject_vendor_style_external_id" {
  command = plan
  variables {
    cortex_external_id = "not-a-uuid"
  }
  expect_failures = [var.cortex_external_id]
}

run "reject_invalid_identifiers" {
  command = plan
  variables {
    cortex_outpost_role_arn   = "arn:aws:iam::123:role/x"
    cortex_outpost_account_id = "123"
  }
  expect_failures = [var.cortex_outpost_role_arn, var.cortex_outpost_account_id]
}

# Technology Services only, as configured in organisation-security.
run "registration_policy_scoped_to_target" {
  command = plan

  variables {
    cortex_target_ou_paths = ["Technology Services"]
  }

  assert {
    condition = (
      keys(aws_cloudformation_stack_set_instance.cortex_ou) == ["ou-tttt-44444444"] &&
      aws_cloudformation_stack_set_instance.cortex_ou["ou-tttt-44444444"].deployment_targets[0].organizational_unit_ids == toset(["ou-tttt-44444444"])
    )
    error_message = "Only the Technology Services OU may be targeted."
  }

  # Wiz parity: Organizations Describe*/List* on "*", nothing else.
  assert {
    condition = jsondecode(output.cortex_registration_org_policy_json).Statement == [{
      Sid      = "OrganizationsReadOnlyWizParity"
      Effect   = "Allow"
      Action   = ["organizations:Describe*", "organizations:List*"]
      Resource = "*"
    }]
    error_message = "The registration policy must be Organizations read-only, at Wiz parity."
  }
}

run "parameter_names_scanner_off" {
  command = plan

  assert {
    condition = (
      toset(keys(local.cortex_member_template.Parameters)) == toset(["ExternalID", "OutpostRoleArn", "OutpostAccountId", "KmsAccountADS", "CortexPlatformRoleName"]) &&
      toset(keys(local.cortex_member_template.Parameters)) == toset(keys(local.cortex_template_overrides.parameters))
    )
    error_message = "Scanner-off parameter names must match the expected set."
  }
}

run "parameter_names_scanner_on" {
  command = plan

  variables {
    cortex_registry_serverless_scanning_enabled = true
    cortex_scanner_role_arns                    = ["arn:aws:iam::999999999999:role/registry_scanner"]
  }

  assert {
    condition = (
      toset(keys(local.cortex_member_template.Parameters)) == toset(["ExternalID", "OutpostRoleArn", "OutpostAccountId", "KmsAccountADS", "CortexPlatformRoleName", "CortexPlatformScannerRoleName", "ScannerRoleArns"]) &&
      toset(keys(local.cortex_member_template.Parameters)) == toset(keys(local.cortex_template_overrides.parameters)) &&
      toset(keys(aws_cloudformation_stack_set.cortex.parameters)) == toset(keys(local.cortex_member_template.Parameters))
    )
    error_message = "Scanner-on parameter names must match the expected set and the supplied values."
  }
}

# The equality precondition compares parameter attributes, not just names:
# the HCL template with NoEcho dropped from ExternalID must not equal the
# expected template.
run "equality_detects_parameter_attribute_change" {
  command = plan

  assert {
    condition = (
      jsonencode(local.cortex_member_template) == jsonencode(local.cortex_expected_template) &&
      jsonencode(merge(local.cortex_member_template, {
        Parameters = merge(local.cortex_member_template.Parameters, {
          ExternalID = { for k, v in local.cortex_member_template.Parameters.ExternalID : k => v if k != "NoEcho" }
        })
      })) != jsonencode(local.cortex_expected_template)
    )
    error_message = "Dropping NoEcho from ExternalID must break the template equality check."
  }
}
