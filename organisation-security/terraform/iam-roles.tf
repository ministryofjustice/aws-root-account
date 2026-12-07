############
# ReadOnly #
############
resource "aws_iam_role" "read_only" {
  name               = "ReadOnly"
  assume_role_policy = data.aws_iam_policy_document.read_only_role.json
}

data "aws_iam_policy_document" "read_only_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.root_account_id}:root"]
    }
  }
}

# Role policy attachments
resource "aws_iam_role_policy_attachment" "read_only_role" {
  role       = aws_iam_role.read_only.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

######################
# CortexPlatformRole #
######################
# Cortex Cloud registration role (C156): this account is entered as the
# organisation account in the Cortex wizard. Discovery and Organizations read
# only, at Wiz parity (decision D-64): no disk scanning, no scanner role, no
# Lambda. Member accounts get their role from module.cortex_stackset.
module "cortex_registration_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "~> 6.8"
  count   = local.cortex_registration_role_enabled ? 1 : 0

  name            = local.cortex_registration_role_name
  use_name_prefix = false
  description     = "Cortex Cloud registration role: read-only discovery and organisation enumeration"

  trust_policy_permissions = {
    CortexOutpost = {
      actions = ["sts:AssumeRole"]
      principals = [{
        type        = "AWS"
        identifiers = [local.cortex_connector.outpost_role_arn]
      }]
      condition = [{
        test     = "StringEquals"
        variable = "sts:ExternalId"
        values   = [local.cortex_connector.external_id]
      }]
    }
  }

  policies = {
    ViewOnlyAccess                 = "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"
    SecurityAudit                  = "arn:aws:iam::aws:policy/SecurityAudit"
    AWSOrganizationsReadOnlyAccess = "arn:aws:iam::aws:policy/AWSOrganizationsReadOnlyAccess"
  }

  create_inline_policy = true
  inline_policy_permissions = {
    CortexDiscoveryReadMetadata = {
      actions   = local.cortex_discovery_actions
      resources = ["*"]
    }
  }

  tags = merge(local.tags_organisation_management, { managed_by = "paloaltonetworks" })
}
