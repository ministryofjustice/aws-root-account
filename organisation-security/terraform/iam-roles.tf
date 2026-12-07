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
# organisation account in the Cortex wizard. Organizations read only, scoped
# to the target OUs and their accounts where IAM allows (policy built in
# modules/cortex-stackset). No access to this account's own resources, no disk
# scanning, no Lambda. Member accounts get their role from the StackSet.
module "cortex_registration_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "~> 6.8"
  count   = local.cortex_registration_role_created ? 1 : 0

  name            = local.cortex_registration_role_name
  use_name_prefix = false
  description     = "Cortex Cloud registration role: Organizations read, scoped to the Cortex target OUs"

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

  create_inline_policy           = true
  source_inline_policy_documents = [module.cortex_stackset[0].cortex_registration_org_policy_json]

  tags = merge(local.tags_organisation_management, { managed_by = "paloaltonetworks" })
}
