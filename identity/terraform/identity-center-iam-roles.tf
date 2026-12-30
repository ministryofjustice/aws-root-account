#########################################
# ModernisationPlatformSSOAdministrator #
#########################################
resource "aws_iam_role" "modernisation_platform_sso_administrator" {
  name               = "ModernisationPlatformSSOAdministrator"
  assume_role_policy = data.aws_iam_policy_document.modernisation_platform_sso_administrator.json
}

data "aws_iam_policy_document" "modernisation_platform_sso_administrator" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type = "AWS"
      identifiers = [
        "arn:aws:iam::${data.terraform_remote_state.management_account.outputs.identity_center_dependencies.organisation_account_ids.modernisation_platform}:root",
        "arn:aws:iam::${coalesce(local.modernisation_platform_accounts.sprinkler_id...)}:role/github-actions"
      ]
    }
  }
}

# Role policy attachments
resource "aws_iam_role_policy_attachment" "modernisation_platform_sso_administrator" {
  role       = aws_iam_role.modernisation_platform_sso_administrator.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSOMemberAccountAdministrator"
}

resource "aws_iam_role_policy_attachment" "modernisation_platform_sso_administrator_custom" {
  role       = aws_iam_role.modernisation_platform_sso_administrator.name
  policy_arn = aws_iam_policy.sso_administrator_policy.arn
}

#########################################
# ModernisationPlatformSSOReadOnly #
#########################################
resource "aws_iam_role" "modernisation_platform_sso_readonly" {
  name               = "ModernisationPlatformSSOReadOnly"
  assume_role_policy = data.aws_iam_policy_document.modernisation_platform_sso_readonly.json
}

resource "aws_iam_policy" "modernisation_platform_sso_readonly_additional" {
  name   = "ModernisationPlatformSSOReadOnlyAdditional"
  policy = data.aws_iam_policy_document.modernisation_platform_sso_readonly_additional.json
}

data "aws_iam_policy_document" "modernisation_platform_sso_readonly" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "ForAnyValue:StringLike"
      values   = ["${data.aws_organizations_organization.root.id}/*/${data.terraform_remote_state.management_account.outputs.identity_center_dependencies.modernisation_platform_ou_id}/*"]
      variable = "aws:PrincipalOrgPaths"
    }
  }
}

data "aws_iam_policy_document" "modernisation_platform_sso_readonly_additional" {
  statement {
    effect  = "Allow"
    actions = ["identitystore:Get*"]

    resources = ["arn:aws:identitystore::${data.aws_caller_identity.current.account_id}:identitystore/*"]
  }
}

# Role policy attachments
resource "aws_iam_role_policy_attachment" "modernisation_platform_sso_readonly" {
  role       = aws_iam_role.modernisation_platform_sso_readonly.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSOReadOnly"
}

resource "aws_iam_role_policy_attachment" "modernisation_platform_ssodirectory_readonly" {
  role       = aws_iam_role.modernisation_platform_sso_readonly.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSODirectoryReadOnly"
}

resource "aws_iam_role_policy_attachment" "modernisation_platform_ssodirectory_readonly_additional" {
  role       = aws_iam_role.modernisation_platform_sso_readonly.name
  policy_arn = aws_iam_policy.modernisation_platform_sso_readonly_additional.arn
}

########################################################
# ModernisationPlatformSSOApplicationAssignment        #
########################################################

# provider "aws" {
#   alias = "sso-application-assignment"
#
#   assume_role {
#     role_arn = "arn:aws:iam::<management-account-id>:role/ModernisationPlatformSSOApplicationAssignment"
#     tags = {
#       ApplicationAccount = data.aws_caller_identity.original_session.account_id
#     }
#   }
# }

resource "aws_iam_role" "modernisation_platform_sso_application_assignment" {
  name               = "ModernisationPlatformSSOApplicationAssignment"
  assume_role_policy = data.aws_iam_policy_document.modernisation_platform_sso_application_assignment.json
}

data "aws_iam_policy_document" "modernisation_platform_sso_application_assignment" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "ForAnyValue:StringLike"
      values   = ["${data.aws_organizations_organization.root.id}/*/${data.terraform_remote_state.management_account.outputs.identity_center_dependencies.modernisation_platform_ou_id}/*"]
      variable = "aws:PrincipalOrgPaths"
    }

    condition {
      test = "StringEquals"
      values = [
        local.modernisation_platform_accounts.integration_hub_file_transfer_development_id,
        local.modernisation_platform_accounts.integration_hub_file_transfer_test_id,
        local.modernisation_platform_accounts.integration_hub_file_transfer_production_id
      ]
      variable = "aws:PrincipalAccount"
    }

    condition {
      test     = "StringEquals"
      values   = ["&{aws:PrincipalAccount}"]
      variable = "aws:RequestTag/ApplicationAccount"
    }

    condition {
      test     = "ForAllValues:StringEquals"
      values   = ["ApplicationAccount"]
      variable = "aws:TagKeys"
    }
  }

  statement {
    effect  = "Allow"
    actions = ["sts:TagSession"]

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "ForAnyValue:StringLike"
      values   = ["${data.aws_organizations_organization.root.id}/*/${data.terraform_remote_state.management_account.outputs.identity_center_dependencies.modernisation_platform_ou_id}/*"]
      variable = "aws:PrincipalOrgPaths"
    }

    condition {
      test = "StringEquals"
      values = [
        local.modernisation_platform_accounts.integration_hub_file_transfer_development_id,
        local.modernisation_platform_accounts.integration_hub_file_transfer_test_id,
        local.modernisation_platform_accounts.integration_hub_file_transfer_production_id
      ]
      variable = "aws:PrincipalAccount"
    }

    condition {
      test     = "StringEquals"
      values   = ["&{aws:PrincipalAccount}"]
      variable = "aws:RequestTag/ApplicationAccount"
    }

    condition {
      test     = "ForAllValues:StringEquals"
      values   = ["ApplicationAccount"]
      variable = "aws:TagKeys"
    }
  }
}

resource "aws_iam_role_policy_attachment" "modernisation_platform_sso_application_assignment" {
  role       = aws_iam_role.modernisation_platform_sso_application_assignment.name
  policy_arn = aws_iam_policy.modernisation_platform_sso_application_assignment.arn
}

##########################################
# AnalyticalPlatformIdentityCenterRole   #
##########################################

data "aws_iam_policy_document" "analytical_platform_identity_center_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type = "AWS"
      identifiers = [
        "arn:aws:iam::${local.accounts.active_only["analytical-platform-data-production"]}:role/prod_control_panel_api20210906102154527600000001",
        "arn:aws:iam::${local.accounts.active_only["analytical-platform-development"]}:role/dev_control_panel_api20230420142935268800000001"
      ]
    }
  }
}

data "aws_iam_policy_document" "analytical_platform_identity_center" {
  #checkov:skip=CKV_AWS_158:Won't implement

  statement {
    effect = "Allow"
    actions = [
      "identitystore:CreateGroup",
      "identitystore:CreateGroupMembership",
      "identitystore:CreateUser",
      "identitystore:DeleteGroup",
      "identitystore:DeleteGroupMembership",
      "identitystore:DeleteUser",
      "identitystore:DescribeGroup",
      "identitystore:DescribeGroupMembership",
      "identitystore:ListGroupMemberships",
      "identitystore:ListGroups",
      "identitystore:ListUsers",
      "identitystore:DescribeUser",
      "identitystore:GetUserId",
      "identitystore:GetGroupId",
      "identitystore:UpdateGroup",
      "identitystore:GetGroupMembershipId",
      "identitystore:UpdateUser",
    ]
    resources = [
      "arn:aws:identitystore::${data.aws_caller_identity.current.account_id}:identitystore/*",
      "arn:aws:identitystore:::user/*",
      "arn:aws:identitystore:::group/*",
      "arn:aws:identitystore:::membership/*"
    ]
  }

  statement {
    effect = "Allow"
    actions = [
      "sso:ListInstances",
    ]
    resources = [
      "arn:aws:sso:::instance/*"
    ]
  }
}

resource "aws_iam_policy" "analytical_platform_identity_center" {
  name   = "AnalyticalPlatformIdentityCenter"
  policy = data.aws_iam_policy_document.analytical_platform_identity_center.json
}

resource "aws_iam_role" "analytical_platform_identity_center" {
  name               = "AnalyticalPlatformIdentityCenter"
  assume_role_policy = data.aws_iam_policy_document.analytical_platform_identity_center_assume_role.json
}

resource "aws_iam_role_policy_attachment" "analytical_platform_identity_center" {
  role       = aws_iam_role.analytical_platform_identity_center.name
  policy_arn = aws_iam_policy.analytical_platform_identity_center.arn
}

#########################################
# ContainerPlatformSSOAdministrator #
#########################################
resource "aws_iam_role" "container_platform_sso_administrator" {
  name               = "ContainerPlatformSSOAdministrator"
  assume_role_policy = data.aws_iam_policy_document.container_platform_sso_administrator.json
}

data "aws_iam_policy_document" "container_platform_sso_administrator" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type = "AWS"
      identifiers = [
        "arn:aws:iam::${local.accounts.active_only["cloud-platform-live"]}:root",
      ]
    }
  }
}

# Role policy attachments

resource "aws_iam_role_policy_attachment" "container_platform_sso_administrator_custom" {
  role       = aws_iam_role.container_platform_sso_administrator.name
  policy_arn = aws_iam_policy.sso_administrator_policy.arn
}

resource "aws_iam_role_policy_attachment" "container_platform_sso_administrator" {
  role       = aws_iam_role.container_platform_sso_administrator.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSOMemberAccountAdministrator"
}


#########################################
# ContainerPlatformSSOReadOnly #
#########################################
resource "aws_iam_role" "container_platform_sso_readonly" {
  name               = "ContainerPlatformSSOReadOnly"
  assume_role_policy = data.aws_iam_policy_document.container_platform_sso_readonly.json
}

resource "aws_iam_policy" "container_platform_sso_readonly_additional" {
  name   = "ContainerPlatformSSOReadOnlyAdditional"
  policy = data.aws_iam_policy_document.container_platform_sso_readonly_additional.json
}

data "aws_iam_policy_document" "container_platform_sso_readonly" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type = "AWS"
      identifiers = [
        "arn:aws:iam::${local.accounts.active_only["cloud-platform-live"]}:root",
      ]
    }
  }
}

data "aws_iam_policy_document" "container_platform_sso_readonly_additional" {
  statement {
    effect  = "Allow"
    actions = ["identitystore:Get*"]

    resources = ["arn:aws:identitystore::${data.aws_caller_identity.current.account_id}:identitystore/*"]
  }
}

# Role policy attachments
resource "aws_iam_role_policy_attachment" "container_platform_sso_readonly" {
  role       = aws_iam_role.container_platform_sso_readonly.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSOReadOnly"
}

resource "aws_iam_role_policy_attachment" "container_platform_ssodirectory_readonly" {
  role       = aws_iam_role.container_platform_sso_readonly.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSSODirectoryReadOnly"
}

resource "aws_iam_role_policy_attachment" "container_platform_ssodirectory_readonly_additional" {
  role       = aws_iam_role.container_platform_sso_readonly.name
  policy_arn = aws_iam_policy.container_platform_sso_readonly_additional.arn
}
