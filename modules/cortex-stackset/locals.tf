locals {
  # Reviewed vendor source. The vendor file is NOT committed: it is generated per
  # tenant and contains Palo Alto account IDs, a default ExternalID and a signed
  # upload URL. Policies below are derived from it by hand; see README.md.
  cortex_vendor_template_file   = "connectors_aws_cf-d922867cb8ff46449c0dae1d4d7f3f83-1796133266.yml"
  cortex_vendor_template_sha256 = "68c5c071651f1fe68a626e6e885b6170ccb7f0d033427fd2163bec9a5f9a8967"
  cortex_vendor_module_versions = {
    "ADS-agentless_disk_scanning"     = "1.1.12"
    "DISCOVERY-assets_discovery"      = "1.2.0"
    "BASE-base_organization"          = "1.7.0"
    "OUTPOST_SCANNER-outpost_scanner" = "1.3.6"
    "REGISTRY-registry_scanning"      = "1.0.8"
    "SERVERLESS-serverless_scanning"  = "1.2.6"
  }
  cortex_reviewed_version = "DISCOVERY-1.2.0_ADS-1.1.12"

  # OU name paths -> OU IDs, resolved by data.tf at plan time. Keys are the
  # normalised name paths, so for_each keys are known before IDs are read.
  cortex_ou_segments = {
    for path in var.cortex_target_ou_paths :
    join("/", [for name in split("/", path) : trimspace(name)]) => [for name in split("/", path) : trimspace(name)]
  }

  cortex_ou_level1 = toset([for path, names in local.cortex_ou_segments : names[0]])

  cortex_ou_level2 = {
    for prefix in distinct([
      for path, names in local.cortex_ou_segments : join("/", slice(names, 0, 2)) if length(names) >= 2
    ]) : prefix => { parent = split("/", prefix)[0], name = split("/", prefix)[1] }
  }

  cortex_ou_level3 = {
    for path, names in local.cortex_ou_segments :
    path => { parent = join("/", slice(names, 0, 2)), name = names[2] } if length(names) == 3
  }

  cortex_ou_ids_by_path = merge(
    { for name, ou in data.aws_organizations_organizational_unit.cortex_level1 : name => ou.id },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level2 : path => ou.id },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level3 : path => ou.id },
  )

  cortex_target_ou_ids = { for path in keys(local.cortex_ou_segments) : path => local.cortex_ou_ids_by_path[path] }

  cortex_ou_arns_by_path = merge(
    { for name, ou in data.aws_organizations_organizational_unit.cortex_level1 : name => ou.arn },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level2 : path => ou.arn },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level3 : path => ou.arn },
  )

  # Target OUs and everything below them: the only OUs and accounts the
  # registration role may describe or list.
  cortex_scoped_ou_arns = distinct(concat(
    [for path in keys(local.cortex_ou_segments) : local.cortex_ou_arns_by_path[path]],
    flatten([for path, d in data.aws_organizations_organizational_unit_descendant_organizational_units.cortex_target : d.children[*].arn]),
  ))
  cortex_scoped_account_arns = distinct(flatten([
    for path, d in data.aws_organizations_organizational_unit_descendant_accounts.cortex_target : d.accounts[*].arn
  ]))

  # Organizations read for the registration role, scoped as far as IAM allows
  # (Service Authorization Reference for AWS Organizations):
  # - DescribeOrganization, ListRoots, ListAccounts take no resource: org-wide.
  # - ListChildren and ListOrganizationalUnitsForParent on the root show the
  #   top-level OUs, which Cortex needs to reach the target OU.
  # - Everything else is limited to the target OUs, their child OUs and their
  #   accounts. Accounts that join later are added on the next apply.
  cortex_registration_org_statements = [
    {
      Sid      = "OrganisationWideNoResourceScoping"
      Effect   = "Allow"
      Action   = ["organizations:DescribeOrganization", "organizations:ListAccounts", "organizations:ListRoots"]
      Resource = "*"
    },
    {
      Sid      = "WalkFromRootToTargetOUs"
      Effect   = "Allow"
      Action   = ["organizations:ListChildren", "organizations:ListOrganizationalUnitsForParent"]
      Resource = concat([var.cortex_organization_root_arn], local.cortex_scoped_ou_arns)
    },
    {
      Sid      = "TargetOUsOnly"
      Effect   = "Allow"
      Action   = ["organizations:DescribeOrganizationalUnit", "organizations:ListAccountsForParent", "organizations:ListParents", "organizations:ListTagsForResource"]
      Resource = local.cortex_scoped_ou_arns
    },
    {
      Sid      = "TargetAccountsOnly"
      Effect   = "Allow"
      Action   = ["organizations:DescribeAccount", "organizations:ListParents", "organizations:ListTagsForResource"]
      Resource = local.cortex_scoped_account_arns
    },
  ]

  cortex_registration_org_policy = {
    Version   = "2012-10-17"
    Statement = [for statement in local.cortex_registration_org_statements : statement if statement.Resource == "*" || length(statement.Resource) > 0]
  }

  cortex_blocked_paths = [
    for path in var.cortex_blocked_ou_paths : lower(join("/", [for name in split("/", path) : trimspace(name)]))
  ]

  cortex_blocked_targets = [
    for path in keys(local.cortex_ou_segments) : path
    if anytrue([for blocked in local.cortex_blocked_paths : lower(path) == blocked || startswith(lower(path), "${blocked}/")])
  ]

  # Stack parameters. Identifiers and ExternalIDs are passed as NoEcho
  # parameters so they never appear in the template body.
  cortex_parameters = merge(
    {
      ExternalID       = var.cortex_external_id
      OutpostRoleArn   = var.cortex_outpost_role_arn
      OutpostAccountId = var.cortex_outpost_account_id
      KmsAccountADS    = var.cortex_kms_account_ads
      PlatformRoleName = var.cortex_platform_role_name
    },
    var.cortex_registry_serverless_scanning_enabled ? {
      ScannerExternalID = coalesce(var.cortex_scanner_external_id, var.cortex_external_id)
      ScannerRoleArns   = join(",", var.cortex_scanner_role_arns)
      ScannerRoleName   = var.cortex_scanner_role_name
    } : {}
  )

  # Discovery: the vendor DISCOVERY module (1.2.0) read-only actions, minus
  # athena:GetNamedQuery (query text; Wiz does not have it). Shared with the
  # management-account role.
  cortex_discovery_policy = jsondecode(file("${path.module}/policies/cortex-discovery.json"))

  # Managed baseline at Wiz parity (decision D-64): ViewOnlyAccess + SecurityAudit,
  # instead of the vendor's ReadOnlyAccess, AmazonSQSReadOnlyAccess,
  # AmazonMemoryDBReadOnlyAccess and AWSOrganizationsReadOnlyAccess.
  cortex_member_managed_policy_arns = [
    { "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/job-function/ViewOnlyAccess" },
    { "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/SecurityAudit" },
  ]

  cortex_managed_by_tag = [{ Key = "managed_by", Value = "paloaltonetworks" }]

  # Agentless disk scanning (ADS 1.1.12), statement for statement as the vendor
  # template, with Palo Alto account IDs as parameters instead of literals.
  # Every write is scoped to managed_by=paloaltonetworks resources or to EC2 KMS
  # grants (Wiz parity per the 2 Dec review).
  cortex_ads_policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ModifySnapshotAttribute"
        Effect   = "Allow"
        Action   = ["ec2:ModifySnapshotAttribute"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = {
          StringEquals = {
            "ec2:Add/userId"             = { Ref = "OutpostAccountId" }
            "ec2:ResourceTag/managed_by" = "paloaltonetworks"
          }
        }
      },
      {
        Sid       = "DeleteSnapshot"
        Effect    = "Allow"
        Action    = ["ec2:DeleteSnapshot"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = { StringEquals = { "ec2:ResourceTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid       = "TagSnapshot"
        Effect    = "Allow"
        Action    = ["ec2:CreateTags"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = { StringEquals = { "ec2:CreateAction" = ["CreateSnapshot", "CopySnapshot", "CreateSnapshots", "CopyImage"] } }
      },
      {
        Sid      = "CreateSnapshotAccessVolume"
        Effect   = "Allow"
        Action   = ["ec2:CreateSnapshot"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:volume/*" }]
      },
      {
        Sid       = "CreateSnapshot"
        Effect    = "Allow"
        Action    = ["ec2:CreateSnapshot"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = { StringEquals = { "aws:RequestTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid       = "CopySnapshotSource"
        Effect    = "Allow"
        Action    = ["ec2:CopySnapshot"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/snap-*" }]
        Condition = { StringEquals = { "aws:ResourceTag/managed_by" = "paloaltonetworks" } }
      },
      {
        # Fn::Join, not Fn::Sub, so the IAM policy variable $${*} is kept literally.
        Sid       = "CopySnapshotDestination"
        Effect    = "Allow"
        Action    = ["ec2:CopySnapshot"]
        Resource  = [{ "Fn::Join" = ["", ["arn:", { Ref = "AWS::Partition" }, ":ec2:*::snapshot/$${*}"]] }]
        Condition = { StringEquals = { "aws:RequestTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid      = "DescribeSnapshots"
        Effect   = "Allow"
        Action   = ["ec2:DescribeSnapshots"]
        Resource = "*"
      },
      {
        Sid       = "DescribeAndGenerateKeyWithoutPlaintext"
        Effect    = "Allow"
        Action    = ["kms:DescribeKey", "kms:GenerateDataKeyWithoutPlaintext"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:$${KmsAccountADS}:key/*" }]
        Condition = { StringLike = { "kms:ViaService" = "ec2.*.amazonaws.com" } }
      },
      {
        Sid      = "TargetKeyGrant"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:*:key/*" }]
        Condition = {
          StringLike                  = { "kms:ViaService" = "ec2.*.amazonaws.com" }
          Bool                        = { "kms:GrantIsForAWSResource" = "true" }
          "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Decrypt", "Encrypt"] }
        }
      },
      {
        Sid      = "ScanningKeyGrant"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:$${KmsAccountADS}:key/*" }]
        Condition = {
          StringLike                  = { "kms:ViaService" = "ec2.*.amazonaws.com" }
          Bool                        = { "kms:GrantIsForAWSResource" = "true" }
          "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Encrypt"] }
        }
      },
      {
        Sid    = "CreateSnapshotsAccessInstanceAndVolume"
        Effect = "Allow"
        Action = ["ec2:CreateSnapshots"]
        Resource = [
          { "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:instance/*" },
          { "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:volume/*" },
        ]
      },
      {
        Sid       = "CreateSnapshotsAccessSnapshot"
        Effect    = "Allow"
        Action    = ["ec2:CreateSnapshots"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = { StringEquals = { "aws:RequestTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid      = "CopyImageAccessImage"
        Effect   = "Allow"
        Action   = ["ec2:CopyImage"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*" }]
      },
      {
        Sid       = "CopyImageAccessSnapshot"
        Effect    = "Allow"
        Action    = ["ec2:CopyImage"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*" }]
        Condition = { StringEquals = { "aws:RequestTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid      = "DescribeImages"
        Effect   = "Allow"
        Action   = ["ec2:DescribeImages"]
        Resource = "*"
      },
      {
        Sid       = "DeregisterImage"
        Effect    = "Allow"
        Action    = ["ec2:DeregisterImage"]
        Resource  = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*" }]
        Condition = { StringEquals = { "ec2:ResourceTag/managed_by" = "paloaltonetworks" } }
      },
      {
        Sid      = "TagImages"
        Effect   = "Allow"
        Action   = ["ec2:CreateTags"]
        Resource = [{ "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*" }]
        Condition = {
          StringEquals = {
            "ec2:CreateAction"          = ["CopyImage"]
            "aws:RequestTag/managed_by" = "paloaltonetworks"
          }
        }
      },
    ]
  }

  # Scanner role: ECR image and Lambda code reads only. The vendor template also
  # attaches ReadOnlyAccess here; that is deliberately omitted.
  cortex_scanner_resources = {
    CortexPlatformScannerRole = {
      Type = "AWS::IAM::Role"
      Properties = {
        RoleName = { Ref = "ScannerRoleName" }
        AssumeRolePolicyDocument = {
          Version = "2012-10-17"
          Statement = [{
            Effect    = "Allow"
            Principal = { AWS = { Ref = "ScannerRoleArns" } }
            Action    = "sts:AssumeRole"
            Condition = { StringEquals = { "sts:ExternalId" = { Ref = "ScannerExternalID" } } }
          }]
        }
        Policies = [
          {
            PolicyName = "ECRAccessPolicy"
            PolicyDocument = {
              Version = "2012-10-17"
              Statement = [{
                Sid      = "ECRAccessSid"
                Effect   = "Allow"
                Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:GetAuthorizationToken"]
                Resource = "*"
              }]
            }
          },
          {
            PolicyName = "LAMBDAAccessPolicy"
            PolicyDocument = {
              Version = "2012-10-17"
              Statement = [{
                Sid      = "LAMBDAAccessSid"
                Effect   = "Allow"
                Action   = ["lambda:GetFunction", "lambda:GetFunctionConfiguration", "lambda:GetLayerVersion"]
                Resource = "*"
              }]
            }
          },
        ]
        Tags = local.cortex_managed_by_tag
      }
    }
  }

  cortex_scanner_parameters = {
    ScannerExternalID = { Type = "String", NoEcho = true, MinLength = 1, Description = "ExternalID for the scanner role" }
    ScannerRoleArns   = { Type = "CommaDelimitedList", Description = "identifiers.ScannerRoleArn from the Cortex setup JSON" }
    ScannerRoleName   = { Type = "String", AllowedPattern = "[-_a-zA-Z0-9]+", Description = "Scanner role name entered in Cortex" }
  }

  # Member-account template. IAM only: no Lambda, no custom resource, no nested
  # StackSet, no outer stack.
  cortex_member_template = {
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Cortex Cloud member-account access (discovery + disk scanning), reviewed ${local.cortex_reviewed_version}"
    Parameters = merge(
      {
        ExternalID       = { Type = "String", NoEcho = true, MinLength = 1, Description = "ExternalID entered in the Cortex onboarding wizard" }
        OutpostRoleArn   = { Type = "String", Description = "identifiers.OutpostRoleArn from the Cortex setup JSON" }
        OutpostAccountId = { Type = "String", NoEcho = true, AllowedPattern = "[0-9]{12}", Description = "identifiers.OutpostAccountId" }
        KmsAccountADS    = { Type = "String", NoEcho = true, AllowedPattern = "[0-9]{12}", Description = "identifiers.KmsAccountADS" }
        PlatformRoleName = { Type = "String", AllowedPattern = "[-_a-zA-Z0-9]+", Description = "Platform role name entered in Cortex" }
      },
      var.cortex_registry_serverless_scanning_enabled ? local.cortex_scanner_parameters : {}
    )
    Resources = merge(
      {
        CortexDISCOVERYPolicy = {
          Type = "AWS::IAM::ManagedPolicy"
          Properties = {
            ManagedPolicyName = "Cortex-DISCOVERY-Policy"
            Description       = "Cortex Cloud asset discovery (read-only metadata)"
            PolicyDocument    = local.cortex_discovery_policy
          }
        }
        CortexADSPolicy = {
          Type = "AWS::IAM::ManagedPolicy"
          Properties = {
            ManagedPolicyName = "Cortex-ADS-Policy"
            Description       = "Cortex Cloud agentless disk scanning (tag-scoped snapshots, EC2 KMS grants)"
            PolicyDocument    = local.cortex_ads_policy
          }
        }
        CortexPlatformRole = {
          Type = "AWS::IAM::Role"
          Properties = {
            RoleName = { Ref = "PlatformRoleName" }
            ManagedPolicyArns = concat(local.cortex_member_managed_policy_arns, [
              { Ref = "CortexADSPolicy" },
              { Ref = "CortexDISCOVERYPolicy" },
            ])
            AssumeRolePolicyDocument = {
              Version = "2012-10-17"
              Statement = [{
                Effect    = "Allow"
                Principal = { AWS = [{ Ref = "OutpostRoleArn" }] }
                Action    = "sts:AssumeRole"
                Condition = { StringEquals = { "sts:ExternalId" = { Ref = "ExternalID" } } }
              }]
            }
            Tags = local.cortex_managed_by_tag
          }
        }
      },
      var.cortex_registry_serverless_scanning_enabled ? local.cortex_scanner_resources : {}
    )
    Outputs = {
      CortexPlatformRoleArn = {
        Description = "Role ARN to enter in Cortex for this account"
        Value       = { "Fn::GetAtt" = ["CortexPlatformRole", "Arn"] }
      }
    }
  }
}
