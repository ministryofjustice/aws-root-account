locals {
  # Original vendor file, as received from Palo Alto (not committed: it holds
  # Palo Alto account IDs, a default ExternalID and a signed upload URL).
  cortex_vendor_template_file   = "connectors_aws_cf-d922867cb8ff46449c0dae1d4d7f3f83-1796133266.yml"
  cortex_vendor_template_sha256 = "68c5c071651f1fe68a626e6e885b6170ccb7f0d033427fd2163bec9a5f9a8967"
  cortex_vendor_module_versions = {
    "ADS-agentless_disk_scanning"     = "1.1.12"
    "BASE-base_organization"          = "1.7.0"
    "DISCOVERY-assets_discovery"      = "1.2.0"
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

  # Stack instances are keyed by OU ID, so a path resolving to another OU
  # replaces the instance.
  cortex_target_ous_by_id = { for path, id in local.cortex_target_ou_ids : id => path }

  cortex_ou_arns_by_path = merge(
    { for name, ou in data.aws_organizations_organizational_unit.cortex_level1 : name => ou.arn },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level2 : path => ou.arn },
    { for path, ou in data.aws_organizations_organizational_unit.cortex_level3 : path => ou.arn },
  )

  # Ancestors of nested targets (every resolved OU on the way down that is not
  # itself a target): needed only to walk from the root to the target.
  cortex_ancestor_ou_arns = [
    for path, arn in local.cortex_ou_arns_by_path : arn if !contains(keys(local.cortex_ou_segments), path)
  ]

  # Target OUs and everything below them: the only OUs and accounts the
  # registration role may describe or list.
  cortex_scoped_ou_arns = distinct(concat(
    [for path in keys(local.cortex_ou_segments) : local.cortex_ou_arns_by_path[path]],
    flatten([for path, d in data.aws_organizations_organizational_unit_descendant_organizational_units.cortex_target : d.children[*].arn]),
  ))
  cortex_scoped_account_arns = distinct(flatten([
    for path, d in data.aws_organizations_organizational_unit_descendant_accounts.cortex_target : d.accounts[*].arn
  ]))

  # Organisation-wide read (cortex_registration_org_wide_read): wildcard OU and
  # account ARNs built from the root ARN, so nothing grows with the number of
  # accounts, and an explicit Deny on the blocked OUs, their child OUs and
  # their accounts. Blocked paths must be top-level OUs in this mode.
  cortex_blocked_top_level = var.cortex_registration_org_wide_read ? toset([
    for path in var.cortex_blocked_ou_paths : trimspace(path)
  ]) : toset([])
  cortex_org_arn_parts    = regex("^(arn:aws:organizations::[0-9]{12}):root/(o-[a-z0-9]{10,32})/", var.cortex_organization_root_arn)
  cortex_all_ou_arns      = ["${local.cortex_org_arn_parts[0]}:ou/${local.cortex_org_arn_parts[1]}/ou-*"]
  cortex_all_account_arns = ["${local.cortex_org_arn_parts[0]}:account/${local.cortex_org_arn_parts[1]}/*"]
  cortex_blocked_arns = distinct(concat(
    [for name, ou in data.aws_organizations_organizational_unit.cortex_blocked : ou.arn],
    flatten([for name, d in data.aws_organizations_organizational_unit_descendant_organizational_units.cortex_blocked : d.children[*].arn]),
    flatten([for name, d in data.aws_organizations_organizational_unit_descendant_accounts.cortex_blocked : d.accounts[*].arn]),
  ))

  # Organizations read for the registration role, scoped as far as IAM allows
  # (Service Authorization Reference for AWS Organizations):
  # - DescribeOrganization, ListRoots, ListAccounts take no resource: org-wide.
  # - ListChildren and ListOrganizationalUnitsForParent on the root and on any
  #   ancestor OUs of a nested target show the OUs on the way down, which
  #   Cortex needs to reach the target OU.
  # - Everything else is limited to the target OUs, their child OUs and their
  #   accounts, including which SCPs apply to them (ListPoliciesForTarget).
  #   Accounts that join later are added on the next apply.
  # In organisation-wide mode the scoped statements are replaced by the
  # wildcard ones and the Deny; empty statements are dropped below.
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
      Resource = var.cortex_registration_org_wide_read ? [] : concat([var.cortex_organization_root_arn], local.cortex_ancestor_ou_arns, local.cortex_scoped_ou_arns)
    },
    {
      Sid      = "TargetOUsOnly"
      Effect   = "Allow"
      Action   = ["organizations:DescribeOrganizationalUnit", "organizations:ListAccountsForParent", "organizations:ListParents", "organizations:ListPoliciesForTarget", "organizations:ListTagsForResource"]
      Resource = var.cortex_registration_org_wide_read ? [] : local.cortex_scoped_ou_arns
    },
    {
      Sid      = "TargetAccountsOnly"
      Effect   = "Allow"
      Action   = ["organizations:DescribeAccount", "organizations:ListParents", "organizations:ListPoliciesForTarget", "organizations:ListTagsForResource"]
      Resource = var.cortex_registration_org_wide_read ? [] : local.cortex_scoped_account_arns
    },
    {
      Sid      = "WalkAllOUs"
      Effect   = "Allow"
      Action   = ["organizations:ListChildren", "organizations:ListOrganizationalUnitsForParent"]
      Resource = var.cortex_registration_org_wide_read ? concat([var.cortex_organization_root_arn], local.cortex_all_ou_arns) : []
    },
    {
      Sid      = "AllOUs"
      Effect   = "Allow"
      Action   = ["organizations:DescribeOrganizationalUnit", "organizations:ListAccountsForParent", "organizations:ListParents", "organizations:ListPoliciesForTarget", "organizations:ListTagsForResource"]
      Resource = var.cortex_registration_org_wide_read ? local.cortex_all_ou_arns : []
    },
    {
      Sid      = "AllAccounts"
      Effect   = "Allow"
      Action   = ["organizations:DescribeAccount", "organizations:ListParents", "organizations:ListPoliciesForTarget", "organizations:ListTagsForResource"]
      Resource = var.cortex_registration_org_wide_read ? local.cortex_all_account_arns : []
    },
    {
      Sid    = "DenyBlockedOUs"
      Effect = "Deny"
      Action = [
        "organizations:DescribeAccount", "organizations:DescribeOrganizationalUnit", "organizations:ListAccountsForParent", "organizations:ListChildren",
        "organizations:ListOrganizationalUnitsForParent", "organizations:ListParents", "organizations:ListPoliciesForTarget", "organizations:ListTagsForResource",
      ]
      Resource = local.cortex_blocked_arns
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
    # Equal to, below, or above a blocked path: StackSets deploy to every OU
    # under a target, so a broader target would reach the blocked OU too.
    if anytrue([for blocked in local.cortex_blocked_paths : lower(path) == blocked || startswith(lower(path), "${blocked}/") || startswith(blocked, "${lower(path)}/")])
  ]

  # Stack parameters. Identifiers and the ExternalID are passed as parameters
  # so they never appear in the template body.
  cortex_parameters = merge(
    {
      ExternalID             = var.cortex_external_id
      OutpostRoleArn         = var.cortex_outpost_role_arn
      OutpostAccountId       = var.cortex_outpost_account_id
      KmsAccountADS          = var.cortex_kms_account_ads
      CortexPlatformRoleName = var.cortex_platform_role_name
    },
    var.cortex_registry_serverless_scanning_enabled ? {
      CortexPlatformScannerRoleName = var.cortex_scanner_role_name
      ScannerRoleArns               = join(",", var.cortex_scanner_role_arns)
    } : {}
  )

  # Committed vendor reference: the member-account template from the vendor
  # file (its StackSet TemplateBody), byte-for-byte except that identifiers are
  # replaced by placeholders (upstream-check/sanitise.py). It is not deployed:
  # plans fail if it changes without updating cortex_reference_sha256, if it
  # contains an identifier or URL, or if the HCL template below differs from it
  # with cortex_template_overrides applied.
  cortex_reference_path   = "${path.module}/cortex-aws-member.sanitised.json"
  cortex_reference_sha256 = "1c8d883d2a9c368d60d9f67a37dd21921476f9358a878a31b5b1aedab9c0452b"
  cortex_reference_text   = file(local.cortex_reference_path)
  cortex_reference_clean  = length(regexall("[0-9]{12}|https?://|X-Amz-|Signature=|[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}", local.cortex_reference_text)) == 0

  # Every deliberate difference from the vendor member template.
  cortex_template_overrides = {
    # Names: the vendor appends a tenant suffix ("-m-o-<TENANT_ID>") that
    # embeds an ID. Fixed names, as Wiz.
    tenant_suffix = "-m-o-<TENANT_ID>"

    # The vendor's outer stack substitutes its parameters into the whole
    # member template with one Fn::Sub. The member template is deployed
    # directly here, so each string with $${...} becomes its own Fn::Sub, and
    # these are StackSet parameters filled from Secrets Manager. The vendor
    # fixes CopySnapshotSuffix to "$${*}"; it is written as "$${!*}", which
    # Fn::Sub renders as $${*}.
    copy_snapshot_suffix = "$${!*}"
    parameters = merge(
      {
        ExternalID             = { Type = "String", NoEcho = true, MinLength = 1, Description = "ExternalID entered in the Cortex onboarding wizard" }
        OutpostRoleArn         = { Type = "String", Description = "identifiers.OutpostRoleArn from the Cortex setup JSON" }
        OutpostAccountId       = { Type = "String", NoEcho = true, AllowedPattern = "[0-9]{12}", Description = "identifiers.OutpostAccountId" }
        KmsAccountADS          = { Type = "String", NoEcho = true, AllowedPattern = "[0-9]{12}", Description = "identifiers.KmsAccountADS" }
        CortexPlatformRoleName = { Type = "String", AllowedPattern = "[-_a-zA-Z0-9]+", Description = "Platform role name entered in Cortex" }
      },
      var.cortex_registry_serverless_scanning_enabled ? {
        CortexPlatformScannerRoleName = { Type = "String", AllowedPattern = "[-_a-zA-Z0-9]+", Description = "Scanner role name entered in Cortex" }
        ScannerRoleArns               = { Type = "CommaDelimitedList", Description = "identifiers.ScannerRoleArn from the Cortex setup JSON" }
      } : {}
    )

    # Platform role managed policies at Wiz parity (decision D-64).
    platform_role_policies_removed = ["ReadOnlyAccess", "AmazonMemoryDBReadOnlyAccess", "AmazonSQSReadOnlyAccess", "AWSOrganizationsReadOnlyAccess"]
    platform_role_policies_added   = ["job-function/ViewOnlyAccess"]

    # Saved Athena query text; Wiz does not have it.
    discovery_actions_removed = ["athena:GetNamedQuery"]

    # Registry/serverless scanner role: only when enabled, without
    # ReadOnlyAccess (ECR and Lambda reads only), trusting the scanner role
    # ARNs from Secrets Manager instead of literal Palo Alto ARNs.
    scanner_role_enabled          = var.cortex_registry_serverless_scanning_enabled
    scanner_role_policies_removed = ["ReadOnlyAccess"]
    scanner_role_principals       = { Ref = "ScannerRoleArns" }

    # The vendor outer stack is not deployed at all: its management-account
    # roles and policies, the StackSet resource, and the callback Lambda with
    # its role and custom resource. upstream-check/sanitise.py lists these
    # names for each new vendor file.
    outer_stack_resources_not_deployed = [
      "CortexPlatformRole", "CortexPlatformCloudRoleStackSetMember", "CortexTemplateCustomLambdaExecutionRole",
      "CortexTemplateCustomLambdaFunction", "MyCustomResource", "CortexPlatformScannerRole", "CortexADSPolicy", "CortexDISCOVERYPolicy",
    ]
  }

  # Reference with the textual overrides applied: tenant suffix removed,
  # CopySnapshotSuffix replaced, and every string containing $${ wrapped in
  # Fn::Sub.
  cortex_reference_subbed = jsondecode(replace(
    replace(
      replace(local.cortex_reference_text, local.cortex_template_overrides.tenant_suffix, ""),
      "$${CopySnapshotSuffix}", local.cortex_template_overrides.copy_snapshot_suffix
    ),
    "/\"([^\"\\\\]*\\$\\{[^\"\\\\]*)\"/", "{\"Fn::Sub\":\"$1\"}"
  ))

  cortex_ref_resources = local.cortex_reference_subbed.Resources

  cortex_platform_policies_removed = [
    for name in local.cortex_template_overrides.platform_role_policies_removed : jsonencode({ "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/${name}" })
  ]
  cortex_scanner_policies_removed = [
    for name in local.cortex_template_overrides.scanner_role_policies_removed : jsonencode({ "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/${name}" })
  ]

  cortex_expected_platform_role = merge(local.cortex_ref_resources.CortexPlatformRole, {
    Properties = merge(local.cortex_ref_resources.CortexPlatformRole.Properties, {
      ManagedPolicyArns = concat(
        [for name in local.cortex_template_overrides.platform_role_policies_added : { "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/${name}" }],
        [for arn in local.cortex_ref_resources.CortexPlatformRole.Properties.ManagedPolicyArns : arn if !contains(local.cortex_platform_policies_removed, jsonencode(arn))],
      )
    })
  })

  cortex_expected_discovery_policy = merge(local.cortex_ref_resources.CortexDISCOVERYPolicy, {
    Properties = merge(local.cortex_ref_resources.CortexDISCOVERYPolicy.Properties, {
      PolicyDocument = merge(local.cortex_ref_resources.CortexDISCOVERYPolicy.Properties.PolicyDocument, {
        Statement = [
          for statement in local.cortex_ref_resources.CortexDISCOVERYPolicy.Properties.PolicyDocument.Statement : merge(statement, {
            Action = [for action in statement.Action : action if !contains(local.cortex_template_overrides.discovery_actions_removed, action)]
          })
        ]
      })
    })
  })

  cortex_expected_scanner_role = merge(local.cortex_ref_resources.CortexPlatformScannerRole, {
    Properties = merge(local.cortex_ref_resources.CortexPlatformScannerRole.Properties, {
      ManagedPolicyArns = [
        for arn in local.cortex_ref_resources.CortexPlatformScannerRole.Properties.ManagedPolicyArns : arn if !contains(local.cortex_scanner_policies_removed, jsonencode(arn))
      ]
      AssumeRolePolicyDocument = merge(local.cortex_ref_resources.CortexPlatformScannerRole.Properties.AssumeRolePolicyDocument, {
        Statement = [
          for statement in local.cortex_ref_resources.CortexPlatformScannerRole.Properties.AssumeRolePolicyDocument.Statement : merge(statement, {
            Principal = { AWS = local.cortex_template_overrides.scanner_role_principals }
          })
        ]
      })
    })
  })

  # What the HCL template must equal (checked by a precondition).
  cortex_expected_template = merge(local.cortex_reference_subbed, {
    Parameters = local.cortex_template_overrides.parameters
    Resources = merge(
      {
        CortexPlatformRole    = local.cortex_expected_platform_role
        CortexADSPolicy       = local.cortex_ref_resources.CortexADSPolicy
        CortexDISCOVERYPolicy = local.cortex_expected_discovery_policy
      },
      local.cortex_template_overrides.scanner_role_enabled ? { CortexPlatformScannerRole = local.cortex_expected_scanner_role } : {}
    )
  })

  # Scanner role (registry/serverless scanning), only when enabled.
  cortex_member_scanner_role = {
    Properties = {
      AssumeRolePolicyDocument = {
        Statement = [
          {
            Action = "sts:AssumeRole"
            Condition = {
              StringEquals = {
                "sts:ExternalId" = {
                  "Fn::Sub" = "$${ExternalID}"
                }
              }
            }
            Effect = "Allow"
            Principal = {
              AWS = {
                Ref = "ScannerRoleArns"
              }
            }
          },
        ]
        Version = "2012-10-17"
      }
      ManagedPolicyArns = []
      Policies = [
        {
          PolicyDocument = {
            Statement = [
              {
                Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:GetAuthorizationToken"]
                Effect   = "Allow"
                Resource = "*"
                Sid      = "ECRAccessSid"
              },
            ]
            Version = "2012-10-17"
          }
          PolicyName = "ECRAccessPolicy"
        },
        {
          PolicyDocument = {
            Statement = [
              {
                Action   = ["lambda:GetFunction", "lambda:GetFunctionConfiguration", "lambda:GetLayerVersion"]
                Effect   = "Allow"
                Resource = "*"
                Sid      = "LAMBDAAccessSid"
              },
            ]
            Version = "2012-10-17"
          }
          PolicyName = "LAMBDAAccessPolicy"
        },
      ]
      RoleName = {
        "Fn::Sub" = "$${CortexPlatformScannerRoleName}"
      }
      Tags = []
    }
    Type = "AWS::IAM::Role"
  }

  # Member-account template, deployed by the StackSet. IAM only. Written out in
  # full so changes show in review; a precondition fails the plan unless it
  # equals the sanitised vendor reference with cortex_template_overrides applied.
  cortex_member_template = {
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Cortex XDR Cloud Role to set read permissions"
    Parameters = merge(
      {
        ExternalID = {
          Type        = "String"
          NoEcho      = true
          MinLength   = 1
          Description = "ExternalID entered in the Cortex onboarding wizard"
        }
        OutpostRoleArn = {
          Type        = "String"
          Description = "identifiers.OutpostRoleArn from the Cortex setup JSON"
        }
        OutpostAccountId = {
          Type           = "String"
          NoEcho         = true
          AllowedPattern = "[0-9]{12}"
          Description    = "identifiers.OutpostAccountId"
        }
        KmsAccountADS = {
          Type           = "String"
          NoEcho         = true
          AllowedPattern = "[0-9]{12}"
          Description    = "identifiers.KmsAccountADS"
        }
        CortexPlatformRoleName = {
          Type           = "String"
          AllowedPattern = "[-_a-zA-Z0-9]+"
          Description    = "Platform role name entered in Cortex"
        }
      },
      var.cortex_registry_serverless_scanning_enabled ? {
        CortexPlatformScannerRoleName = {
          Type           = "String"
          AllowedPattern = "[-_a-zA-Z0-9]+"
          Description    = "Scanner role name entered in Cortex"
        }
        ScannerRoleArns = {
          Type        = "CommaDelimitedList"
          Description = "identifiers.ScannerRoleArn from the Cortex setup JSON"
        }
      } : {}
    )
    Resources = merge(
      {
        CortexPlatformRole = {
          DependsOn = ["CortexADSPolicy", "CortexDISCOVERYPolicy"]
          Properties = {
            AssumeRolePolicyDocument = {
              Statement = [
                {
                  Action = "sts:AssumeRole"
                  Condition = {
                    StringEquals = {
                      "sts:ExternalId" = {
                        "Fn::Sub" = "$${ExternalID}"
                      }
                    }
                  }
                  Effect = "Allow"
                  Principal = {
                    AWS = [
                      {
                        "Fn::Sub" = "$${OutpostRoleArn}"
                      },
                    ]
                  }
                },
              ]
              Version = "2012-10-17"
            }
            ManagedPolicyArns = [
              {
                "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/job-function/ViewOnlyAccess"
              },
              {
                "Fn::Sub" = "arn:$${AWS::Partition}:iam::aws:policy/SecurityAudit"
              },
              {
                Ref = "CortexADSPolicy"
              },
              {
                Ref = "CortexDISCOVERYPolicy"
              },
            ]
            Policies = []
            RoleName = {
              "Fn::Sub" = "$${CortexPlatformRoleName}"
            }
            Tags = []
          }
          Type = "AWS::IAM::Role"
        }
        CortexADSPolicy = {
          Properties = {
            ManagedPolicyName = "Cortex-ADS-Policy"
            PolicyDocument = {
              Statement = [
                {
                  Action = ["ec2:ModifySnapshotAttribute"]
                  Condition = {
                    StringEquals = {
                      "ec2:Add/userId" = {
                        "Fn::Sub" = "$${OutpostAccountId}"
                      }
                      "ec2:ResourceTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "ModifySnapshotAttribute"
                },
                {
                  Action = ["ec2:DeleteSnapshot"]
                  Condition = {
                    StringEquals = {
                      "ec2:ResourceTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "DeleteSnapshot"
                },
                {
                  Action = ["ec2:CreateTags"]
                  Condition = {
                    StringEquals = {
                      "ec2:CreateAction" = ["CreateSnapshot", "CopySnapshot", "CreateSnapshots", "CopyImage"]
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "TagSnapshot"
                },
                {
                  Action = ["ec2:CreateSnapshot"]
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:volume/*"
                    },
                  ]
                  Sid = "CreateSnapshotAccessVolume"
                },
                {
                  Action = ["ec2:CreateSnapshot"]
                  Condition = {
                    StringEquals = {
                      "aws:RequestTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "CreateSnapshot"
                },
                {
                  Action = ["ec2:CopySnapshot"]
                  Condition = {
                    StringEquals = {
                      "aws:ResourceTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/snap-*"
                    },
                  ]
                  Sid = "CopySnapshotSource"
                },
                {
                  Action = ["ec2:CopySnapshot"]
                  Condition = {
                    StringEquals = {
                      "aws:RequestTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/$${!*}"
                    },
                  ]
                  Sid = "CopySnapshotDestination"
                },
                {
                  Action   = ["ec2:DescribeSnapshots"]
                  Effect   = "Allow"
                  Resource = "*"
                  Sid      = "DescribeSnapshots"
                },
                {
                  Action = ["kms:DescribeKey", "kms:GenerateDataKeyWithoutPlaintext"]
                  Condition = {
                    StringLike = {
                      "kms:ViaService" = "ec2.*.amazonaws.com"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:$${KmsAccountADS}:key/*"
                    },
                  ]
                  Sid = "DescribeAndGenerateKeyWithoutPlaintext"
                },
                {
                  Action = ["kms:CreateGrant"]
                  Condition = {
                    Bool = {
                      "kms:GrantIsForAWSResource" = "true"
                    }
                    "ForAllValues:StringEquals" = {
                      "kms:GrantOperations" = ["Decrypt", "Encrypt"]
                    }
                    StringLike = {
                      "kms:ViaService" = "ec2.*.amazonaws.com"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:*:key/*"
                    },
                  ]
                  Sid = "TargetKeyGrant"
                },
                {
                  Action = ["kms:CreateGrant"]
                  Condition = {
                    Bool = {
                      "kms:GrantIsForAWSResource" = "true"
                    }
                    "ForAllValues:StringEquals" = {
                      "kms:GrantOperations" = ["Encrypt"]
                    }
                    StringLike = {
                      "kms:ViaService" = "ec2.*.amazonaws.com"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:kms:*:$${KmsAccountADS}:key/*"
                    },
                  ]
                  Sid = "ScanningKeyGrant"
                },
                {
                  Action = ["ec2:CreateSnapshots"]
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:instance/*"
                    },
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*:*:volume/*"
                    },
                  ]
                  Sid = "CreateSnapshotsAccessInstanceAndVolume"
                },
                {
                  Action = ["ec2:CreateSnapshots"]
                  Condition = {
                    StringEquals = {
                      "aws:RequestTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "CreateSnapshotsAccessSnapshot"
                },
                {
                  Action = ["ec2:CopyImage"]
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*"
                    },
                  ]
                  Sid = "CopyImageAccessImage"
                },
                {
                  Action = ["ec2:CopyImage"]
                  Condition = {
                    StringEquals = {
                      "aws:RequestTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::snapshot/*"
                    },
                  ]
                  Sid = "CopyImageAccessSnapshot"
                },
                {
                  Action   = ["ec2:DescribeImages"]
                  Effect   = "Allow"
                  Resource = "*"
                  Sid      = "DescribeImages"
                },
                {
                  Action = ["ec2:DeregisterImage"]
                  Condition = {
                    StringEquals = {
                      "ec2:ResourceTag/managed_by" = "paloaltonetworks"
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*"
                    },
                  ]
                  Sid = "DeregisterImage"
                },
                {
                  Action = ["ec2:CreateTags"]
                  Condition = {
                    StringEquals = {
                      "aws:RequestTag/managed_by" = "paloaltonetworks"
                      "ec2:CreateAction"          = ["CopyImage"]
                    }
                  }
                  Effect = "Allow"
                  Resource = [
                    {
                      "Fn::Sub" = "arn:$${AWS::Partition}:ec2:*::image/*"
                    },
                  ]
                  Sid = "TagImages"
                },
              ]
              Version = "2012-10-17"
            }
          }
          Type = "AWS::IAM::ManagedPolicy"
        }
        CortexDISCOVERYPolicy = {
          Properties = {
            ManagedPolicyName = "Cortex-DISCOVERY-Policy"
            PolicyDocument = {
              Statement = [
                {
                  Action = [
                    "apigateway:GET",
                    "appsync:GetApiCache",
                    "athena:GetCapacityReservation",
                    "athena:ListCapacityReservations",
                    "athena:ListDatabases",
                    "athena:ListDataCatalogs",
                    "athena:ListNamedQueries",
                    "backup:DescribeFramework",
                    "backup:DescribeReportPlan",
                    "backup:ListFrameworks",
                    "backup:ListReportPlans",
                    "backup:ListTags",
                    "batch:DescribeSchedulingPolicies",
                    "batch:ListSchedulingPolicies",
                    "bedrock-agentcore:GetAgentRuntime",
                    "bedrock-agentcore:GetAgentRuntimeEndpoint",
                    "bedrock-agentcore:GetCodeInterpreter",
                    "bedrock-agentcore:GetGateway",
                    "bedrock-agentcore:GetGatewayTarget",
                    "bedrock-agentcore:GetHarness",
                    "bedrock-agentcore:GetResourcePolicy",
                    "bedrock-agentcore:ListAgentRuntimeEndpoints",
                    "bedrock-agentcore:ListAgentRuntimeVersions",
                    "bedrock-agentcore:ListAgentRuntimes",
                    "bedrock-agentcore:ListCodeInterpreters",
                    "bedrock-agentcore:ListGatewayTargets",
                    "bedrock-agentcore:ListGateways",
                    "bedrock-agentcore:ListHarnesses",
                    "bedrock-agentcore:ListTagsForResource",
                    "cloudwatch:describeAlarms",
                    "codebuild:BatchGetReportGroups",
                    "codebuild:ListReportGroups",
                    "codedeploy:BatchGetApplications",
                    "codedeploy:GetDeploymentConfig",
                    "codedeploy:GetDeploymentGroup",
                    "codedeploy:ListApplications",
                    "codedeploy:ListDeploymentConfigs",
                    "codedeploy:ListDeploymentGroups",
                    "codedeploy:ListTagsForResource",
                    "comprehend:ListEntityRecognizers",
                    "comprehend:ListTagsForResource",
                    "comprehendmedical:ListEntitiesDetectionV2Jobs",
                    "config:DescribeAggregationAuthorizations",
                    "connect-campaigns:DescribeCampaign",
                    "connect-campaigns:ListCampaigns",
                    "controltower:GetLandingZone",
                    "controltower:ListLandingZones",
                    "controltower:ListTagsForResource",
                    "directconnect:DescribeConnections",
                    "directconnect:DescribeDirectConnectGateways",
                    "directconnect:DescribeVirtualInterfaces",
                    "ds:DescribeDirectories",
                    "ds:ListLogSubscriptions",
                    "ds:ListTagsForResource",
                    "ecs:DescribeCapacityProviders",
                    "forecast:ListTagsForResource",
                    "glue:GetBlueprint",
                    "glue:GetBlueprintRun",
                    "glue:GetBlueprintRuns",
                    "glue:GetMLTransforms",
                    "glue:GetResourcePolicies",
                    "glue:GetSecurityConfigurations",
                    "glue:GetTags",
                    "glue:GetConnection",
                    "glue:GetConnections",
                    "glue:ListBlueprints",
                    "guardduty:DescribePublishingDestination",
                    "guardduty:ListDetectors",
                    "guardduty:ListPublishingDestinations",
                    "imagebuilder:GetDistributionConfiguration",
                    "imagebuilder:GetImage",
                    "imagebuilder:GetWorkflow",
                    "imagebuilder:ListDistributionConfigurations",
                    "imagebuilder:ListImageBuildVersions",
                    "imagebuilder:ListImages",
                    "imagebuilder:ListWorkflows",
                    "kafka:ListClustersV2",
                    "lakeformation:DescribeLakeFormationIdentityCenterConfiguration",
                    "lakeformation:GetLFTag",
                    "lakeformation:ListLFTags",
                    "logs:DescribeSubscriptionFilters",
                    "logs:GetDataProtectionPolicy",
                    "memorydb:DescribeSnapshots",
                    "memorydb:DescribeSubnetGroups",
                    "mq:DescribeConfiguration",
                    "mq:ListConfigurations",
                    "quicksight:DescribeUser",
                    "quicksight:DescribeVPCConnection",
                    "quicksight:ListUsers",
                    "quicksight:ListVPCConnections",
                    "rds:DescribeDBClusterSnapshots",
                    "rds:DescribeDBSubnetGroups",
                    "rds:DescribeGlobalClusters",
                    "rds:ListTagsForResource",
                    "redshift-serverless:GetEndpointAccess",
                    "redshift-serverless:GetNamespace",
                    "redshift-serverless:ListEndpointAccess",
                    "redshift-serverless:ListNamespaces",
                    "redshift-serverless:ListSnapshots",
                    "redshift-serverless:ListTagsForResource",
                    "redshift:DescribeClusterSubnetGroups",
                    "redshift:DescribeEndpointAccess",
                    "sagemaker:DescribeApp",
                    "sagemaker:DescribeCodeRepository",
                    "sagemaker:DescribeDataQualityJobDefinition",
                    "sagemaker:DescribeDomain",
                    "sagemaker:DescribeFeatureGroup",
                    "sagemaker:DescribeFlowDefinition",
                    "sagemaker:DescribeModelPackageGroup",
                    "sagemaker:DescribeNotebookInstance",
                    "sagemaker:DescribeNotebookInstanceLifecycleConfig",
                    "sagemaker:DescribePipeline",
                    "sagemaker:DescribeProject",
                    "sagemaker:DescribeSpace",
                    "sagemaker:DescribeStudioLifecycleConfig",
                    "sagemaker:DescribeTrainingJob",
                    "sagemaker:DescribeUserProfile",
                    "sagemaker:ListAppImageConfigs",
                    "sagemaker:ListApps",
                    "sagemaker:ListCodeRepositories",
                    "sagemaker:ListDataQualityJobDefinitions",
                    "sagemaker:ListDomains",
                    "sagemaker:ListFeatureGroups",
                    "sagemaker:ListFlowDefinitions",
                    "sagemaker:ListImages",
                    "sagemaker:ListModelPackageGroups",
                    "sagemaker:ListNotebookInstanceLifecycleConfigs",
                    "sagemaker:ListNotebookInstances",
                    "sagemaker:ListProjects",
                    "sagemaker:ListSpaces",
                    "sagemaker:ListStudioLifecycleConfigs",
                    "sagemaker:ListTags",
                    "sagemaker:ListTrainingJobs",
                    "sagemaker:ListUserProfiles",
                    "securityhub:GetFindingAggregator",
                    "securityhub:ListFindingAggregators",
                    "servicecatalog:DescribePortfolio",
                    "servicecatalog:SearchProvisionedProducts",
                    "ssm:ListResourceDataSync",
                    "workspaces:DescribeTags",
                    "workspaces:DescribeWorkspaceDirectories",
                    "workspaces:DescribeWorkspaces",
                    "xray:GetGroups",
                    "xray:GetSamplingRules",
                    "xray:ListTagsForResource",
                    "s3vectors:ListVectorBuckets",
                    "s3vectors:ListTagsForResource",
                    "s3vectors:ListIndexes",
                    "s3vectors:GetVectorBucketPolicy",
                    "s3vectors:GetVectorBucket",
                    "s3vectors:GetIndex",
                  ]
                  Effect   = "Allow"
                  Resource = "*"
                },
              ]
              Version = "2012-10-17"
            }
          }
          Type = "AWS::IAM::ManagedPolicy"
        }
      },
      var.cortex_registry_serverless_scanning_enabled ? { CortexPlatformScannerRole = local.cortex_member_scanner_role } : {}
    )
    Outputs = {
      CORTEXXDRARN = {
        Description = "Role ARN to configure within Cortex Platform Account Member Setup"
        Value = {
          "Fn::GetAtt" = ["CortexPlatformRole", "Arn"]
        }
      }
    }
  }

}
