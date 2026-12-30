# Cortex Cloud member-account access. Visibility is limited to the OU paths in
# local.cortex_target_ou_paths (locals.tf); nothing is deployed while
# local.cortex_member_access_enabled is false. Runbook:
# modules/cortex-stackset/README.md.
module "cortex_stackset" {
  source = "../../modules/cortex-stackset"
  count  = local.cortex_enabled ? 1 : 0

  cortex_organization_root_id  = local.organizations_organization.roots[0].id
  cortex_organization_root_arn = local.organizations_organization.roots[0].arn
  cortex_target_ou_paths       = local.cortex_target_ou_paths
  cortex_blocked_ou_paths      = local.cortex_blocked_ou_paths

  # Listing every target OU and account would exceed the IAM inline policy
  # size limit, so the registration role reads the whole organisation except
  # the blocked OUs (explicit Deny).
  cortex_registration_org_wide_read = true

  cortex_external_id        = local.cortex_connector.external_id
  cortex_outpost_role_arn   = local.cortex_connector.outpost_role_arn
  cortex_outpost_account_id = local.cortex_connector.outpost_account_id
  cortex_kms_account_ads    = local.cortex_connector.kms_account_ads
  cortex_platform_role_name = nonsensitive(lookup(local.cortex_connector, "platform_role_name", "CortexPlatformRole"))
  cortex_scanner_role_name  = nonsensitive(lookup(local.cortex_connector, "scanner_role_name", "CortexPlatformScannerRole"))

  cortex_registry_serverless_scanning_enabled = local.cortex_registry_serverless_scanning_enabled
  cortex_scanner_role_arns                    = lookup(local.cortex_connector, "scanner_role_arns", [])

  cortex_tags = local.tags_organisation_management

  # As Wiz: up to 50 accounts at once; stop after more than 15 failures.
  cortex_concurrency_mode        = "SOFT_FAILURE_TOLERANCE"
  cortex_max_concurrent_count    = 50
  cortex_failure_tolerance_count = 15

  # Removing an OU path from the list deletes the Cortex roles in that OU's
  # accounts (module defaults: retain neither on target destroy nor on account
  # removal), so the list is the visibility boundary in both directions.
}
