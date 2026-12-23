locals {
  sso_admin_account_assignments = [
    {
      github_team        = "aws-root-account-admin-team",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids        = local.accounts.active_only_account_ids
    },
    {
      github_team        = "aws-root-account-admin-team",
      permission_set_arn = aws_ssoadmin_permission_set.billing.arn,
      account_ids        = local.accounts.active_only_account_ids
    },
    {
      github_team        = "aws-root-account-admin-team",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
        local.organisation_account_ids.organisation_security,
      ]
    },
    {
      github_team        = "webops",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.cloud_platform_ephemeral_test,
      ]
    },
    {
      github_team        = "cloud-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.cloud_platform,
      ]
    },
    {
      github_team        = "webops",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.cloud_platform,
      ]
    },
    {
      github_team        = "webops",
      permission_set_arn = aws_ssoadmin_permission_set.billing.arn,
      account_ids = [
        local.organisation_account_ids.cloud_platform,
      ]
    },
    {
      github_team        = "operations-engineering",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_digital_services,
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "dns-read",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_digital_services
      ]
    },
    {
      github_team        = "CICA-DevOps",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.cica_development,
        local.organisation_account_ids.cica_production,
        local.organisation_account_ids.cica_shared_services,
        local.organisation_account_ids.cica_uat
      ]
    },
    {
      github_team        = "hmpps-migration",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.hmpps_cr_jira_production,
        local.organisation_account_ids.hmpps_cr_unpaid_work_non_production,
        local.organisation_account_ids.hmpps_cr_unpaid_work_production,
        local.organisation_account_ids.hmpps_delius_mis_non_prod,
        local.organisation_account_ids.hmpps_delius_pre_production,
        local.organisation_account_ids.hmpps_delius_stage,
        local.organisation_account_ids.hmpps_delius_test,
        local.organisation_account_ids.hmpps_delius_training,
        local.organisation_account_ids.probation_management_non_prod,
        local.organisation_account_ids.hmpps_victim_case_management_system_pre_production,
        local.organisation_account_ids.hmpps_victim_case_management_system_production,
        local.organisation_account_ids.hmpps_victim_case_management_system_test,
        local.organisation_account_ids.vcms_non_prod,
        local.organisation_account_ids.hmpps_engineering_production,
        local.organisation_account_ids.hmpps_probation_production,
        local.organisation_account_ids.probation,
      ]
    },
    {
      github_team        = "hmpps-lead-technical-architects",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.hmpps_cr_unpaid_work_non_production,
        local.organisation_account_ids.hmpps_cr_unpaid_work_production,
      ]
    },
    {
      github_team        = "hmpps-jenkins-admin",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.hmpps_cr_jira_production,
        local.organisation_account_ids.hmpps_cr_unpaid_work_non_production,
        local.organisation_account_ids.hmpps_cr_unpaid_work_production,
      ]
    },
    {
      github_team        = "legacy-unpaid-work-admin",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.hmpps_cr_unpaid_work_non_production,
      ]
    },

    {
      github_team        = "hmpps-ems-team",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.electronic_monitoring_acquisitive_crime_dev,
        local.organisation_account_ids.electronic_monitoring_acquisitive_crime_preprod,
        local.organisation_account_ids.electronic_monitoring_acquisitive_crime_production,
        local.organisation_account_ids.electronic_monitoring_acquisitive_crime_test,
        local.organisation_account_ids.electronic_monitoring_identity_and_access_management,
        local.organisation_account_ids.electronic_monitoring_monitoring_and_mapping_dev,
        local.organisation_account_ids.electronic_monitoring_shared_logging,
      ]
    },
    {
      github_team        = "hmpps-ems-moj-soc",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        local.organisation_account_ids.electronic_monitoring_shared_logging,
      ]
    },
    {
      github_team        = "hosting-networking",
      permission_set_arn = aws_ssoadmin_permission_set.view_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "opg-secops",
      permission_set_arn = aws_ssoadmin_permission_set.opg_security_audit.arn,
      account_ids = [
        local.organisation_account_ids.moj_opg_digicop_development,
        local.organisation_account_ids.moj_opg_digicop_preproduction,
        local.organisation_account_ids.moj_opg_digicop_production,
        local.organisation_account_ids.opg_digi_deps_dev,
        local.organisation_account_ids.opg_digi_deps_preprod,
        local.organisation_account_ids.opg_digi_deps_prod,
        local.organisation_account_ids.moj_opg_lpa_data_store_preproduction,
        local.organisation_account_ids.moj_opg_lpa_data_store_production,
        local.organisation_account_ids.moj_opg_lpa_refunds_production,
        local.organisation_account_ids.opg_refund_production,
        local.organisation_account_ids.moj_lpa_development,
        local.organisation_account_ids.moj_lpa_preproduction,
        local.organisation_account_ids.moj_opg_lpa_production,
        local.organisation_account_ids.opg_lpa_production,
        local.organisation_account_ids.opg_modernising_lpa_development,
        local.organisation_account_ids.opg_modernising_lpa_preproduction,
        local.organisation_account_ids.opg_modernising_lpa_production,
        local.organisation_account_ids.moj_opg_sirius_preproduction,
        local.organisation_account_ids.opg_sirius_backup,
        local.organisation_account_ids.opg_sirius_production,
        local.organisation_account_ids.opg_sirius_dev,
        local.organisation_account_ids.opg_use_my_lpa_development,
        local.organisation_account_ids.opg_use_my_lpa_preproduction,
        local.organisation_account_ids.opg_use_my_lpa_production,
        local.organisation_account_ids.moj_opg_identity,
        local.organisation_account_ids.moj_opg_management,
        local.organisation_account_ids.moj_opg_sandbox,
        local.organisation_account_ids.moj_opg_shared_development,
        local.organisation_account_ids.moj_opg_shared_production,
        local.organisation_account_ids.opg_backups,
      ]
    },
    {
      github_team        = "opg-use-a-lpa-team",
      permission_set_arn = aws_ssoadmin_permission_set.opg_breakglass.arn,
      account_ids = [
        local.organisation_account_ids.opg_use_my_lpa_development,
        local.organisation_account_ids.opg_use_my_lpa_preproduction,
        local.organisation_account_ids.moj_opg_shared_development,
      ]
    },
    {
      github_team        = "opg",
      permission_set_arn = aws_ssoadmin_permission_set.opg_viewer.arn,
      account_ids = [
        local.organisation_account_ids.opg_use_my_lpa_development,
        local.organisation_account_ids.opg_use_my_lpa_preproduction,
        local.organisation_account_ids.moj_opg_identity,
        local.organisation_account_ids.moj_opg_management,
        local.organisation_account_ids.moj_opg_sandbox,
        local.organisation_account_ids.moj_opg_shared_development,
        local.organisation_account_ids.moj_opg_shared_production,
      ]
    },
    {
      github_team        = "opg-use-a-lpa-team",
      permission_set_arn = aws_ssoadmin_permission_set.opg_operator.arn,
      account_ids = [
        local.organisation_account_ids.opg_use_my_lpa_production,
        local.organisation_account_ids.moj_opg_identity,
        local.organisation_account_ids.moj_opg_management,
        local.organisation_account_ids.moj_opg_shared_production,
      ]
    },
    {
      github_team        = "azure-aws-sso-jdsoc",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.cloud_platform
      ]
    },
    {
      github_team        = "azure-aws-sso-jdsoc",
      permission_set_arn = aws_ssoadmin_permission_set.view_only_access.arn,
      account_ids = [
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.cloud_platform
      ]
    },
    {
      github_team        = "azure-aws-sso-jdsoc",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.organisation_security,
      ]
    },
    {
      github_team        = "organisation-security-auditor",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.cloud_platform
      ]
    },
    {
      github_team        = "organisation-security-auditor",
      permission_set_arn = aws_ssoadmin_permission_set.view_only_access.arn,
      account_ids = [
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.cloud_platform
      ]
    },
    {
      github_team        = "organisation-security-auditor",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.organisation_security,
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
        local.organisation_account_ids.organisation_security
      ]
    },
    {
      github_team        = "modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.modernisation_platform_engineer.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform,
        data.aws_organizations_organization.root.master_account_id,
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.justice_engineering_ai_services
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform,
        local.organisation_account_ids.justice_engineering_ai_services
      ]
    },
    {
      github_team        = "modernisation-platform-security",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform
      ]
    },
    {
      github_team        = "modernisation-platform-security",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform
      ]
    },
    {
      github_team        = "secops",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.security_operations_pre_production,
      ]
    },
    {
      github_team        = "network-automation-admins",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "network-automation-readonly",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "network-automation-engineers"
      permission_set_arn = aws_ssoadmin_permission_set.network_automation_engineer.arn
      account_ids = flatten([
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
        local.modernisation_platform_accounts.moj_network_operations_centre_preproduction_id,
        local.modernisation_platform_accounts.moj_network_operations_centre_production_id,
      ])
    },
    {
      github_team        = "network-automation-support-operator"
      permission_set_arn = aws_ssoadmin_permission_set.network_automation_support_operator.arn
      account_ids = flatten([
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
        local.modernisation_platform_accounts.moj_network_operations_centre_preproduction_id,
        local.modernisation_platform_accounts.moj_network_operations_centre_production_id,
      ])
    },
    {
      github_team        = "moj-official-techops",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.network_architecture,
      ]
    },
    {
      github_team        = "moj-official-techops",
      permission_set_arn = aws_ssoadmin_permission_set.techops_operator.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
        local.organisation_account_ids.moj_official_shared_services,
        local.organisation_account_ids.network_architecture,
      ]
    },
    {
      github_team        = "moj-official-techops-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.network_architecture
      ]
    },
    {
      github_team        = "moj-official-techops-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.techops_operator.arn,
      account_ids = flatten([
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
        local.organisation_account_ids.moj_official_shared_services,
        local.organisation_account_ids.network_architecture,
        local.modernisation_platform_accounts.moj_network_operations_centre_preproduction_id,
        local.modernisation_platform_accounts.moj_network_operations_centre_production_id,
      ])
    },
    {
      github_team        = "moj-official-techops",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = flatten([
        local.modernisation_platform_accounts.core_network_services_id,
      ])
    },
    {
      github_team        = "eucs-architects",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
      ]
    },
    {
      github_team        = "eucs-idam-maintainers",
      permission_set_arn = aws_ssoadmin_permission_set.techops_operator.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "eucs-idam-certificate-services",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
      ]
    },
    {
      github_team        = "eucs-idam-certificate-services",
      permission_set_arn = aws_ssoadmin_permission_set.techops_operator.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "cloud-ops-alz-admins",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development
      ]
    },
    {
      github_team        = "cloud-ops-alz-admins",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "moj-eucs-identity",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development,
        local.organisation_account_ids.moj_official_preproduction,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_public_key_infrastructure_dev,
        local.organisation_account_ids.moj_official_public_key_infrastructure,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.aws_sso_read_only.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "modernisation-platform-engineers",
      permission_set_arn = aws_ssoadmin_permission_set.view_only_access.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.billing.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "organisation-security-waf"
      permission_set_arn = aws_ssoadmin_permission_set.waf_viewer.arn,
      account_ids = [
        local.organisation_account_ids.organisation_security
      ]
    },
    {
      github_team        = "soc-engineering",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.moj_official_development
      ]
    },
    {
      github_team        = "aws-sso-admin",
      permission_set_arn = aws_ssoadmin_permission_set.aws_sso_admin.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "azure-aws-sso-management-billing",
      permission_set_arn = aws_ssoadmin_permission_set.billing.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "azure-aws-sso-finance-billing-access",
      permission_set_arn = aws_ssoadmin_permission_set.billing_finance.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.read_only_access.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform,
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.moj_official_production,
        local.organisation_account_ids.moj_official_shared_services,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.modernisation_platform_engineer.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform,
        data.aws_organizations_organization.root.master_account_id,
        local.organisation_account_ids.organisation_security,
        local.organisation_account_ids.justice_engineering_ai_services,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.administrator_access.arn,
      account_ids = [
        local.organisation_account_ids.modernisation_platform,
        local.organisation_account_ids.justice_engineering_ai_services,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.aws_sso_read_only.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.view_only_access.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
      ]
    },
    {
      github_team        = "azure-aws-sso-modernisation-platform",
      permission_set_arn = aws_ssoadmin_permission_set.billing.arn,
      account_ids = [
        data.aws_organizations_organization.root.master_account_id,
      ]
    },
  ]
  sso_admin_account_assignments_expanded = flatten([
    for assignment in local.sso_admin_account_assignments : [
      for account_id in assignment.account_ids : {
        account_id         = account_id,
        github_team        = assignment.github_team,
        permission_set_arn = assignment.permission_set_arn
      }
    ]
  ])
  sso_admin_account_assignments_with_keys = {
    for assignment in local.sso_admin_account_assignments_expanded :
    "${assignment.github_team}-${assignment.account_id}-${assignment.permission_set_arn}" => assignment
  }
}

resource "aws_ssoadmin_account_assignment" "github_team_access" {
  for_each = tomap(local.sso_admin_account_assignments_with_keys)

  instance_arn       = local.sso_admin_instance_arn
  permission_set_arn = each.value.permission_set_arn
  principal_id       = data.aws_identitystore_group.default[each.value.github_team].group_id
  principal_type     = "GROUP"
  target_id          = each.value.account_id
  target_type        = "AWS_ACCOUNT"
}

