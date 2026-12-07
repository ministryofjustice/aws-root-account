data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# KMS key for the organisation CloudTrail, which lives in organisation-security alongside its bucket
data "aws_kms_alias" "organisation_cloudtrail" {
  provider = aws.organisation-security-eu-west-2
  name     = "alias/${local.organisation_cloudtrail_name}"
}

data "aws_ssoadmin_instances" "moj" {}

# Cortex Cloud connector (populated out-of-band); only read while the
# management-account role is enabled.
data "aws_secretsmanager_secret_version" "cortex_cloud_connector" {
  count     = local.cortex_management_account_role_enabled ? 1 : 0
  secret_id = aws_secretsmanager_secret.cortex_cloud_connector.id
}
