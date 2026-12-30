data "aws_secretsmanager_secret" "azure_aws_connectivity_details" {
  name = "entra_id_aws_connectivity_details"
}

data "aws_secretsmanager_secret_version" "azure_aws_connectivity_details" {
  secret_id = data.aws_secretsmanager_secret.azure_aws_connectivity_details.id
}

locals {
  scim_aws_saml = local.sso.aws_saml
  scim_azure = {
    tenant_id     = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_TENANT_ID"]
    client_id     = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_CLIENT_ID"]
    client_secret = jsondecode(data.aws_secretsmanager_secret_version.azure_aws_connectivity_details.secret_string)["AZURE_CLIENT_SECRET"]
  }
}

resource "aws_secretsmanager_secret" "github_app_private_key" {
  name        = "github_app_private_key"
  description = "GitHub App private key for AWS SSO SCIM provisioning"
}

data "aws_secretsmanager_secret_version" "github_app_private_key" {
  secret_id = aws_secretsmanager_secret.github_app_private_key.id
}

# The secret value is populated out-of-band when the GitHub App is created.
resource "aws_secretsmanager_secret" "github_periodic_sync_private_key" {
  name        = "github_periodic_sync_private_key"
  description = "GitHub App private key for the periodic GitHub team to IAM Identity Center sync"
}
