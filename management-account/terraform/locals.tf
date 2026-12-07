locals {
  tags_default = {
    is-production = false
  }
  tags_business_units = {
    "central digital" = merge(local.tags_default, {
      business-unit = "Central Digital"
    })
    "cica" = merge(local.tags_default, {
      business-unit = "CICA"
    })
    "hmcts" = merge(local.tags_default, {
      business-unit = "HMCTS"
    })
    "hmpps" = merge(local.tags_default, {
      business-unit = "HMPPS"
    })
    "hq" = merge(local.tags_default, {
      business-unit = "HQ"
    })
    "justice ai unit" = merge(local.tags_default, {
      business-unit = "Justice AI Unit"
    })
    "laa" = merge(local.tags_default, {
      business-unit = "LAA"
    })
    "octo" = merge(local.tags_default, {
      business-unit = "OCTO"
    })
    "opg" = merge(local.tags_default, {
      business-unit = "OPG"
    })
    "platforms" = merge(local.tags_default, {
      business-unit = "Platforms"
    })
    "technology services" = merge(local.tags_default, {
      business-unit = "Technology Services"
    })
    "yjb" = merge(local.tags_default, {
      business-unit = "YJB"
    })
  }
  github_repository = "github.com/ministryofjustice/aws-root-account/blob/main"

  # Account maps
  accounts = {
    active_only : {
      for account in aws_organizations_organization.default.accounts :
      account.name => account.id
      if account.status == "ACTIVE" && account.name != "LAA Production"
    },
    active_only_account_ids : [
      for account in aws_organizations_organization.default.accounts :
      account.id
      if account.status == "ACTIVE" && account.name != "LAA Production"
    ],
  }

  # Modernisation Platform account IDs
  modernisation_platform_accounts = {
    integration_hub_file_transfer_development_id = local.accounts.active_only["integration-hub-file-transfer-development"],
    integration_hub_file_transfer_test_id        = local.accounts.active_only["integration-hub-file-transfer-test"],
    integration_hub_file_transfer_production_id  = local.accounts.active_only["integration-hub-file-transfer-production"]
    core_logging_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "core-logging"
    ]
    core_network_services_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "core-network-services"
    ]
    core_shared_services_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "core-shared-services"
    ]
    modernisation_platform_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "Modernisation Platform"
    ]
    sprinkler_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "sprinkler-development"
    ]
    testing_test = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "testing-test"
    ]
    moj_network_operations_centre_preproduction_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "moj-network-operations-centre-preproduction"
    ]

    moj_network_operations_centre_production_id = [
      for account_name, account_id in local.accounts.active_only :
      account_id
      if account_name == "moj-network-operations-centre-production"
    ]
  }

  root_account = merge(local.tags_business_units.platforms, {
    application   = "AWS root account"
    is-production = true
    owner         = "Hosting Leads: hosting-leads@digital.justice.gov.uk"
  })

  tags_organisation_management = {
    application            = "Organisation Management"
    business-unit          = "Platforms"
    infrastructure-support = "Hosting Leads: hosting-leads@digital.justice.gov.uk"
    is-production          = true
    owner                  = "Hosting Leads: hosting-leads@digital.justice.gov.uk"
    source-code            = "github.com/ministryofjustice/aws-root-account"
  }

  # SSO
  sso = {
    email_suffix        = "@digital.justice.gov.uk"
    region              = "eu-west-2"
    github_organisation = "ministryofjustice"
    auth0_tenant_domain = "ministryofjustice.eu.auth0.com"
    auth0_saml          = sensitive(jsondecode(data.aws_secretsmanager_secret_version.auth0_saml.secret_string))
    github_saml         = sensitive(jsondecode(data.aws_secretsmanager_secret_version.github_saml.secret_string))
    aws_saml            = sensitive(jsondecode(data.aws_secretsmanager_secret_version.aws_saml.secret_string))
    azure_entraid_oidc  = sensitive(jsondecode(data.aws_secretsmanager_secret_version.azure_entraid_oidc.secret_string))
  }

  # Azure Auth Details
  azure = {
    tenant_id     = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_TENANT_ID"]
    client_id     = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_CLIENT_ID"]
    client_secret = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_CLIENT_SECRET"]
  }

  # Cost Allocation Tags
  active_tags = [
    "app.kubernetes.io/name",
    "application",
    "aws:createdBy",
    "aws:eks:deployment",
    "aws:eks:namespace",
    "aws:eks:node",
    "aws:eks:workload-name",
    "aws:eks:workload-type",
    "business-unit",
    "component",
    "eks:cluster-name",
    "eks:eks-cluster-name",
    "environment-name",
    "infrastructure-support",
    "is-production",
    "karpenter.k8s.aws/ec2nodeclass",
    "karpenter.sh/nodeclaim",
    "karpenter.sh/nodepool",
    "kubernetes_cluster",
    "kubernetes_namespace",
    "kubernetes.io/namespace",
    "namespace",
    "owner",
    "runbook",
    "source-code",
    "stack",
    "Stack"
  ]
  # LAA Data Location locals


  laa_lz_data_locations = try(jsondecode(data.aws_secretsmanager_secret_version.laa_lz_data_locations_version.secret_string).locations, [])
  laa_lz_data_locations_resources = flatten([
    for location in local.laa_lz_data_locations : [
      "arn:aws:s3:::${location}",
      "arn:aws:s3:::${location}/*"
    ]
  ])

  # Organisation CloudTrail (S3 delivery to organisation-security, for Wiz)
  organisation_cloudtrail_name        = "organisation-cloudtrail"
  organisation_cloudtrail_bucket_name = "moj-organisation-cloudtrail"
  organisation_cloudtrail_arn         = "arn:aws:cloudtrail:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:trail/${local.organisation_cloudtrail_name}"
  organisation_cloudtrail_tags = merge(
    local.tags_organisation_management, {
      component = "Security"
    }
  )

  # Locals for Service Area Cost Categfory Mapping for COAT Showback Reporting
  # Business Unit to Service Area Mappings
  service_area_business_unit_mappings = {
    "HMPPS"               = "HMPPS Service Areas"
    "LAA"                 = "LAA Service Areas"
    "Technology Services" = "Technology Services Service Areas"
    "OPG"                 = "OPG Service Areas"
    "Central Digital"     = "Central Digital Service Areas"
    "HMCTS"               = "HMCTS Service Areas"
    "CICA"                = "CICA Service Areas"
    "YJB"                 = "YJB Service Areas"    
    "Justice AI Unit"     = "Justice AI Unit Service Areas"
    "HQ"                  = "HQ Service Areas"
  }

  # OCTO Account Name for untaggable Hosting resource allocation
  octo_hosting_account_names = [
    "Cloud Platform",
    "Cloud Platform Ephemeral Test",
    "cloud-platform-development",
    "cloud-platform-live",
    "cloud-platform-live-development",
    "cloud-platform-live-preproduction",
    "cloud-platform-live-production",
    "cloud-platform-live-test",
    "cloud-platform-non-live-development",
    "cloud-platform-non-live-preproduction",
    "cloud-platform-non-live-production",
    "cloud-platform-non-live-test",
    "cloud-platform-nonlive",
    "cloud-platform-preproduction",
    "coat-development",
    "coat-production",
    "container-platform-cd-live",
    "container-platform-cd-nonlive",
    "container-platform-hmpps-live",
    "container-platform-hmpps-nonlive",
    "container-platform-laa-live",
    "container-platform-laa-nonlive",
    "container-platform-octo-live",
    "container-platform-octo-nonlive",
    "cooker-development",
    "core-logging",
    "core-network-services",
    "core-security",
    "core-shared-services",
    "core-shared-services-development",
    "core-vpc-development",
    "core-vpc-preproduction",
    "core-vpc-production",
    "core-vpc-sandbox",
    "core-vpc-test",
    "example-development",
    "Justice Engineering AI Services",
    "long-term-storage-production",
    "Modernisation Platform",
    "MoJ Digital Services",
    "MOJ Master",
    "observability-platform-development",
    "observability-platform-production",
    "octo-development",
    "octo-engineering-ai-enablement-development",
    "octo-engineering-ai-enablement-production",
    "sprinkler-development",
    "testing-test",
    "platform-operations-development",
    "platform-operations-production"
  ]

  all_aws_accounts_with_service_area_tag = {
      for k, v in data.awscc_organizations_account.all :
      k => {
        id = v.id
        service_area = coalesce(
          one(flatten([
            for tag in coalesce(v.tags, []) :
            tag.value if tag.key == "service-area"
          ])),
          "Unallocated"
        )
      }
    }

    octo_hosting_account_ids = [
      for k, v in local.all_aws_accounts_with_service_area_tag :     
      v.id
      if lower(v.service_area) == "hosting"
    ]
}
